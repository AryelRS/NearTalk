// SPDX-License-Identifier: GPL-3.0-or-later
/// UDP Media datagram encoding, decoding and protocol v1 §6.3 validation.
library;

import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:neartalk/core/crypto/channel.dart';
import 'package:neartalk/core/protocol/opus_packet.dart';
import 'package:neartalk/core/protocol/wire.dart';

/// Header length of a MEDIA datagram: version (1) + kind (1) + rx_index (4) + counter (8) = 14 bytes.
const mediaHeaderLength = 14;

/// Prefix length before counter: version (1) + kind (1) + rx_index (4) = 6 bytes.
const mediaPrefixLength = 6;

/// Maximum MEDIA datagram size: 14 + 8 + 320 + 16 = 358 bytes (§6.3).
const maxMediaDatagramLength = 358;

/// Minimum MEDIA datagram size: 14 + 8 + 0 + 16 = 38 bytes.
const minMediaDatagramLength = 38;

/// Plaintext audio frame unpacked from an authenticated MEDIA datagram.
final class DecodedMediaFrame {
  const DecodedMediaFrame({
    required this.sessionId,
    required this.frameSeq,
    required this.opus,
  });

  final int sessionId;
  final int frameSeq;
  final Uint8List opus;
}

/// Seals audio frames into encrypted UDP MEDIA datagrams (§6.3).
final class MediaSender {
  MediaSender({
    required this.sealer,
    required this.rxIndex,
    required this.sessionId,
  }) : _prefix =
           (ByteData(mediaPrefixLength)
                 ..setUint8(0, protocolVersion)
                 ..setUint8(1, Kind.media)
                 ..setUint32(2, rxIndex))
               .buffer
               .asUint8List();

  final FrameSealer sealer;
  final int rxIndex;
  final int sessionId;
  final Uint8List _prefix;

  /// Encrypts [opus] frame with [frameSeq] into a wire datagram.
  Uint8List sealFrame({required int frameSeq, required Uint8List opus}) {
    final plaintext = Uint8List(8 + opus.length);
    final view = ByteData.sublistView(plaintext);
    view.setUint32(0, sessionId);
    view.setUint32(4, frameSeq);
    plaintext.setRange(8, 8 + opus.length, opus);

    return sealer.seal(_prefix, plaintext);
  }

  void destroy() => sealer.destroy();
}

/// Receives and validates MEDIA datagrams under protocol v1 §6.3 rules.
final class MediaReceiver {
  MediaReceiver({
    required this.opener,
    required this.expectedRxIndex,
    required this.expectedSessionId,
    required this.expectedS,
    required this.expectedFrameMs,
    this.onViolationThresholdExceeded,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final MediaOpener opener;
  final int expectedRxIndex;
  final int expectedSessionId;
  final int expectedS;
  final int expectedFrameMs;
  final void Function()? onViolationThresholdExceeded;
  final DateTime Function() _now;

  var _lastAcceptedSeq = 0;
  var _hasAcceptedAny = false;

  // Rate limiting (§6.3):
  // 1. Unauthenticated: max 2000 datagrams/s per rx_index
  final _unauthTimestamps = <DateTime>[];

  // 2. Authenticated: max 150 datagrams/s per channel
  final _authTimestamps = <DateTime>[];

  // Violations: 50 in 5 s triggers closure
  final _violationTimestamps = <DateTime>[];
  var _violationThresholdHit = false;

  /// Processes raw incoming UDP [datagram]. Returns the decoded frame if
  /// completely valid, or null if dropped (silently or due to violation).
  DecodedMediaFrame? processDatagram(Uint8List datagram) {
    // -------------------------------------------------------------------------
    // Step 1: Unauthenticated checks (failures drop silently, NOT a violation)
    // -------------------------------------------------------------------------
    if (datagram.length < minMediaDatagramLength ||
        datagram.length > maxMediaDatagramLength) {
      return null;
    }

    if (datagram[0] != protocolVersion || datagram[1] != Kind.media) {
      return null;
    }

    final view = ByteData.sublistView(datagram);
    final rxIndex = view.getUint32(2);
    if (rxIndex != expectedRxIndex) {
      return null;
    }

    final now = _now();
    // Rate limit: max 2000 unauthenticated datagrams/s
    _pruneTimestamps(_unauthTimestamps, now, const Duration(seconds: 1));
    if (_unauthTimestamps.length >= 2000) {
      return null;
    }
    _unauthTimestamps.add(now);

    // Decrypt using AEAD and replay window
    final plaintext = opener.open(datagram, mediaHeaderLength);
    if (plaintext == null) {
      return null;
    }

    // -------------------------------------------------------------------------
    // Step 2: Authenticated checks (failures COUNT as violations!)
    // -------------------------------------------------------------------------
    if (plaintext.length < 8) {
      _recordViolation(now);
      return null;
    }

    // Rate limit: max 150 datagrams/s per channel
    _pruneTimestamps(_authTimestamps, now, const Duration(seconds: 1));
    if (_authTimestamps.length >= 150) {
      _recordViolation(now);
      return null;
    }
    _authTimestamps.add(now);

    final plainView = ByteData.sublistView(plaintext);
    final sessionId = plainView.getUint32(0);
    if (sessionId != expectedSessionId) {
      _recordViolation(now);
      return null;
    }

    final frameSeq = plainView.getUint32(4);
    final opus = Uint8List.sublistView(plaintext, 8);

    // Exact constant size S and single-frame mono Opus
    if (opus.length != expectedS ||
        !isValidOpusPacket(
          opus,
          expectedSize: expectedS,
          expectedFrameMs: expectedFrameMs,
        )) {
      _recordViolation(now);
      return null;
    }

    // frame_seq between last accepted (0 initially) - 100 and + 100
    final baseline = _hasAcceptedAny ? _lastAcceptedSeq : 0;
    final diff = frameSeq - baseline;
    if (diff < -100 || diff > 100) {
      _recordViolation(now);
      return null;
    }

    // Datagram accepted!
    _lastAcceptedSeq = frameSeq;
    _hasAcceptedAny = true;

    return DecodedMediaFrame(
      sessionId: sessionId,
      frameSeq: frameSeq,
      opus: opus,
    );
  }

  void _recordViolation(DateTime now) {
    _pruneTimestamps(_violationTimestamps, now, const Duration(seconds: 5));
    _violationTimestamps.add(now);

    if (_violationTimestamps.length >= 50 && !_violationThresholdHit) {
      _violationThresholdHit = true;
      onViolationThresholdExceeded?.call();
    }
  }

  void _pruneTimestamps(List<DateTime> list, DateTime now, Duration window) {
    list.removeWhere((t) => now.difference(t) > window);
  }

  @visibleForTesting
  int get violationCount => _violationTimestamps.length;

  void destroy() => opener.destroy();
}
