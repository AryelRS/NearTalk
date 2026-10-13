// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/core/crypto/channel.dart';
import 'package:neartalk/core/transport/media_transport.dart';

import '../fixtures.dart';

void main() {
  final frames = fixture('frames');
  final media = frames['media'] as Map<String, dynamic>;
  final negotiated = media['negotiated'] as Map<String, dynamic>;
  final sessionId = negotiated['session_id'] as int;
  final rxIndex = negotiated['rx_index'] as int;
  final frameMs = negotiated['frame_ms'] as int;
  final sBytes = negotiated['S'] as int;

  Uint8List datagram(Object? entry) => hex((entry! as Map)['datagram']);

  test('valid MEDIA datagram vectors decode correctly', () {
    final valid = media['valid'] as List;
    final opener = MediaOpener(secret(frames['key']));
    final receiver = MediaReceiver(
      opener: opener,
      expectedRxIndex: rxIndex,
      expectedSessionId: sessionId,
      expectedS: sBytes,
      expectedFrameMs: frameMs,
    );

    for (final v in valid.take(2)) {
      final map = v as Map<String, dynamic>;
      final d = datagram(map);
      final frame = receiver.processDatagram(d);
      expect(frame, isNotNull);
      expect(frame!.sessionId, sessionId);
      expect(frame.frameSeq, map['frame_seq']);
      expect(toHex(frame.opus), map['opus']);
    }
  });

  test('invalid datagram vectors match protocol violation classification', () {
    final invalid = media['invalid'] as List;

    for (final entry in invalid) {
      final map = entry as Map<String, dynamic>;
      final d = datagram(map);
      final countsAsViolation = map['counts_as_violation'] as bool;
      final reason = map['reason'] as String;

      var violated = false;
      final opener = MediaOpener(secret(frames['key']));
      final receiver = MediaReceiver(
        opener: opener,
        expectedRxIndex: rxIndex,
        expectedSessionId: sessionId,
        expectedS: sBytes,
        expectedFrameMs: frameMs,
        onViolationThresholdExceeded: () {
          violated = true;
        },
      );

      // Prime receiver state with the two valid datagrams as specified in frames.json
      for (final ok in (media['valid'] as List).take(2)) {
        receiver.processDatagram(datagram(ok));
      }

      final initialViolations = receiver.violationCount;
      final result = receiver.processDatagram(d);

      expect(result, isNull, reason: 'invalid datagram should never decode');

      final diff = receiver.violationCount - initialViolations;
      if (countsAsViolation) {
        expect(diff, 1, reason: 'should count as violation: $reason');
      } else {
        expect(diff, 0, reason: 'should NOT count as violation: $reason');
      }
      expect(violated, isFalse);
    }
  });

  test('50 violations in 5 seconds triggers threshold callback', () {
    var thresholdFired = false;
    final currentTime = DateTime(2026, 10, 12, 12, 0, 0);

    final opener = MediaOpener(secret(frames['key']));
    final receiver = MediaReceiver(
      opener: opener,
      expectedRxIndex: rxIndex,
      expectedSessionId: sessionId,
      expectedS: sBytes,
      expectedFrameMs: frameMs,
      now: () => currentTime,
      onViolationThresholdExceeded: () {
        thresholdFired = true;
      },
    );

    // Generate 50 distinct authenticated datagrams with wrong session_id (each has a fresh counter)
    final badSender = MediaSender(
      sealer: FrameSealer(secret(frames['key'])),
      rxIndex: rxIndex,
      sessionId: sessionId + 999, // wrong session ID -> counts as violation
    );
    final validList1 = media['valid'] as List<dynamic>;
    final validEntry1 = validList1.first as Map<String, dynamic>;
    final validOpus = hex(validEntry1['opus'] as String);

    for (var i = 0; i < 49; i++) {
      final badDatagram = badSender.sealFrame(frameSeq: 0, opus: validOpus);
      receiver.processDatagram(badDatagram);
      expect(thresholdFired, isFalse);
    }

    // 50th violation
    final bad50 = badSender.sealFrame(frameSeq: 0, opus: validOpus);
    receiver.processDatagram(bad50);
    expect(thresholdFired, isTrue);
  });

  test('MediaSender produces datagram readable by MediaReceiver', () {
    final sealer = FrameSealer(secret(frames['key']));
    final opener = MediaOpener(secret(frames['key']));

    final sender = MediaSender(
      sealer: sealer,
      rxIndex: rxIndex,
      sessionId: sessionId,
    );
    final receiver = MediaReceiver(
      opener: opener,
      expectedRxIndex: rxIndex,
      expectedSessionId: sessionId,
      expectedS: sBytes,
      expectedFrameMs: frameMs,
    );

    // Valid Opus packet with TOC 0x48 (SILK WB 20 ms, mono, code 0) and length S = 60
    final validList2 = media['valid'] as List<dynamic>;
    final validEntry2 = validList2.first as Map<String, dynamic>;
    final validOpus = hex(validEntry2['opus'] as String);
    final sealed = sender.sealFrame(frameSeq: 0, opus: validOpus);

    final decoded = receiver.processDatagram(sealed);
    expect(decoded, isNotNull);
    expect(decoded!.sessionId, sessionId);
    expect(decoded.frameSeq, 0);
    expect(decoded.opus, validOpus);
  });
}
