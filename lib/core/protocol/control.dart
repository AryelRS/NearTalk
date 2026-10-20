// SPDX-License-Identifier: GPL-3.0-or-later
/// Control messages of protocol v1 (§9): the plaintext inside CONTROL frames.
library;

import 'dart:convert';
import 'dart:typed_data';

/// `ERROR` codes (§12).
enum ProtocolError {
  malformed(1),
  unsupportedMessage(2),
  unexpectedMessage(3),
  limitExceeded(4),
  internal(5);

  const ProtocolError(this.code);
  final int code;
}

enum StatusState { available, doNotDisturb, unavailable }

enum TxEndReason { released, limit, cancelled, error }

enum CloseReason { idle, lifetime, offline, done }

sealed class ControlMessage {
  const ControlMessage();

  int get type;

  /// The body after `msg_type`.
  List<int> get _body => const [];

  Uint8List encode() => Uint8List.fromList([type, ..._body]);
}

final class Status extends ControlMessage {
  const Status(this.state);
  final StatusState state;
  @override
  int get type => 0x01;
  @override
  List<int> get _body => [state.index];
}

final class TxRequest extends ControlMessage {
  const TxRequest({
    required this.sessionId,
    required this.frameMs,
    required this.bitrateKbps,
    required this.fec,
  });
  final int sessionId, frameMs, bitrateKbps;
  final bool fec;
  @override
  int get type => 0x02;
  @override
  List<int> get _body => [
    ..._u32(sessionId),
    1, // Opus
    frameMs,
    bitrateKbps,
    fec ? 1 : 0,
  ];
}

final class TxAccept extends ControlMessage {
  const TxAccept({
    required this.sessionId,
    required this.rxIndex,
    required this.mediaPort,
  });
  final int sessionId, rxIndex, mediaPort;
  @override
  int get type => 0x03;
  @override
  List<int> get _body => [
    ..._u32(sessionId),
    ..._u32(rxIndex),
    ..._u16(mediaPort),
  ];
}

final class TxReject extends ControlMessage {
  const TxReject(this.sessionId);
  final int sessionId;
  @override
  int get type => 0x04;
  @override
  List<int> get _body => _u32(sessionId);
}

final class TxEnd extends ControlMessage {
  const TxEnd({
    required this.sessionId,
    required this.frameCount,
    required this.reason,
  });
  final int sessionId, frameCount;
  final TxEndReason reason;
  @override
  int get type => 0x05;
  @override
  List<int> get _body => [
    ..._u32(sessionId),
    ..._u32(frameCount),
    reason.index,
  ];
}

final class TxStop extends ControlMessage {
  const TxStop(this.sessionId);
  final int sessionId;
  @override
  int get type => 0x06;
  @override
  List<int> get _body => _u32(sessionId);
}

final class Unpair extends ControlMessage {
  const Unpair();
  @override
  int get type => 0x07;
}

final class Close extends ControlMessage {
  const Close(this.reason);
  final CloseReason reason;
  @override
  int get type => 0x08;
  @override
  List<int> get _body => [reason.index];
}

final class ErrorMessage extends ControlMessage {
  const ErrorMessage(this.error, this.refMsgType);
  final ProtocolError error;
  final int refMsgType;
  @override
  int get type => 0x09;
  @override
  List<int> get _body => [error.code, refMsgType];
}

final class RxReport extends ControlMessage {
  const RxReport({required this.sessionId, required this.lossPermille});
  final int sessionId, lossPermille;
  @override
  int get type => 0x87;
  @override
  List<int> get _body => [..._u32(sessionId), ..._u16(lossPermille)];
}

final class Buzz extends ControlMessage {
  const Buzz();
  @override
  int get type => 0x88;
}

/// The initiator confirms the first `STATUS` of a channel (protocol v1 §7.3,
/// revision 4): only then are later changes of `STATUS` sent to it (T-41).
final class StatusAck extends ControlMessage {
  const StatusAck();
  @override
  int get type => 0x8A;
}

final class PairHello extends ControlMessage {
  PairHello({required this.deviceId, required this.name}) {
    if (deviceId.length != 16) throw ArgumentError('device_id is 16 bytes');
    if (!isValidName(name)) throw ArgumentError('not a valid name');
  }
  final Uint8List deviceId;
  final String name;
  @override
  int get type => 0x20;
  @override
  List<int> get _body {
    final bytes = utf8.encode(name);
    return [...deviceId, bytes.length, ...bytes];
  }
}

/// `PAIR_CONFIRM`, `PAIR_COMMIT` and `PAIR_COMMIT_ACK` carry the pairing's
/// handshake hash `h` (§4.5).
sealed class PairingHash extends ControlMessage {
  PairingHash(this.h) {
    if (h.length != 32) throw ArgumentError('h is 32 bytes');
  }
  final Uint8List h;
  @override
  List<int> get _body => h;
}

final class PairConfirm extends PairingHash {
  PairConfirm(super.h);
  @override
  int get type => 0x21;
}

final class PairCommit extends PairingHash {
  PairCommit(super.h);
  @override
  int get type => 0x22;
}

final class PairCommitAck extends PairingHash {
  PairCommitAck(super.h);
  @override
  int get type => 0x23;
}

final class PairAbort extends ControlMessage {
  const PairAbort();
  @override
  int get type => 0x24;
}

/// What a control plaintext decodes to.
sealed class Decoded {
  const Decoded();
}

final class Valid extends Decoded {
  const Valid(this.message);
  final ControlMessage message;
}

/// Unknown but ignorable (high bit of `msg_type` set): drop and continue.
final class Ignored extends Decoded {
  const Ignored();
}

/// The channel closes with `ERROR(error, refMsgType)` (§12).
final class Invalid extends Decoded {
  const Invalid(this.error, this.refMsgType);
  final ProtocolError error;
  final int refMsgType;
}

/// Decodes a control plaintext strictly: wrong lengths, trailing bytes and
/// out-of-range fields are [ProtocolError.malformed] (§2).
Decoded decodeControl(Uint8List plaintext) {
  if (plaintext.isEmpty) return const Invalid(ProtocolError.malformed, 0);
  final type = plaintext[0];
  final body = Uint8List.sublistView(plaintext, 1);
  final message = switch (type) {
    0x01 => _decodeStatus(body),
    0x02 => _decodeTxRequest(body),
    0x03 => _decodeTxAccept(body),
    0x04 => body.length == 4 ? TxReject(_readU32(body, 0)) : null,
    0x05 => _decodeTxEnd(body),
    0x06 => body.length == 4 ? TxStop(_readU32(body, 0)) : null,
    0x07 => body.isEmpty ? const Unpair() : null,
    0x08 =>
      body.length == 1 && body[0] < CloseReason.values.length
          ? Close(CloseReason.values[body[0]])
          : null,
    0x09 => _decodeError(body),
    0x87 => _decodeRxReport(body),
    0x88 => body.isEmpty ? const Buzz() : null,
    0x8A => body.isEmpty ? const StatusAck() : null,
    0x20 => _decodePairHello(body),
    0x21 => body.length == 32 ? PairConfirm(Uint8List.fromList(body)) : null,
    0x22 => body.length == 32 ? PairCommit(Uint8List.fromList(body)) : null,
    0x23 => body.length == 32 ? PairCommitAck(Uint8List.fromList(body)) : null,
    0x24 => body.isEmpty ? const PairAbort() : null,
    _ => null,
  };
  if (message != null) return Valid(message);
  if (_known.contains(type)) return Invalid(ProtocolError.malformed, type);
  if (type & 0x80 != 0) return const Ignored(); // ignorable (§9)
  return Invalid(ProtocolError.unsupportedMessage, type);
}

const _known = {
  0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08, 0x09, //
  0x20, 0x21, 0x22, 0x23, 0x24, 0x87, 0x88, 0x8A,
};

ControlMessage? _decodeStatus(Uint8List b) =>
    b.length == 1 && b[0] < StatusState.values.length
    ? Status(StatusState.values[b[0]])
    : null;

ControlMessage? _decodeTxRequest(Uint8List b) {
  if (b.length != 8 || b[4] != 1) return null;
  final frameMs = b[5], bitrate = b[6];
  if (!const {10, 20, 40}.contains(frameMs) || bitrate < 6 || bitrate > 64) {
    return null;
  }
  return TxRequest(
    sessionId: _readU32(b, 0),
    frameMs: frameMs,
    bitrateKbps: bitrate,
    fec: b[7] & 1 != 0, // other flag bits are reserved and ignored
  );
}

ControlMessage? _decodeTxAccept(Uint8List b) {
  if (b.length != 10) return null;
  final port = b[8] << 8 | b[9];
  if (port == 0) return null;
  return TxAccept(
    sessionId: _readU32(b, 0),
    rxIndex: _readU32(b, 4),
    mediaPort: port,
  );
}

ControlMessage? _decodeTxEnd(Uint8List b) =>
    b.length == 9 && b[8] < TxEndReason.values.length
    ? TxEnd(
        sessionId: _readU32(b, 0),
        frameCount: _readU32(b, 4),
        reason: TxEndReason.values[b[8]],
      )
    : null;

ControlMessage? _decodeError(Uint8List b) {
  if (b.length != 2) return null;
  final error = ProtocolError.values.where((e) => e.code == b[0]);
  return error.isEmpty ? null : ErrorMessage(error.single, b[1]);
}

ControlMessage? _decodeRxReport(Uint8List b) {
  if (b.length != 6) return null;
  final loss = b[4] << 8 | b[5];
  return loss > 1000
      ? null
      : RxReport(sessionId: _readU32(b, 0), lossPermille: loss);
}

ControlMessage? _decodePairHello(Uint8List b) {
  if (b.length < 17 || b.length != 17 + b[16]) return null;
  final name = decodeName(Uint8List.sublistView(b, 17));
  return name == null
      ? null
      : PairHello(deviceId: Uint8List.fromList(b.sublist(0, 16)), name: name);
}

/// The `name` type (§2): well-formed UTF-8, 0–64 bytes, at most 32 code
/// points, no control, bidi or invisible characters. Null if invalid.
String? decodeName(Uint8List bytes) {
  if (bytes.length > 64) return null;
  try {
    final name = utf8.decode(bytes); // rejects overlongs and surrogates
    // The decoder silently drops a leading BOM: insist on the exact bytes.
    if (utf8.encode(name).length != bytes.length) return null;
    return isValidName(name) ? name : null;
  } on FormatException {
    return null;
  }
}

bool isValidName(String name) =>
    utf8.encode(name).length <= 64 &&
    name.runes.length <= 32 &&
    !name.runes.any(_forbidden);

/// [input] made into a valid `name`: forbidden characters removed, spaces
/// trimmed and cut at a code point boundary to 32 code points and 64 bytes
/// (§2, OQ-010).
String sanitizeName(String input) {
  final kept = String.fromCharCodes(
    input.runes.where((r) => !_forbidden(r)),
  ).trim().runes.toList();
  var end = kept.length < 32 ? kept.length : 32;
  while (utf8.encode(String.fromCharCodes(kept.take(end))).length > 64) {
    end--;
  }
  return String.fromCharCodes(kept.take(end)).trimRight();
}

bool _forbidden(int r) =>
    r < 0x20 ||
    (r >= 0x7F && r <= 0x9F) ||
    r == 0x061C ||
    (r >= 0x200B && r <= 0x200F) ||
    r == 0x2028 ||
    r == 0x2029 ||
    (r >= 0x202A && r <= 0x202E) ||
    r == 0x2060 ||
    (r >= 0x2066 && r <= 0x2069) ||
    r == 0xFEFF;

List<int> _u16(int v) => [v >> 8 & 0xFF, v & 0xFF];

List<int> _u32(int v) => [
  v >> 24 & 0xFF,
  v >> 16 & 0xFF,
  v >> 8 & 0xFF,
  v & 0xFF,
];

int _readU32(Uint8List b, int offset) =>
    b[offset] << 24 | b[offset + 1] << 16 | b[offset + 2] << 8 | b[offset + 3];
