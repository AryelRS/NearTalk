// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/core/platform/device.dart';
import 'package:neartalk/core/platform/nsd.dart';
import 'package:neartalk/core/policy/policy.dart';
import 'package:neartalk/core/transport/discovery.dart';

final class FakeNsdPlatform implements NsdPlatform {
  final List<String> registered = [];
  final List<int> registeredPorts = [];
  int unregisterCount = 0;
  int startDiscoveryCount = 0;
  int stopDiscoveryCount = 0;

  final _controller = StreamController<NsdEvent>.broadcast();

  @override
  Stream<NsdEvent> get events => _controller.stream;

  void emit(NsdEvent event) {
    if (!_controller.isClosed) {
      _controller.add(event);
    }
  }

  @override
  Future<void> register(String name, int port) async {
    registered.add(name);
    registeredPorts.add(port);
    emit(NsdRegistered(name));
  }

  @override
  Future<void> unregister() async {
    unregisterCount++;
    emit(const NsdUnregistered());
  }

  @override
  Future<void> startDiscovery() async {
    startDiscoveryCount++;
    emit(const NsdDiscoveryStarted());
  }

  @override
  Future<void> stopDiscovery() async {
    stopDiscoveryCount++;
    emit(const NsdDiscoveryStopped());
  }

  Future<void> dispose() => _controller.close();
}

void main() {
  group('LanPeerDiscovery', () {
    late FakeNsdPlatform fakeNsd;
    late ValueNotifier<ReceiveState> receiveState;
    late List<LocalNetwork> mockNetworks;
    late void Function() fireTimer;
    late Timer Function(Duration, void Function()) mockTimerFactory;

    setUp(() {
      fakeNsd = FakeNsdPlatform();
      receiveState = ValueNotifier<ReceiveState>(ReceiveState.available);
      mockNetworks = [
        (
          interface: 'wlan0',
          address: InternetAddress('192.168.1.10'),
          prefixLength: 24,
        ),
      ];

      mockTimerFactory = (duration, callback) {
        fireTimer = callback;
        return Timer(const Duration(days: 1), () {});
      };
    });

    tearDown(() async {
      await fakeNsd.dispose();
      receiveState.dispose();
    });

    test('generates valid nt-<8hex> instance name', () {
      final name = LanPeerDiscovery.generateInstanceName();
      expect(name, matches(r'^nt-[0-9a-f]{8}$'));
    });

    test(
      'registers service and starts discovery when network is available',
      () async {
        final discovery = LanPeerDiscovery(
          nsd: fakeNsd,
          getLocalNetworks: () async => mockNetworks,
          receiveState: receiveState,
          ownInstanceName: 'nt-01020304',
          ownPort: 47110,
          timerFactory: mockTimerFactory,
        );

        await discovery.start();

        expect(discovery.isNetworkAvailable.value, isTrue);
        expect(fakeNsd.registered, ['nt-01020304']);
        expect(fakeNsd.registeredPorts, [47110]);
        expect(fakeNsd.startDiscoveryCount, 1);
        expect(discovery.clientIsolationSuspected.value, isFalse);

        discovery.dispose();
      },
    );

    test('does not register service when receiveState is offline', () async {
      receiveState.value = ReceiveState.offline;

      final discovery = LanPeerDiscovery(
        nsd: fakeNsd,
        getLocalNetworks: () async => mockNetworks,
        receiveState: receiveState,
        ownInstanceName: 'nt-01020304',
        timerFactory: mockTimerFactory,
      );

      await discovery.start();

      expect(discovery.isNetworkAvailable.value, isTrue);
      expect(fakeNsd.registered, isEmpty);
      expect(fakeNsd.startDiscoveryCount, 1);

      // Transition to available triggers registration
      receiveState.value = ReceiveState.available;
      await pumpEventQueue();

      expect(fakeNsd.registered, ['nt-01020304']);

      // Transition back to offline unregisters
      receiveState.value = ReceiveState.offline;
      await pumpEventQueue();

      expect(fakeNsd.unregisterCount, 1);

      discovery.dispose();
    });

    test('handles no network available (offline)', () async {
      final discovery = LanPeerDiscovery(
        nsd: fakeNsd,
        getLocalNetworks: () async => const [],
        receiveState: receiveState,
        timerFactory: mockTimerFactory,
      );

      await discovery.start();

      expect(discovery.isNetworkAvailable.value, isFalse);
      expect(fakeNsd.registered, isEmpty);
      expect(fakeNsd.startDiscoveryCount, 0);

      discovery.dispose();
    });

    test('ignores own instance name and own IP address', () async {
      final discovery = LanPeerDiscovery(
        nsd: fakeNsd,
        getLocalNetworks: () async => mockNetworks,
        receiveState: receiveState,
        ownInstanceName: 'nt-01020304',
        timerFactory: mockTimerFactory,
      );

      await discovery.start();

      // Emit resolution matching own instance name
      fakeNsd.emit(
        const NsdServiceResolved(
          name: 'nt-01020304',
          host: '192.168.1.20',
          port: 47110,
        ),
      );
      await pumpEventQueue();
      expect(discovery.discoveredPeers.value, isEmpty);

      // Emit resolution matching own local IP
      fakeNsd.emit(
        const NsdServiceResolved(
          name: 'nt-aabbccdd',
          host: '192.168.1.10',
          port: 47110,
        ),
      );
      await pumpEventQueue();
      expect(discovery.discoveredPeers.value, isEmpty);

      discovery.dispose();
    });

    test('ignores peers outside local subnet (T-29)', () async {
      final discovery = LanPeerDiscovery(
        nsd: fakeNsd,
        getLocalNetworks: () async => mockNetworks, // 192.168.1.0/24
        receiveState: receiveState,
        ownInstanceName: 'nt-01020304',
        timerFactory: mockTimerFactory,
      );

      await discovery.start();

      // IP in another subnet (10.0.0.5)
      fakeNsd.emit(
        const NsdServiceResolved(
          name: 'nt-11223344',
          host: '10.0.0.5',
          port: 47110,
        ),
      );
      await pumpEventQueue();
      expect(discovery.discoveredPeers.value, isEmpty);

      discovery.dispose();
    });

    test(
      'accepts valid peers in local subnet and handles service lost',
      () async {
        final discovery = LanPeerDiscovery(
          nsd: fakeNsd,
          getLocalNetworks: () async => mockNetworks,
          receiveState: receiveState,
          ownInstanceName: 'nt-01020304',
          timerFactory: mockTimerFactory,
        );

        await discovery.start();

        fakeNsd.emit(
          const NsdServiceResolved(
            name: 'nt-11223344',
            host: '192.168.1.55',
            port: 47110,
          ),
        );
        await pumpEventQueue();

        expect(discovery.discoveredPeers.value, hasLength(1));
        final peer = discovery.discoveredPeers.value.first;
        expect(peer.instanceName, 'nt-11223344');
        expect(peer.address.address, '192.168.1.55');
        expect(peer.port, 47110);
        expect(discovery.clientIsolationSuspected.value, isFalse);

        // Service lost removes it
        fakeNsd.emit(const NsdServiceLost('nt-11223344'));
        await pumpEventQueue();

        expect(discovery.discoveredPeers.value, isEmpty);

        discovery.dispose();
      },
    );

    test(
      'triggers client isolation alert after 10 s with no peers found (R-005)',
      () async {
        final discovery = LanPeerDiscovery(
          nsd: fakeNsd,
          getLocalNetworks: () async => mockNetworks,
          receiveState: receiveState,
          ownInstanceName: 'nt-01020304',
          timerFactory: mockTimerFactory,
        );

        await discovery.start();

        expect(discovery.clientIsolationSuspected.value, isFalse);

        // Fire 10s isolation timer with 0 peers
        fireTimer();
        await pumpEventQueue();

        expect(discovery.clientIsolationSuspected.value, isTrue);

        // Resolving a peer clears client isolation alert
        fakeNsd.emit(
          const NsdServiceResolved(
            name: 'nt-99887766',
            host: '192.168.1.80',
            port: 47110,
          ),
        );
        await pumpEventQueue();

        expect(discovery.clientIsolationSuspected.value, isFalse);

        discovery.dispose();
      },
    );
  });

  group('LanPeerDiscovery.refreshNetwork', () {
    late FakeNsdPlatform fakeNsd;
    late ValueNotifier<ReceiveState> receiveState;
    late List<LocalNetwork> networks;
    late List<List<LocalNetwork>> answers;
    late LanPeerDiscovery discovery;
    late int timers;

    final wifi = <LocalNetwork>[
      (
        interface: 'wlan0',
        address: InternetAddress('192.168.1.10'),
        prefixLength: 24,
      ),
    ];

    setUp(() async {
      fakeNsd = FakeNsdPlatform();
      receiveState = ValueNotifier(ReceiveState.available);
      networks = const [];
      answers = [];
      timers = 0;
      discovery = LanPeerDiscovery(
        nsd: fakeNsd,
        // Scripted answers first (one per call), then the current network.
        getLocalNetworks: () async =>
            answers.isNotEmpty ? answers.removeAt(0) : networks,
        receiveState: receiveState,
        ownInstanceName: 'nt-01020304',
        timerFactory: (duration, callback) {
          timers++;
          return Timer(const Duration(days: 1), () {});
        },
      );
      await discovery.start();
    });

    tearDown(() async {
      discovery.dispose();
      await fakeNsd.dispose();
      receiveState.dispose();
    });

    test('a network that appears after start is announced', () async {
      expect(discovery.isNetworkAvailable.value, isFalse);
      expect(fakeNsd.startDiscoveryCount, 0);
      expect(fakeNsd.unregisterCount, 0, reason: 'nothing to undo');

      networks = wifi;
      await discovery.refreshNetwork();
      await pumpEventQueue();
      expect(discovery.isNetworkAvailable.value, isTrue);
      expect(fakeNsd.registered, ['nt-01020304']);
      expect(fakeNsd.startDiscoveryCount, 1);
    });

    test('refreshing the same network keeps peers and timers', () async {
      networks = wifi;
      await discovery.refreshNetwork();
      await pumpEventQueue();
      fakeNsd.emit(
        const NsdServiceResolved(
          name: 'nt-11223344',
          host: '192.168.1.55',
          port: 47110,
        ),
      );
      await pumpEventQueue();

      await discovery.refreshNetwork();
      await discovery.refreshNetwork();
      await pumpEventQueue();
      expect(fakeNsd.startDiscoveryCount, 1);
      expect(fakeNsd.registered, hasLength(1));
      expect(timers, 1, reason: 'the isolation timer is not restarted');
      expect(discovery.discoveredPeers.value, hasLength(1));
    });

    test(
      'losing the network clears peers; regaining it starts again',
      () async {
        networks = wifi;
        await discovery.refreshNetwork();
        await pumpEventQueue();
        fakeNsd.emit(
          const NsdServiceResolved(
            name: 'nt-11223344',
            host: '192.168.1.55',
            port: 47110,
          ),
        );
        await pumpEventQueue();

        networks = const [];
        await discovery.refreshNetwork();
        await pumpEventQueue();
        expect(discovery.isNetworkAvailable.value, isFalse);
        expect(discovery.discoveredPeers.value, isEmpty);
        expect(fakeNsd.unregisterCount, 1);
        expect(fakeNsd.stopDiscoveryCount, 1);

        networks = wifi;
        await discovery.refreshNetwork();
        await pumpEventQueue();
        expect(fakeNsd.registered, hasLength(2));
        expect(fakeNsd.startDiscoveryCount, 2);
      },
    );

    test('overlapping refreshes end in the state of the last one', () async {
      // Wi-Fi, gone, back: three refreshes issued before any finishes.
      answers = [wifi, const [], wifi];
      await Future.wait([
        discovery.refreshNetwork(),
        discovery.refreshNetwork(),
        discovery.refreshNetwork(),
      ]);
      await pumpEventQueue();
      expect(answers, isEmpty, reason: 'every refresh looked at the network');

      expect(discovery.isNetworkAvailable.value, isTrue);
      expect(
        fakeNsd.startDiscoveryCount - fakeNsd.stopDiscoveryCount,
        1,
        reason: 'discovering exactly once at the end',
      );
    });

    test('a new Wi-Fi forgets the peers of the old subnet', () async {
      networks = wifi;
      await discovery.refreshNetwork();
      fakeNsd.emit(
        const NsdServiceResolved(
          name: 'nt-11223344',
          host: '192.168.1.55',
          port: 47110,
        ),
      );
      await pumpEventQueue();
      expect(discovery.discoveredPeers.value, hasLength(1));

      networks = [
        (
          interface: 'wlan0',
          address: InternetAddress('10.0.0.4'),
          prefixLength: 24,
        ),
      ];
      await discovery.refreshNetwork();
      expect(discovery.discoveredPeers.value, isEmpty);
      expect(discovery.isNetworkAvailable.value, isTrue);
    });

    test('the port must be a valid TCP port', () async {
      networks = wifi;
      await discovery.refreshNetwork();
      for (final port in [0, 65536]) {
        fakeNsd.emit(
          NsdServiceResolved(
            name: 'nt-0000000$port',
            host: '192.168.1.9',
            port: port,
          ),
        );
      }
      await pumpEventQueue();
      expect(discovery.discoveredPeers.value, isEmpty);
    });
  });

  group('MemoryPeerDiscovery', () {
    test('allows simulating peer discovery and network states', () {
      final mem = MemoryPeerDiscovery(
        ownInstanceName: 'nt-mem0001',
        ownPort: 47110,
      );

      expect(mem.isNetworkAvailable.value, isTrue);
      expect(mem.discoveredPeers.value, isEmpty);
      expect(mem.clientIsolationSuspected.value, isFalse);

      final peer = DiscoveredPeer(
        instanceName: 'nt-peer1',
        address: InternetAddress('192.168.1.2'),
        port: 47110,
        discoveredAt: DateTime.now(),
      );

      mem.addPeer(peer);
      expect(mem.discoveredPeers.value, contains(peer));

      mem.setClientIsolationSuspected(true);
      expect(mem.clientIsolationSuspected.value, isTrue);

      mem.removePeer('nt-peer1');
      expect(mem.discoveredPeers.value, isEmpty);

      mem.setNetworkAvailable(false);
      expect(mem.isNetworkAvailable.value, isFalse);
      expect(mem.clientIsolationSuspected.value, isFalse);

      mem.dispose();
    });
  });
}
