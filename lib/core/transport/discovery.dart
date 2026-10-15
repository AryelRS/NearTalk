// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:neartalk/core/platform/device.dart';
import 'package:neartalk/core/platform/nsd.dart';
import 'package:neartalk/core/policy/policy.dart';

/// Default control port for NearTalk TCP sessions and pairing.
const defaultControlPort = 47110;

/// NSD service type for NearTalk LAN discovery (ADR-0007, protocol v1 §4.5).
const serviceType = '_neartalk._tcp';

/// An endpoint discovered on the local network (ADR-0007, OQ-004).
@immutable
final class DiscoveredPeer {
  const DiscoveredPeer({
    required this.instanceName,
    required this.address,
    required this.port,
    required this.discoveredAt,
  });

  /// The random ephemeral instance name (`nt-<8hex>`) on mDNS.
  final String instanceName;

  /// The IPv4 address within our local subnet.
  final InternetAddress address;

  /// The TCP control port.
  final int port;

  /// Time when this announcement was resolved.
  final DateTime discoveredAt;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DiscoveredPeer &&
          instanceName == other.instanceName &&
          address == other.address &&
          port == other.port;

  @override
  int get hashCode => Object.hash(instanceName, address, port);

  @override
  String toString() =>
      'DiscoveredPeer($instanceName, ${address.address}:$port)';
}

/// Abstract interface for peer discovery on the local network.
abstract interface class PeerDiscovery {
  /// The set of currently reachable NearTalk instances in the local subnet.
  ValueListenable<Set<DiscoveredPeer>> get discoveredPeers;

  /// Whether the device has an active Wi-Fi client or hotspot network interface.
  ValueListenable<bool> get isNetworkAvailable;

  /// Flagged true when network is available but 10 s pass without finding peers (R-005).
  ValueListenable<bool> get clientIsolationSuspected;

  /// The local ephemeral instance name (`nt-<8hex>`).
  String get ownInstanceName;

  /// The local TCP control port.
  int get ownPort;

  /// Whether [address] is a host of the networks we are on now: a contact's
  /// last address from another Wi-Fi is never called (protocol v1 §7.1, T-29).
  bool isLocalAddress(InternetAddress address);

  /// Starts discovery and registers own service if reception state is not offline.
  Future<void> start();

  /// Refreshes local network interfaces and adapts registration / discovery.
  Future<void> refreshNetwork();

  /// Stops discovery and unregisters the service.
  Future<void> stop();

  void dispose();
}

/// Production implementation of peer discovery using Android's NsdManager (ADR-0007).
final class LanPeerDiscovery implements PeerDiscovery {
  LanPeerDiscovery({
    NsdPlatform? nsd,
    Future<List<LocalNetwork>> Function()? getLocalNetworks,
    required this.receiveState,
    String? ownInstanceName,
    this.ownPort = defaultControlPort,
    DateTime Function()? now,
    Timer Function(Duration, void Function())? timerFactory,
    Random? random,
  }) : _nsd = nsd ?? MethodChannelNsdPlatform(),
       _getLocalNetworks = getLocalNetworks ?? Device.localNetworks,
       ownInstanceName = ownInstanceName ?? generateInstanceName(random),
       _now = now ?? DateTime.now,
       _timerFactory = timerFactory ?? Timer.new;

  /// Generates a random `nt-<8hex>` instance name per app boot (OQ-004, ADR-0007).
  static String generateInstanceName([Random? random]) {
    final r = random ?? Random.secure();
    final hex = List.generate(8, (_) => r.nextInt(16).toRadixString(16)).join();
    return 'nt-$hex';
  }

  final NsdPlatform _nsd;
  final Future<List<LocalNetwork>> Function() _getLocalNetworks;
  final ValueListenable<ReceiveState> receiveState;
  final DateTime Function() _now;
  final Timer Function(Duration, void Function()) _timerFactory;

  @override
  final String ownInstanceName;

  @override
  final int ownPort;

  final _discoveredPeers = ValueNotifier<Set<DiscoveredPeer>>(const {});
  final _isNetworkAvailable = ValueNotifier<bool>(false);
  final _clientIsolationSuspected = ValueNotifier<bool>(false);

  @override
  ValueListenable<Set<DiscoveredPeer>> get discoveredPeers => _discoveredPeers;

  @override
  ValueListenable<bool> get isNetworkAvailable => _isNetworkAvailable;

  @override
  ValueListenable<bool> get clientIsolationSuspected =>
      _clientIsolationSuspected;

  List<LocalNetwork> _networks = const [];

  @override
  bool isLocalAddress(InternetAddress address) =>
      inLocalSubnet(address, _networks);

  String? _registeredName;
  bool _running = false;
  bool _discovering = false;
  bool _isolationTimerExpired = false;
  Timer? _isolationTimer;
  StreamSubscription<NsdEvent>? _nsdSubscription;
  VoidCallback? _receiveStateListener;

  @override
  Future<void> start() async {
    if (_running) return;
    _running = true;

    _nsdSubscription = _nsd.events.listen(_onNsdEvent);

    void onStateChanged() {
      if (!_running) return;
      _syncRegistration();
    }

    _receiveStateListener = onStateChanged;
    receiveState.addListener(onStateChanged);

    await refreshNetwork();
  }

  var _refreshing = Future<void>.value();

  /// Safe to call at any time (start-up, app resumed): it only acts when the
  /// network appeared or disappeared, so peers and the isolation timer of a
  /// network that is still there are kept. Calls run one at a time: two that
  /// overlapped could stop the discovery the other one had just started.
  @override
  Future<void> refreshNetwork() =>
      _refreshing = _refreshing.then((_) => _refreshNetwork());

  Future<void> _refreshNetwork() async {
    if (!_running) return;
    final networks = await _getLocalNetworks();
    if (!_running) return;
    _networks = List.unmodifiable(networks);
    final hasNetwork = networks.isNotEmpty;
    _isNetworkAvailable.value = hasNetwork;
    // Moving from one Wi-Fi to another: peers of the old subnet are gone.
    final reachable = _discoveredPeers.value
        .where((p) => inLocalSubnet(p.address, networks))
        .toSet();
    if (reachable.length != _discoveredPeers.value.length) {
      _discoveredPeers.value = Set.unmodifiable(reachable);
    }

    if (!hasNetwork) {
      if (!_discovering && _registeredName == null) return;
      _discovering = false;
      _clientIsolationSuspected.value = false;
      _discoveredPeers.value = const {};
      _isolationTimer?.cancel();
      _isolationTimer = null;
      _isolationTimerExpired = false;
      await _nsd.unregister();
      await _nsd.stopDiscovery();
      return;
    }

    await _syncRegistration();
    if (_discovering) return;
    _discovering = true;
    await _nsd.startDiscovery();
    _resetIsolationTimer();
  }

  void _resetIsolationTimer() {
    _isolationTimer?.cancel();
    _isolationTimerExpired = false;
    _clientIsolationSuspected.value = false;

    // R-005, ADR-0007: Alert if connected to Wi-Fi/hotspot but 10s elapse with no peers found.
    _isolationTimer = _timerFactory(const Duration(seconds: 10), () {
      if (!_running) return;
      _isolationTimerExpired = true;
      if (_isNetworkAvailable.value && _discoveredPeers.value.isEmpty) {
        _clientIsolationSuspected.value = true;
      }
    });
  }

  Future<void> _syncRegistration() async {
    if (!_running || !_isNetworkAvailable.value) {
      if (_registeredName != null) {
        await _nsd.unregister();
        _registeredName = null;
      }
      return;
    }

    // In OFFLINE there is no listener nor NSD announcement (spec §4).
    if (receiveState.value == ReceiveState.offline) {
      if (_registeredName != null) {
        await _nsd.unregister();
        _registeredName = null;
      }
    } else {
      if (_registeredName == null) {
        await _nsd.register(ownInstanceName, ownPort);
      }
    }
  }

  void _onNsdEvent(NsdEvent event) {
    switch (event) {
      case NsdRegistered(:final name):
        _registeredName = name;
      case NsdUnregistered():
        _registeredName = null;
      case NsdServiceFound():
        // Handled via resolve in NsdChannel
        break;
      case NsdServiceLost(:final name):
        final current = _discoveredPeers.value;
        final updated = current.where((p) => p.instanceName != name).toSet();
        if (updated.length != current.length) {
          _discoveredPeers.value = Set.unmodifiable(updated);
          if (updated.isEmpty &&
              _isolationTimerExpired &&
              _isNetworkAvailable.value) {
            _clientIsolationSuspected.value = true;
          }
        }
      case NsdServiceResolved(:final name, :final host, :final port):
        _onServiceResolved(name, host, port);
      case NsdDiscoveryStarted():
      case NsdDiscoveryStopped():
      case NsdError():
        break;
    }
  }

  void _onServiceResolved(String name, String host, int port) {
    // Ignore own announcement or conflicted registered name.
    if (name == ownInstanceName || name == _registeredName) return;

    final targetAddress = InternetAddress.tryParse(host);
    if (targetAddress == null) return;

    // Ignore own IP address on any local network interface.
    if (_networks.any((n) => n.address == targetAddress)) return;

    // Enforce local subnet restriction (protocol v1 §4.3, §7.1, T-29).
    if (!inLocalSubnet(targetAddress, _networks)) return;

    // Valid port range.
    if (port < 1 || port > 65535) return;

    final peer = DiscoveredPeer(
      instanceName: name,
      address: targetAddress,
      port: port,
      discoveredAt: _now(),
    );

    final updated = Set<DiscoveredPeer>.from(_discoveredPeers.value);
    updated.remove(peer);
    updated.add(peer);
    _discoveredPeers.value = Set.unmodifiable(updated);

    // Found at least one peer: client isolation is ruled out.
    _clientIsolationSuspected.value = false;
  }

  @override
  Future<void> stop() async {
    if (!_running) return;
    _running = false;

    _isolationTimer?.cancel();
    _isolationTimer = null;

    if (_receiveStateListener != null) {
      receiveState.removeListener(_receiveStateListener!);
      _receiveStateListener = null;
    }

    await _nsdSubscription?.cancel();
    _nsdSubscription = null;

    await _nsd.unregister();
    await _nsd.stopDiscovery();
    _registeredName = null;
    _discovering = false;
  }

  @override
  void dispose() {
    unawaited(stop());
    _discoveredPeers.dispose();
    _isNetworkAvailable.dispose();
    _clientIsolationSuspected.dispose();
  }
}

/// In-memory peer discovery double for deterministic unit tests.
final class MemoryPeerDiscovery implements PeerDiscovery {
  MemoryPeerDiscovery({
    this.ownInstanceName = 'nt-test0001',
    this.ownPort = defaultControlPort,
    bool initialNetworkAvailable = true,
  }) : _isNetworkAvailable = ValueNotifier(initialNetworkAvailable);

  final _discoveredPeers = ValueNotifier<Set<DiscoveredPeer>>(const {});
  final ValueNotifier<bool> _isNetworkAvailable;
  final _clientIsolationSuspected = ValueNotifier<bool>(false);

  @override
  final String ownInstanceName;

  @override
  final int ownPort;

  @override
  ValueListenable<Set<DiscoveredPeer>> get discoveredPeers => _discoveredPeers;

  @override
  ValueListenable<bool> get isNetworkAvailable => _isNetworkAvailable;

  @override
  ValueListenable<bool> get clientIsolationSuspected =>
      _clientIsolationSuspected;

  /// Every address is local unless a test narrows it.
  bool Function(InternetAddress address) localAddresses = _anyAddress;

  static bool _anyAddress(InternetAddress _) => true;

  @override
  bool isLocalAddress(InternetAddress address) => localAddresses(address);

  void addPeer(DiscoveredPeer peer) {
    final updated = Set<DiscoveredPeer>.from(_discoveredPeers.value);
    updated.remove(peer);
    updated.add(peer);
    _discoveredPeers.value = Set.unmodifiable(updated);
    _clientIsolationSuspected.value = false;
  }

  void removePeer(String instanceName) {
    _discoveredPeers.value = Set.unmodifiable(
      _discoveredPeers.value
          .where((p) => p.instanceName != instanceName)
          .toSet(),
    );
  }

  void setNetworkAvailable(bool available) {
    _isNetworkAvailable.value = available;
    if (!available) {
      _clientIsolationSuspected.value = false;
      _discoveredPeers.value = const {};
    }
  }

  void setClientIsolationSuspected(bool suspected) {
    _clientIsolationSuspected.value = suspected;
  }

  @override
  Future<void> start() async {}

  /// How many times the app asked to look at the network again.
  var refreshCount = 0;

  @override
  Future<void> refreshNetwork() async {
    refreshCount++;
  }

  @override
  Future<void> stop() async {}

  @override
  void dispose() {
    _discoveredPeers.dispose();
    _isNetworkAvailable.dispose();
    _clientIsolationSuspected.dispose();
  }
}
