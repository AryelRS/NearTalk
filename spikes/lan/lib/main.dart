// SPDX-License-Identifier: GPL-3.0-or-later
// F0.2 spike (ADR-0007): compares NSD (mDNS) discovery with a UDP broadcast
// beacon and measures a TCP control plane and a UDP media plane between every
// device running it. Throwaway code: see spikes/lan/README.md.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lan_spike/stats.dart';

const _rounds = int.fromEnvironment('ROUNDS', defaultValue: 20);
// MULTICAST_LOCK=false checks that NsdManager discovery works without the app
// holding a MulticastLock (it costs Wi-Fi energy while held).
const _multicastLock = bool.fromEnvironment(
  'MULTICAST_LOCK',
  defaultValue: true,
);
// BEACON=false leaves only NsdManager running, to measure the energy cost of
// the discovery that production will use (the 1 s broadcast was discarded).
const _beaconEnabled = bool.fromEnvironment('BEACON', defaultValue: true);
const _roundTimeout = Duration(seconds: 10);
const _beaconPort = 45454;
const _pings = 20;
const _udpPackets = 250; // 5 s of 20 ms voice-sized frames
const _udpPayloadBytes = 80;

const _nsd = MethodChannel('spike/nsd');
const _nsdEvents = EventChannel('spike/nsd/events');

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final bench = Bench();
  runApp(SpikeApp(bench));
  unawaited(bench.start());
}

typedef Peer = ({InternetAddress host, int tcpPort});

class Bench {
  Bench({
    this.nsd = _nsd,
    this.nsdEvents = _nsdEvents,
    this.rounds = _rounds,
    this.roundTimeout = _roundTimeout,
    this.startDelay = const Duration(seconds: 5),
  });

  // Injectable so test/bench_test.dart can run two benches in one process.
  final MethodChannel nsd;
  final EventChannel nsdEvents;
  final int rounds;
  final Duration roundTimeout;
  final Duration startDelay;

  // Random per process start: the announcement carries no stable identity (OQ-004).
  final String instance =
      'nt-${Random.secure().nextInt(1 << 32).toRadixString(16).padLeft(8, '0')}';
  final log = ValueNotifier<List<String>>([]);
  final _clock = Stopwatch()..start();

  late final ServerSocket _tcp;
  late final RawDatagramSocket _media;
  late final RawDatagramSocket _beacon;
  Map<String, Object?> _device = {};

  final Map<String, Peer> _peers = {};
  final Set<String> _seenNames = {};
  Stopwatch? _round;
  final Map<String, int> _roundNsd = {};
  final Map<String, int> _roundBeacon = {};
  Map<int, int>? _udpRtts; // seq -> RTT µs for the running media test
  bool _running = false;

  void _log(String line) {
    log.value = [...log.value, line];
    debugPrint('ntspike: $line');
  }

  int get tcpPort => _tcp.port;

  /// Starts sockets, announcements and, after [startDelay], one benchmark run.
  Future<Map<String, Object?>?> start() async {
    _device = (await nsd.invokeMapMethod<String, Object?>('deviceInfo'))!;
    if (_multicastLock) await nsd.invokeMethod<void>('acquireMulticastLock');

    _tcp = await ServerSocket.bind(InternetAddress.anyIPv4, 0);
    _tcp.listen(_serveControl);
    _media = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    _media.listen((_) => _onMedia());
    _beacon =
        await RawDatagramSocket.bind(
            InternetAddress.anyIPv4,
            _beaconPort,
            reuseAddress: true,
          )
          ..broadcastEnabled = true;
    _beacon.listen((_) => _onBeacon());

    nsdEvents.receiveBroadcastStream().listen(_onNsdEvent);
    await nsd.invokeMethod<void>('register', {
      'name': instance,
      'port': _tcp.port,
    });
    final beacon = utf8.encode('NTSPIKE1 $instance ${_tcp.port}');
    if (_beaconEnabled) {
      Timer.periodic(const Duration(seconds: 1), (_) {
        _beacon.send(beacon, InternetAddress('255.255.255.255'), _beaconPort);
      });
    }

    _log(
      '$instance on ${_device['manufacturer']} ${_device['model']} '
      '(Android ${_device['release']}, API ${_device['sdk']}), tcp ${_tcp.port}, udp ${_media.port}',
    );
    // Give the other devices time to start before measuring.
    await Future<void>.delayed(startDelay);
    return run();
  }

  /// Returns the summary, or null if a run is already in progress.
  Future<Map<String, Object?>?> run() async {
    if (_running) return null;
    _running = true;
    try {
      final discovery = await _discoveryRounds();
      final links = <String, Object?>{};
      for (final entry
          in (_peers.entries.toList()
            ..sort((a, b) => a.key.compareTo(b.key)))) {
        links[entry.key] = await _testLink(entry.key, entry.value);
      }
      final summary = {
        'spike': 'F0.2',
        'instance': instance,
        'device': _device,
        'rounds': rounds,
        'multicast_lock': _multicastLock,
        'beacon': _beaconEnabled,
        'discovery': discovery,
        'links': links,
      };
      // Machine-readable summary collected by run.sh. Logcat splits long
      // lines, so it is printed in numbered chunks.
      final json = jsonEncode(summary);
      const size = 700;
      final parts = (json.length / size).ceil();
      for (var i = 0; i < parts; i++) {
        final chunk = json.substring(
          i * size,
          min((i + 1) * size, json.length),
        );
        debugPrint('NTSPIKE ${i + 1}/$parts $chunk');
      }
      _log('Done. Summary written to logcat (NTSPIKE).');
      return summary;
    } finally {
      _running = false;
    }
  }

  // ---- Discovery -----------------------------------------------------------

  void _onNsdEvent(Object? raw) {
    final e = (raw! as Map).cast<String, Object?>();
    switch (e['type']) {
      case 'resolved':
        final name = e['name']! as String;
        final host = e['host'] as String?;
        if (host == null) return;
        if (_seenNames.add(name)) {
          _log('peer seen: $name at $host:${e['port']} txt=${e['txt']}');
        }
        final address = InternetAddress(host);
        // Prefer IPv4: link-local IPv6 from NSD has no usable scope id here.
        if (address.type == InternetAddressType.IPv4 ||
            !_peers.containsKey(name)) {
          _peers[name] = (host: address, tcpPort: e['port']! as int);
        }
        final round = _round;
        if (round != null) {
          _roundNsd.putIfAbsent(name, () => round.elapsedMilliseconds);
        }
      case 'lost':
        _log('peer lost: ${e['name']}');
      case 'error':
        _log('NSD error ${e['where']} code ${e['code']}');
    }
  }

  void _onBeacon() {
    final dg = _beacon.receive();
    if (dg == null) return;
    final parts = utf8.decode(dg.data, allowMalformed: true).split(' ');
    if (parts.length != 3 || parts[0] != 'NTSPIKE1' || parts[1] == instance) {
      return;
    }
    final port = int.tryParse(parts[2]);
    if (port == null) return;
    _peers[parts[1]] = (host: dg.address, tcpPort: port);
    final round = _round;
    if (round != null) {
      _roundBeacon.putIfAbsent(parts[1], () => round.elapsedMilliseconds);
    }
  }

  Future<Map<String, Object?>> _discoveryRounds() async {
    final nsdTimes = <String, List<int?>>{};
    final beaconTimes = <String, List<int?>>{};
    for (var i = 1; i <= rounds; i++) {
      await nsd.invokeMethod<void>('stopDiscovery');
      await Future<void>.delayed(const Duration(milliseconds: 300));
      _roundNsd.clear();
      _roundBeacon.clear();
      _round = Stopwatch()..start();
      await nsd.invokeMethod<void>('startDiscovery');
      while (_round!.elapsed < roundTimeout) {
        final known = _peers.keys;
        if (known.isNotEmpty &&
            known.every(
              (p) =>
                  _roundNsd.containsKey(p) &&
                  (!_beaconEnabled || _roundBeacon.containsKey(p)),
            )) {
          break;
        }
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      _round = null;
      for (final peer in _peers.keys) {
        (nsdTimes[peer] ??= []).add(_roundNsd[peer]);
        (beaconTimes[peer] ??= []).add(_roundBeacon[peer]);
      }
      _log('round $i/$rounds nsd=$_roundNsd beacon=$_roundBeacon');
    }
    if (_peers.isEmpty) {
      _log(
        'No peers found. Same Wi-Fi? Client isolation or multicast filtering?',
      );
    }
    return {
      for (final peer in _peers.keys)
        peer: {
          'nsd_ms': summarize(nsdTimes[peer] ?? []),
          'beacon_ms': summarize(beaconTimes[peer] ?? []),
        },
    };
  }

  // ---- Control plane (TCP) ---------------------------------------------------

  void _serveControl(Socket socket) {
    socket.setOption(SocketOption.tcpNoDelay, true);
    utf8.decoder
        .bind(socket)
        .transform(const LineSplitter())
        .listen(
          (line) {
            if (line.startsWith('HELLO ')) {
              socket.writeln('HELLO $instance ${_media.port}');
            } else if (line == 'PING') {
              socket.writeln('PONG');
            }
          },
          onError: (Object _) => socket.destroy(),
          onDone: socket.destroy,
        );
  }

  Future<Map<String, Object?>> _testLink(String name, Peer peer) async {
    final result = <String, Object?>{'host': peer.host.address};
    Socket? socket;
    try {
      final connect = Stopwatch()..start();
      socket = await Socket.connect(
        peer.host,
        peer.tcpPort,
        timeout: const Duration(seconds: 3),
      );
      result['tcp_connect_ms'] = connect.elapsedMilliseconds;
      socket.setOption(SocketOption.tcpNoDelay, true);
      final lines = StreamIterator(
        utf8.decoder.bind(socket).transform(const LineSplitter()),
      );

      socket.writeln('HELLO $instance ${_media.port}');
      if (!await lines.moveNext().timeout(const Duration(seconds: 3))) {
        throw StateError('peer closed before HELLO');
      }
      final peerUdpPort = int.parse(lines.current.split(' ')[2]);

      final pings = <num?>[];
      for (var i = 0; i < _pings; i++) {
        final t = _clock.elapsedMicroseconds;
        socket.writeln('PING');
        // A timed-out moveNext() stays pending, so stop pinging after the first loss.
        final ok = await lines.moveNext().timeout(
          const Duration(seconds: 2),
          onTimeout: () => false,
        );
        if (!ok) {
          pings.addAll(List.filled(_pings - i, null));
          break;
        }
        pings.add((_clock.elapsedMicroseconds - t) / 1000);
      }
      result['tcp_rtt_ms'] = summarize(pings);
      result['udp'] = await _testMedia(peer.host, peerUdpPort);
      _log('$name ${peer.host.address}: $result');
      await lines.cancel();
    } on Object catch (e) {
      result['error'] = e.toString();
      _log('$name ${peer.host.address}: FAILED $e');
    } finally {
      socket?.destroy();
    }
    return result;
  }

  // ---- Media plane (UDP echo) -------------------------------------------------

  void _onMedia() {
    final dg = _media.receive();
    if (dg == null || dg.data.length < 13) return;
    final data = dg.data;
    if (data[0] == 0x45) {
      // 'E' echo request -> answer with 'R' and the same payload.
      data[0] = 0x52;
      _media.send(data, dg.address, dg.port);
    } else if (data[0] == 0x52) {
      final view = ByteData.sublistView(data);
      final seq = view.getUint32(1);
      final sentAt = view.getInt64(5);
      _udpRtts?[seq] = _clock.elapsedMicroseconds - sentAt;
    }
  }

  Future<Map<String, Object?>> _testMedia(
    InternetAddress host,
    int port,
  ) async {
    final rtts = _udpRtts = <int, int>{};
    for (var seq = 0; seq < _udpPackets; seq++) {
      final packet = Uint8List(_udpPayloadBytes);
      ByteData.sublistView(packet)
        ..setUint8(0, 0x45)
        ..setUint32(1, seq)
        ..setInt64(5, _clock.elapsedMicroseconds);
      _media.send(packet, host, port);
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    await Future<void>.delayed(const Duration(seconds: 1));
    _udpRtts = null;

    final ordered = [for (var s = 0; s < _udpPackets; s++) rtts[s]];
    final received = ordered.whereType<int>().toList();
    var deltaSum = 0;
    for (var i = 1; i < received.length; i++) {
      deltaSum += (received[i] - received[i - 1]).abs();
    }
    return {
      'sent': _udpPackets,
      'loss_pct': 100 * (1 - received.length / _udpPackets),
      'rtt_ms': summarize([
        for (final r in ordered) r == null ? null : r / 1000,
      ]),
      // Mean |ΔRTT| between consecutive packets: a simple jitter indicator.
      'jitter_ms': received.length < 2
          ? null
          : deltaSum / (received.length - 1) / 1000,
    };
  }
}

class SpikeApp extends StatelessWidget {
  const SpikeApp(this.bench, {super.key});

  final Bench bench;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'NearTalk LAN spike',
      theme: ThemeData(colorSchemeSeed: const Color(0xFF2E5E7E)),
      home: Scaffold(
        appBar: AppBar(title: const Text('NearTalk · F0.2 LAN spike')),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(8),
              child: Wrap(
                spacing: 8,
                children: [
                  FilledButton(
                    onPressed: bench.run,
                    child: const Text('Run benchmark'),
                  ),
                  OutlinedButton(
                    onPressed: () =>
                        _nsd.invokeMethod<void>('requestNearbyWifiPermission'),
                    child: const Text('Nearby Wi-Fi permission'),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ValueListenableBuilder(
                valueListenable: bench.log,
                builder: (context, lines, _) => ListView.builder(
                  itemCount: lines.length,
                  itemBuilder: (context, i) => Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    child: Text(
                      lines[i],
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
