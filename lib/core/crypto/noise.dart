// SPDX-License-Identifier: GPL-3.0-or-later
/// Noise Protocol Framework rev. 34 handshakes for NearTalk (ADR-0006,
/// protocol v1 §4–§5): `Noise_KK` between contacts and `Noise_IKpsk1` for
/// pairing, both with `25519_ChaChaPoly_SHA256` from libsodium.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;

import 'package:neartalk/core/crypto/sodium.dart';

/// Noise's maximum message length; longer input fails like any bad message.
const maxNoiseMessage = 65535;

/// What a finished handshake hands over: the final hash `h` and the raw
/// `Split()` keys, which only feed the channel key derivation (protocol v1
/// §5.2). The caller destroys both keys.
typedef HandshakeResult = ({
  Uint8List handshakeHash,
  SecretKey initiatorToResponder,
  SecretKey responderToInitiator,
  Uint8List remoteStatic,
});

enum _Phase { running, complete, finished, failed }

/// One side of a handshake. Every bad message, including one out of order or
/// after the end, throws [CryptoFailure], wipes the state and leaves the
/// handshake failed (ADR-0006 B-02): use a new one per connection. Writing out
/// of turn is a bug and throws [StateError], also wiping the state.
///
/// The caller owns the static key and the psk: the handshake reads them but
/// never destroys them. It owns and wipes everything else.
final class Handshake {
  /// Session between two contacts: both static keys are known (§7.2).
  Handshake.kk({
    required this.initiator,
    required List<int> prologue,
    required SecretKey localStatic,
    required Uint8List remoteStatic,
  }) : _messages = _kk,
       _s = localStatic,
       _rs = _checkedStatic(remoteStatic),
       _psk = null,
       _state = _SymmetricState('Noise_KK_25519_ChaChaPoly_SHA256') {
    _state.mixHash(prologue);
    final local = x25519PublicKey(localStatic);
    _state.mixHash(initiator ? local : remoteStatic);
    _state.mixHash(initiator ? remoteStatic : local);
  }

  /// Pairing, invitee side: the QR gives the inviter's static key and the
  /// one-time [psk] (§4.3).
  Handshake.pairingInvitee({
    required List<int> prologue,
    required SecretKey localStatic,
    required Uint8List inviterStatic,
    required SecretKey this._psk,
  }) : initiator = true,
       _messages = _ikPsk1,
       _s = localStatic,
       _rs = _checkedStatic(inviterStatic),
       _state = _SymmetricState('Noise_IKpsk1_25519_ChaChaPoly_SHA256') {
    _state
      ..mixHash(prologue)
      ..mixHash(inviterStatic);
  }

  /// Pairing, inviter side: learns the invitee's static key from message 1,
  /// which only verifies with the QR's [psk].
  Handshake.pairingInviter({
    required List<int> prologue,
    required SecretKey localStatic,
    required SecretKey this._psk,
  }) : initiator = false,
       _messages = _ikPsk1,
       _s = localStatic,
       _rs = null,
       _state = _SymmetricState('Noise_IKpsk1_25519_ChaChaPoly_SHA256') {
    _state
      ..mixHash(prologue)
      ..mixHash(x25519PublicKey(localStatic));
  }

  static const _kk = [
    ['e', 'es', 'ss'],
    ['e', 'ee', 'se'],
  ];
  static const _ikPsk1 = [
    ['e', 'es', 's', 'ss', 'psk'],
    ['e', 'ee', 'se'],
  ];

  final bool initiator;
  final List<List<String>> _messages;
  final SecretKey _s;
  final SecretKey? _psk;
  final _SymmetricState _state;
  Uint8List? _rs;
  Uint8List? _re;
  SecretKey? _e;
  var _index = 0;
  var _phase = _Phase.running;
  (SecretKey, SecretKey)? _split;

  bool get isComplete => _phase == _Phase.complete;

  /// Fixes the ephemeral key, only to reproduce test vectors (B-04).
  @visibleForTesting
  void debugUseEphemeral(SecretKey ephemeral) {
    if (_index != 0 || _e != null) throw StateError('too late');
    _e = ephemeral;
  }

  /// The next handshake message carrying [payload] (empty in NearTalk, C2).
  Uint8List writeMessage([List<int> payload = const []]) => _guard(() {
    final out = BytesBuilder(copy: false);
    for (final token in _writeTurn()) {
      switch (token) {
        case 'e':
          final e = _e ??= SecretKey.random();
          final pub = x25519PublicKey(e);
          out.add(pub);
          _state.mixHash(pub);
          if (_psk != null) _state.mixPublicKey(pub);
        case 's':
          out.add(_state.encryptAndHash(x25519PublicKey(_s)));
        case 'psk':
          _state.mixKeyAndHash(_psk!);
        default:
          _state.mixDh(_dh(token));
      }
    }
    out.add(_state.encryptAndHash(payload));
    _advance();
    return out.toBytes();
  });

  /// Reads the peer's next message and returns its payload. NearTalk payloads
  /// are empty (protocol v1 §4.3, §7.2): the protocol layer refuses others by
  /// their fixed frame length.
  Uint8List readMessage(List<int> message) => _guard(() {
    if (message.length > maxNoiseMessage) throw const CryptoFailure();
    // A message out of order is the peer's fault, not a bug.
    if (_phase != _Phase.running || _index.isEven == initiator) {
      throw const CryptoFailure();
    }
    final tokens = _messages[_index];
    var offset = 0;
    List<int> take(int n) {
      if (offset + n > message.length) throw const CryptoFailure();
      return message.sublist(offset, offset += n);
    }

    for (final token in tokens) {
      switch (token) {
        case 'e':
          final re = _re = Uint8List.fromList(take(keyLength));
          _state.mixHash(re);
          if (_psk != null) _state.mixPublicKey(re);
        case 's':
          _rs = _state.decryptAndHash(take(keyLength + tagLength));
        case 'psk':
          _state.mixKeyAndHash(_psk!);
        default:
          _state.mixDh(_dh(token));
      }
    }
    final payload = _state.decryptAndHash(message.sublist(offset));
    _advance();
    return payload;
  });

  /// Hands over `h` and the `Split()` keys and wipes everything else (M-06).
  HandshakeResult finish() {
    if (_phase != _Phase.complete) throw StateError('handshake not complete');
    final (i2r, r2i) = _split!;
    final result = (
      handshakeHash: Uint8List.fromList(_state.h),
      initiatorToResponder: i2r,
      responderToInitiator: r2i,
      remoteStatic: _rs!,
    );
    _wipe();
    _phase = _Phase.finished;
    return result;
  }

  /// Wipes a handshake that will not be finished (closed channel, timeout).
  void abandon() {
    if (_phase == _Phase.finished) return;
    _wipe();
    _split?.$1.destroy();
    _split?.$2.destroy();
    _phase = _Phase.failed;
  }

  T _guard<T>(T Function() step) {
    if (_phase == _Phase.failed) throw const CryptoFailure();
    try {
      return step();
    } catch (_) {
      abandon();
      rethrow;
    }
  }

  static Uint8List _checkedStatic(Uint8List key) {
    if (key.length != keyLength) {
      throw ArgumentError(
        'a static key is $keyLength bytes, not ${key.length}',
      );
    }
    return key;
  }

  List<String> _writeTurn() {
    if (_phase != _Phase.running) throw StateError('handshake already done');
    if (_index.isEven != initiator) throw StateError('not our turn');
    return _messages[_index];
  }

  SecretKey _dh(String token) {
    final ours = initiator ? token[0] : token[1];
    final theirs = initiator ? token[1] : token[0];
    return x25519(ours == 'e' ? _e! : _s, theirs == 'e' ? _re! : _rs!);
  }

  void _advance() {
    if (++_index == _messages.length) {
      _split = _state.split();
      _phase = _Phase.complete;
    }
  }

  void _wipe() {
    _state.wipe();
    _e?.destroy();
    _re?.fillRange(0, _re!.length, 0);
  }
}

/// Noise's SymmetricState and its single CipherState.
final class _SymmetricState {
  _SymmetricState(String protocolName) {
    final name = ascii.encode(protocolName);
    h = name.length <= keyLength
        ? (Uint8List(keyLength)..setAll(0, name))
        : sha256(name);
    _ck = SecretKey.take(Uint8List.fromList(h));
  }

  late Uint8List h;
  late SecretKey _ck;
  SecretKey? _k;
  var _n = 0;

  void mixHash(List<int> data) => h = sha256([...h, ...data]);

  /// MixKey with a DH output, which is destroyed afterwards.
  void mixDh(SecretKey dh) {
    try {
      _mixKey(dh);
    } finally {
      dh.destroy();
    }
  }

  /// MixKey with an ephemeral public key (psk modes).
  void mixPublicKey(Uint8List pub) =>
      mixDh(SecretKey.take(Uint8List.fromList(pub)));

  void _mixKey(SecretKey ikm) {
    final [ck, k] = _hkdf(ikm, 2);
    _replace(ck, k);
  }

  void mixKeyAndHash(SecretKey ikm) {
    final [ck, tempH, k] = _hkdf(ikm, 3);
    _replace(ck, k);
    final bytes = tempH.copyBytes();
    tempH.destroy();
    mixHash(bytes);
    bytes.fillRange(0, bytes.length, 0);
  }

  Uint8List encryptAndHash(List<int> plaintext) {
    final k = _k;
    final c = k == null
        ? Uint8List.fromList(plaintext)
        : aeadSeal(k, _n++, h, plaintext);
    mixHash(c);
    return c;
  }

  Uint8List decryptAndHash(List<int> ciphertext) {
    final k = _k;
    final p = k == null
        ? Uint8List.fromList(ciphertext)
        : aeadOpen(k, _n++, h, ciphertext);
    if (p == null) throw const CryptoFailure();
    mixHash(ciphertext);
    return p;
  }

  (SecretKey, SecretKey) split() {
    final empty = SecretKey.take(Uint8List(0));
    try {
      final [k1, k2] = _hkdf(empty, 2);
      return (k1, k2);
    } finally {
      empty.destroy();
    }
  }

  void wipe() {
    _ck.destroy();
    _k?.destroy();
    h.fillRange(0, h.length, 0);
  }

  /// Noise's HKDF(ck, ikm) is RFC 5869 HKDF with salt `ck` and empty info.
  List<SecretKey> _hkdf(SecretKey ikm, int outputs) {
    final out = hkdf(_ck, ikm, length: outputs * keyLength);
    try {
      return [
        for (var i = 0; i < outputs; i++) out.sub(i * keyLength, keyLength),
      ];
    } finally {
      out.destroy();
    }
  }

  void _replace(SecretKey ck, SecretKey k) {
    _ck.destroy();
    _k?.destroy();
    _ck = ck;
    _k = k;
    _n = 0;
  }
}

/// The 15-digit SAS of a pairing (protocol v1 §4.4, ADR-0006 C4):
/// `u64(HKDF("", h, "NearTalk SAS v1", 8)) mod 10^15`.
String safetyNumber(Uint8List handshakeHash) {
  final ikm = SecretKey.take(Uint8List.fromList(handshakeHash));
  final raw = hkdf(null, ikm, info: ascii.encode('NearTalk SAS v1'), length: 8);
  ikm.destroy();
  final bytes = raw.copyBytes();
  raw.destroy();
  var value = BigInt.zero;
  for (final b in bytes) {
    value = (value << 8) | BigInt.from(b);
  }
  bytes.fillRange(0, bytes.length, 0);
  return (value % BigInt.from(10).pow(15)).toString().padLeft(15, '0');
}
