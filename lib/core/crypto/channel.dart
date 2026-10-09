// SPDX-License-Identifier: GPL-3.0-or-later
/// Channel keys and frame ciphers (protocol v1 §5, ADR-0006 C1).
///
/// A frame is `header || counter u64 || ciphertext`, and the AD is everything
/// before the ciphertext, so the whole cleartext header is authenticated. The
/// protocol layer owns the header (`version || kind`, plus `rx_index` for
/// media); this file owns keys, counters and the replay window.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:neartalk/core/crypto/noise.dart';
import 'package:neartalk/core/crypto/sodium.dart';

/// Counters stay below 2^48 (§5.3).
const maxCounter = 1 << 48;

/// Keys of one channel. Only the initiator sends media (protocol v1 §5.2), so
/// there is no responder-to-initiator media key; pairing channels derive no
/// media key.
typedef ChannelKeys = ({
  SecretKey controlI2R,
  SecretKey controlR2I,
  SecretKey? mediaI2R,
});

/// Derives a channel's keys from a finished handshake (§5.2) and destroys its
/// `Split()` keys.
ChannelKeys deriveChannelKeys(
  HandshakeResult handshake, {
  required bool media,
}) {
  final salt = SecretKey.take(Uint8List.fromList(handshake.handshakeHash));
  final i2r = handshake.initiatorToResponder;
  final r2i = handshake.responderToInitiator;
  try {
    final control = ascii.encode('NearTalk v1 control');
    return (
      controlI2R: hkdf(salt, i2r, info: control),
      controlR2I: hkdf(salt, r2i, info: control),
      mediaI2R: media
          ? hkdf(salt, i2r, info: ascii.encode('NearTalk v1 media'))
          : null,
    );
  } finally {
    salt.destroy();
    i2r.destroy();
    r2i.destroy();
  }
}

/// Encrypts one direction of a channel. The counter lives here, starts at 0
/// and advances on every call, even if encryption fails (C1.1).
final class FrameSealer {
  FrameSealer(this._key);

  final SecretKey _key;
  var _next = 0;

  /// The counter the next frame will use; the protocol keeps 2^48 − 1 for
  /// `CLOSE(lifetime)` on control (§5.3).
  int get nextCounter => _next;

  /// `header || counter || ciphertext`. Throws [StateError] once the counter
  /// is exhausted or after [destroy]: never a frame in clear.
  Uint8List seal(List<int> header, List<int> plaintext) {
    if (_next >= maxCounter) throw StateError('counter exhausted');
    final counter = _next++;
    final ad = _header(header, counter);
    return (BytesBuilder(copy: false)
          ..add(ad)
          ..add(aeadSeal(_key, counter, ad, plaintext)))
        .toBytes();
  }

  /// Jumps the counter forward, only to test its limit.
  @visibleForTesting
  void debugSkipTo(int counter) {
    if (counter < _next) throw StateError('counters never go back');
    _next = counter;
  }

  void destroy() => _key.destroy();
}

/// Opens control frames (TCP): only the next counter is valid (§5.3).
final class ControlOpener {
  ControlOpener(this._key);

  final SecretKey _key;
  var _expected = 0;

  /// The plaintext, or null when the frame must close the channel: wrong
  /// counter or failed authentication. [headerLength] includes the counter.
  Uint8List? open(Uint8List frame, int headerLength) {
    final counter = _counter(frame, headerLength);
    if (counter != _expected) return null;
    final plaintext = _open(_key, frame, headerLength, counter);
    if (plaintext != null) _expected++;
    return plaintext;
  }

  void destroy() => _key.destroy();
}

/// Opens media datagrams (UDP) behind a 128-counter anti-replay window
/// (§5.3). Checking, decrypting and marking happen in one call (M-04).
final class MediaOpener {
  MediaOpener(this._key);

  static const window = 128;

  final SecretKey _key;
  final _seen = List<bool>.filled(window, false);
  var _top = -1;

  /// The plaintext, or null to drop the datagram silently.
  Uint8List? open(Uint8List datagram, int headerLength) {
    final counter = _counter(datagram, headerLength);
    if (counter < 0 || !_fresh(counter)) return null;
    final plaintext = _open(_key, datagram, headerLength, counter);
    if (plaintext != null) _mark(counter);
    return plaintext;
  }

  void destroy() => _key.destroy();

  bool _fresh(int c) => c > _top || (_top - c < window && !_seen[c % window]);

  void _mark(int c) {
    if (c > _top) {
      // Forget the slots the window slides past.
      for (var n = _top + 1; n < c && n <= _top + window; n++) {
        _seen[n % window] = false;
      }
      _top = c;
    }
    _seen[c % window] = true;
  }
}

Uint8List _header(List<int> prefix, int counter) => Uint8List(prefix.length + 8)
  ..setAll(0, prefix)
  ..buffer.asByteData().setUint64(prefix.length, counter);

/// The frame's counter, or −1 if the frame is too short or the counter is
/// out of range.
int _counter(Uint8List frame, int headerLength) {
  if (headerLength < 8 || frame.length < headerLength + tagLength) return -1;
  final view = ByteData.sublistView(frame);
  // Read as two halves: u64 values ≥ 2^63 would be negative in a Dart int.
  final high = view.getUint32(headerLength - 8);
  final low = view.getUint32(headerLength - 4);
  if (high >= maxCounter >> 32) return -1;
  return high << 32 | low;
}

Uint8List? _open(SecretKey key, Uint8List frame, int headerLength, int c) =>
    aeadOpen(
      key,
      c,
      Uint8List.sublistView(frame, 0, headerLength),
      Uint8List.sublistView(frame, headerLength),
    );
