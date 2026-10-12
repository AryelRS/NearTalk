// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/core/platform/nsd.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('MethodChannelNsdPlatform', () {
    const methodChannel = MethodChannel('org.neartalk/nsd');

    late List<MethodCall> calls;

    setUp(() {
      calls = [];

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(methodChannel, (call) async {
            calls.add(call);
            return null;
          });

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('org.neartalk/nsd/events'),
            (call) async {
              return null;
            },
          );
    });

    void emitEvent(Map<Object?, Object?> event) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
            'org.neartalk/nsd/events',
            const StandardMethodCodec().encodeSuccessEnvelope(event),
            (ByteData? reply) {},
          );
    }

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(methodChannel, null);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('org.neartalk/nsd/events'),
            null,
          );
    });

    test('register invokes register method with arguments', () async {
      final platform = MethodChannelNsdPlatform();
      await platform.register('nt-12345678', 47110);

      expect(calls, hasLength(1));
      expect(calls.first.method, 'register');
      expect(calls.first.arguments, {'name': 'nt-12345678', 'port': 47110});
    });

    test('unregister invokes unregister method', () async {
      final platform = MethodChannelNsdPlatform();
      await platform.unregister();

      expect(calls, hasLength(1));
      expect(calls.first.method, 'unregister');
    });

    test(
      'startDiscovery and stopDiscovery invoke corresponding methods',
      () async {
        final platform = MethodChannelNsdPlatform();
        await platform.startDiscovery();
        await platform.stopDiscovery();

        expect(calls, hasLength(2));
        expect(calls[0].method, 'startDiscovery');
        expect(calls[1].method, 'stopDiscovery');
      },
    );

    test('parses all NSD event types correctly', () async {
      final platform = MethodChannelNsdPlatform();
      final received = <NsdEvent>[];
      final sub = platform.events.listen(received.add);
      await pumpEventQueue();

      emitEvent({'type': 'registered', 'name': 'nt-12345678'});
      emitEvent({'type': 'discoveryStarted'});
      emitEvent({'type': 'found', 'name': 'nt-abcd1234'});
      emitEvent({
        'type': 'resolved',
        'name': 'nt-abcd1234',
        'host': '192.168.1.50',
        'port': 47110,
        'txt': <String>[],
      });
      emitEvent({'type': 'lost', 'name': 'nt-abcd1234'});
      emitEvent({'type': 'discoveryStopped'});
      emitEvent({'type': 'unregistered'});
      emitEvent({
        'type': 'error',
        'where': 'startDiscovery',
        'code': 3,
        'name': null,
      });

      await pumpEventQueue();

      expect(received, hasLength(8));
      expect(
        received[0],
        isA<NsdRegistered>().having((e) => e.name, 'name', 'nt-12345678'),
      );
      expect(received[1], isA<NsdDiscoveryStarted>());
      expect(
        received[2],
        isA<NsdServiceFound>().having((e) => e.name, 'name', 'nt-abcd1234'),
      );
      expect(
        received[3],
        isA<NsdServiceResolved>()
            .having((e) => e.name, 'name', 'nt-abcd1234')
            .having((e) => e.host, 'host', '192.168.1.50')
            .having((e) => e.port, 'port', 47110)
            .having((e) => e.txt, 'txt', isEmpty),
      );
      expect(
        received[4],
        isA<NsdServiceLost>().having((e) => e.name, 'name', 'nt-abcd1234'),
      );
      expect(received[5], isA<NsdDiscoveryStopped>());
      expect(received[6], isA<NsdUnregistered>());
      expect(
        received[7],
        isA<NsdError>()
            .having((e) => e.where, 'where', 'startDiscovery')
            .having((e) => e.code, 'code', 3),
      );

      await sub.cancel();
    });
  });
}
