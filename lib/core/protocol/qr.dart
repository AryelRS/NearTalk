// SPDX-License-Identifier: GPL-3.0-or-later
/// The pairing invitation shown as a QR (protocol v1 §4.2, ADR-0006 C3).
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:neartalk/core/crypto/sodium.dart';
import 'package:neartalk/core/protocol/wire.dart';
import 'package:neartalk/core/result.dart';

const _prefix = 'neartalk:';
const _marker = [0x4e, 0x54, 0x50]; // "NTP"
const _fixedLength = 3 + 1 + 16 + 32 + 32 + 2 + 2 + 1;
final _base64Url = RegExp(r'^[A-Za-z0-9_-]*$');

/// A parsed invitation. [psk] is the one-time secret; [prologue] binds the
/// pairing handshake to this exact QR.
final class PairingInvite {
  PairingInvite._({
    required this.deviceId,
    required this.inviterKey,
    required this.psk,
    required this.expiresIn,
    required this.port,
    required this.addresses,
    required this.prologue,
  });

  final Uint8List deviceId;
  final Uint8List inviterKey;
  final SecretKey psk;

  /// Seconds; only a hint for the invitee's UI (the inviter enforces it).
  final int expiresIn;
  final int port;
  final List<InternetAddress> addresses;
  final Uint8List prologue;
}

/// Parses a scanned QR text strictly (§4.2). Fails with [InvalidQrFailure],
/// incompatible when it is a NearTalk invitation of another version.
Result<PairingInvite> parseInvite(String text) {
  if (!text.startsWith(_prefix)) return const Err(InvalidQrFailure());
  final data = text.substring(_prefix.length);
  if (!_base64Url.hasMatch(data)) return const Err(InvalidQrFailure());
  final Uint8List payload;
  try {
    payload = base64Url.decode(base64Url.normalize(data));
  } on FormatException {
    return const Err(InvalidQrFailure());
  }
  try {
    // Canonical only: the same bytes must encode back to the same text.
    if (base64Url.encode(payload).replaceAll('=', '') != data) {
      return const Err(InvalidQrFailure());
    }
    return _parse(payload);
  } finally {
    payload.fillRange(0, payload.length, 0); // it holds the psk
  }
}

Result<PairingInvite> _parse(Uint8List p) {
  if (p.length < 4 || !_startsWith(p, _marker)) {
    return const Err(InvalidQrFailure());
  }
  if (p[3] != protocolVersion) {
    return const Err(InvalidQrFailure(incompatible: true));
  }
  if (p.length < _fixedLength) return const Err(InvalidQrFailure());
  final view = ByteData.sublistView(p);
  final expiresIn = view.getUint16(84), port = view.getUint16(86);
  final count = p[88];
  if (count < 1 || count > 4 || p.length != _fixedLength + 4 * count) {
    return const Err(InvalidQrFailure());
  }
  final inviterKey = Uint8List.fromList(p.sublist(20, 52));
  final addresses = [
    for (var i = 0; i < count; i++)
      InternetAddress.fromRawAddress(p.sublist(89 + 4 * i, 93 + 4 * i)),
  ];
  if (expiresIn < 30 ||
      expiresIn > 300 ||
      port == 0 ||
      _isLowOrder(inviterKey) ||
      !addresses.every(isLocalIPv4)) {
    return const Err(InvalidQrFailure());
  }
  return Ok(
    PairingInvite._(
      deviceId: Uint8List.fromList(p.sublist(4, 20)),
      inviterKey: inviterKey,
      // One copy, taken (and wiped) by the key: a `sublist` would leave another.
      psk: SecretKey.take(Uint8List.fromList(Uint8List.sublistView(p, 52, 84))),
      expiresIn: expiresIn,
      port: port,
      addresses: addresses,
      prologue: pairingPrologue(p),
    ),
  );
}

/// The QR text for an invitation and the prologue its handshake uses.
({String text, Uint8List prologue}) encodeInvite({
  required Uint8List deviceId,
  required Uint8List inviterKey,
  required SecretKey psk,
  required int port,
  required List<InternetAddress> addresses,
  int expiresIn = 120,
}) {
  if (deviceId.length != 16 || inviterKey.length != 32 || psk.length != 32) {
    throw ArgumentError('wrong key or identifier length');
  }
  RangeError.checkValueInInterval(expiresIn, 30, 300, 'expiresIn');
  RangeError.checkValueInInterval(port, 1, 65535, 'port');
  RangeError.checkValueInInterval(addresses.length, 1, 4, 'addresses');
  if (!addresses.every(isLocalIPv4)) throw ArgumentError('not a local IPv4');
  final secret = psk.copyBytes();
  final payload = Uint8List(_fixedLength + 4 * addresses.length)
    ..setAll(0, [..._marker, protocolVersion])
    ..setAll(4, deviceId)
    ..setAll(20, inviterKey)
    ..setAll(52, secret)
    ..buffer.asByteData().setUint16(84, expiresIn)
    ..buffer.asByteData().setUint16(86, port);
  secret.fillRange(0, secret.length, 0);
  payload[88] = addresses.length;
  for (final (i, a) in addresses.indexed) {
    payload.setAll(89 + 4 * i, a.rawAddress);
  }
  final text = _prefix + base64Url.encode(payload).replaceAll('=', '');
  final prologue = pairingPrologue(payload);
  payload.fillRange(0, payload.length, 0);
  return (text: text, prologue: prologue);
}

/// Private (10/8, 172.16/12, 192.168/16) or link-local (169.254/16) IPv4:
/// the only addresses NearTalk connects to (§4.2, §7.1, T-29).
bool isLocalIPv4(InternetAddress a) {
  if (a.type != InternetAddressType.IPv4) return false;
  final [b0, b1, ...] = a.rawAddress;
  return b0 == 10 ||
      (b0 == 172 && b1 >= 16 && b1 <= 31) ||
      (b0 == 192 && b1 == 168) ||
      (b0 == 169 && b1 == 254);
}

/// u = 0 and u = 1; libsodium rejects the other low-order points at DH time.
bool _isLowOrder(Uint8List key) =>
    key.skip(1).every((b) => b == 0) && (key[0] == 0 || key[0] == 1);

bool _startsWith(Uint8List bytes, List<int> prefix) {
  for (var i = 0; i < prefix.length; i++) {
    if (bytes[i] != prefix[i]) return false;
  }
  return true;
}
