// SPDX-License-Identifier: GPL-3.0-or-later
// Runs two benches in one process over real loopback sockets. NSD is faked:
// on startDiscovery each bench "resolves" the other one on 127.0.0.1.

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lan_spike/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'two benches discover each other and measure TCP and UDP',
    () async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final benches = <Bench>[];
      final sinks = <int, MockStreamHandlerEventSink>{};
      for (var i = 0; i < 2; i++) {
        final method = MethodChannel('nsd$i');
        final events = EventChannel('nsd$i/events');
        messenger.setMockStreamHandler(
          events,
          MockStreamHandler.inline(onListen: (_, sink) => sinks[i] = sink),
        );
        messenger.setMockMethodCallHandler(method, (call) async {
          if (call.method == 'deviceInfo') {
            return {
              'manufacturer': 'test',
              'model': 'bench$i',
              'release': '16',
              'sdk': 36,
            };
          }
          if (call.method == 'startDiscovery') {
            final other = benches[1 - i];
            sinks[i]!.success({
              'type': 'resolved',
              'name': other.instance,
              'host': '127.0.0.1',
              'port': other.tcpPort,
            });
          }
          return null;
        });
        benches.add(
          Bench(
            nsd: method,
            nsdEvents: events,
            rounds: 2,
            roundTimeout: const Duration(seconds: 3),
            startDelay: const Duration(milliseconds: 500),
          ),
        );
      }

      final summaries = await Future.wait(benches.map((b) => b.start()));

      for (final summary in summaries) {
        final discovery = summary!['discovery']! as Map;
        expect(discovery, hasLength(1));
        final nsd = (discovery.values.single as Map)['nsd_ms']! as Map;
        expect(nsd['ok'], 2, reason: 'NSD seen in every round');

        final links = summary['links']! as Map;
        final link = links.values.single as Map;
        expect(link['error'], isNull);
        expect((link['tcp_rtt_ms']! as Map)['ok'], 20);
        final udp = link['udp']! as Map;
        expect(udp['loss_pct'], 0);
        expect((udp['rtt_ms']! as Map)['ok'], 250);
      }
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
