// SPDX-License-Identifier: GPL-3.0-or-later
/// Common wire format of protocol v1 (§5.1, §6.1, §6.2).
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:neartalk/core/crypto/sodium.dart';

const protocolVersion = 1;

/// Frame kinds (§6.1).
abstract final class Kind {
  static const hsPair1 = 0x01;
  static const hsPair2 = 0x02;
  static const hsSession1 = 0x03;
  static const hsSession2 = 0x04;
  static const control = 0x10;
  static const media = 0x20;
}

/// Fixed lengths of handshake frames, header included (§6.1).
const handshakeFrameLength = {
  Kind.hsPair1: 98,
  Kind.hsPair2: 50,
  Kind.hsSession1: 50,
  Kind.hsSession2: 50,
};

/// `version || kind || counter`: the AD of a CONTROL frame (§6.2).
const controlHeaderLength = 10;

/// Largest TCP frame, without its length prefix (§6.2).
const maxFrameLength = 512;

final _label = ascii.encode('NearTalk');

/// Prologue of a session handshake (§5.1, ADR-0006 C5).
final Uint8List sessionPrologue = Uint8List.fromList([..._label, 1, 2]);

/// Prologue of a pairing handshake: binds it to the exact QR (§4.3).
Uint8List pairingPrologue(List<int> qrPayload) =>
    Uint8List.fromList([..._label, 1, 1, ...sha256(qrPayload)]);

/// Prefixes [frame] with its u16 length (§6.2).
Uint8List lengthPrefixed(List<int> frame) {
  RangeError.checkValueInInterval(frame.length, 2, maxFrameLength, 'frame');
  return Uint8List(frame.length + 2)
    ..buffer.asByteData().setUint16(0, frame.length)
    ..setAll(2, frame);
}

/// Splits a TCP byte stream into frames (§6.2).
final class FrameReader {
  final _pending = BytesBuilder();

  /// Whether part of a frame is waiting for more bytes (the 5 s limit).
  bool get hasPartialFrame => _pending.isNotEmpty;

  /// The frames completed by [chunk], or null when a length prefix is out of
  /// range and the connection must close.
  List<Uint8List>? add(List<int> chunk) {
    _pending.add(chunk);
    final bytes = _pending.takeBytes();
    final frames = <Uint8List>[];
    var offset = 0;
    while (bytes.length - offset >= 2) {
      final length = bytes[offset] << 8 | bytes[offset + 1];
      if (length < 2 || length > maxFrameLength) return null;
      if (bytes.length - offset - 2 < length) break;
      frames.add(Uint8List.sublistView(bytes, offset + 2, offset + 2 + length));
      offset += 2 + length;
    }
    _pending.add(Uint8List.sublistView(bytes, offset));
    return frames;
  }
}
