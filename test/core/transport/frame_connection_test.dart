// SPDX-License-Identifier: GPL-3.0-or-later
// FrameConnection and SecureChannel over loopback sockets (they do not check
// that an address is a LAN one; the pairing and session code does).
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/core/crypto/channel.dart';
import 'package:neartalk/core/crypto/sodium.dart';
import 'package:neartalk/core/protocol/control.dart';
import 'package:neartalk/core/protocol/wire.dart';
import 'package:neartalk/core/transport/frame_connection.dart';

void main() {
  late ServerSocket server;
  late FrameConnection accepted;
  late Socket client;

  /// A raw client and the server side wrapped in a FrameConnection.
  Future<void> pair({
    Duration partialFrameLimit = const Duration(seconds: 5),
  }) async {
    server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final conn = Completer<FrameConnection>();
    server.listen(
      (s) => conn.complete(
        FrameConnection(s, partialFrameLimit: partialFrameLimit),
      ),
    );
    client = await Socket.connect(InternetAddress.loopbackIPv4, server.port);
    accepted = await conn.future;
  }

  tearDown(() async {
    accepted.close();
    client.destroy();
    await server.close();
  });

  test('frames split across reads, and two in one read', () async {
    await pair();
    final a = lengthPrefixed([1, 0x10, 7]);
    final b = lengthPrefixed([1, 0x10, 8, 9]);
    client.add(a.sublist(0, 2));
    await client.flush();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    client.add([...a.sublist(2), ...b]);
    expect(await accepted.next(const Duration(seconds: 1)), [1, 0x10, 7]);
    expect(await accepted.next(const Duration(seconds: 1)), [1, 0x10, 8, 9]);
    expect(await accepted.next(const Duration(milliseconds: 100)), isNull);
  });

  test('a length prefix out of range closes the connection', () async {
    await pair();
    client.add([0x02, 0x01]); // 513 bytes, one over the maximum
    expect(await accepted.next(const Duration(seconds: 1)), isNull);
    expect(accepted.isClosed, isTrue);
  });

  test('an incomplete frame closes after the limit (§6.2)', () async {
    await pair(partialFrameLimit: const Duration(milliseconds: 200));
    client.add([0x00, 0x10, 1]); // 16 bytes announced, one sent
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(accepted.isClosed, isFalse);
    await Future<void>.delayed(const Duration(milliseconds: 400));
    expect(accepted.isClosed, isTrue);
  });

  test('a flood of tiny frames closes the connection (T-36)', () async {
    await pair();
    // 5000 frames of 2 bytes in one write: far more than the queue holds.
    client.add(
      Uint8List.fromList([
        for (var i = 0; i < 5000; i++) ...[0, 2, 1, 0x10],
      ]),
    );
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(accepted.isClosed, isTrue);
    // And what arrives while it closes is dropped, not queued.
    client.add(lengthPrefixed([1, 0x10]));
    expect(await accepted.next(const Duration(milliseconds: 200)), isNull);
  });

  test('a silent close waits 250 ± 50 ms (§7.2)', () async {
    await pair();
    final watch = Stopwatch()..start();
    await accepted.closeSilently();
    expect(watch.elapsedMilliseconds, inInclusiveRange(190, 450));
    expect(accepted.isClosed, isTrue);
  });

  test('the silent close counts from the frame, not the work after it '
      '(§7.2, TD-023)', () async {
    await pair();
    client.add(lengthPrefixed([1, 0x10]));
    final watch = Stopwatch()..start();
    await accepted.next(const Duration(seconds: 1));
    // Trying every contact took a while.
    await Future<void>.delayed(const Duration(milliseconds: 150));
    await accepted.closeSilently();
    expect(watch.elapsedMilliseconds, inInclusiveRange(190, 450));
  });

  test('connectFirst takes the address that answers', () async {
    final listener = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(listener.close);
    listener.listen((s) => s.destroy());
    final connection = await FrameConnection.connectFirst([
      InternetAddress.loopbackIPv4,
    ], listener.port);
    expect(connection, isNotNull);
    connection!.close();
    expect(
      await FrameConnection.connectFirst(
        [InternetAddress.loopbackIPv4],
        1, // nobody listens
        total: const Duration(milliseconds: 500),
      ),
      isNull,
    );
  });

  group('SecureChannel', () {
    test('an unknown message closes with ERROR, a forgery silently', () async {
      await pair();
      final k = SecretKey.random();
      final channel = SecureChannel(
        accepted,
        sendKey: SecretKey.random(),
        receiveKey: SecretKey.take(k.copyBytes()),
      );
      final sealer = FrameSealer(k);
      final received = StringBuffer();
      client.listen((d) => received.write(d.length));

      // A valid message is delivered.
      client.add(
        lengthPrefixed(
          sealer.seal(const [protocolVersion, Kind.control], [0x88]),
        ),
      );
      expect(await channel.receive(), isA<Buzz>());

      // An unknown type without the ignorable bit: ERROR, then closed.
      client.add(
        lengthPrefixed(
          sealer.seal(const [protocolVersion, Kind.control], [0x30, 1]),
        ),
      );
      expect(await channel.receive(), isNull);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(received.toString(), isNotEmpty, reason: 'ERROR was sent');
      expect(channel.isClosed, isTrue);
    });

    test('a frame that fails authentication closes without a reply', () async {
      await pair();
      final k = SecretKey.random();
      final channel = SecureChannel(
        accepted,
        sendKey: SecretKey.random(),
        receiveKey: SecretKey.take(k.copyBytes()),
      );
      var bytesBack = 0;
      client.listen((d) => bytesBack += d.length);
      final frame = FrameSealer(
        k,
      ).seal(const [protocolVersion, Kind.control], [0x88]);
      frame[frame.length - 1] ^= 1;
      client.add(lengthPrefixed(frame));
      expect(await channel.receive(), isNull);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(bytesBack, 0);
    });
  });
}
