// SPDX-License-Identifier: GPL-3.0-or-later
// F0.5 spike: Noise Protocol Framework (rev. 34) handshake for the patterns
// NearTalk needs, with 25519 + ChaChaPoly + SHA256 from libsodium:
//   - IKpsk1: pairing (initiator knows the inviter's key from the QR; the QR
//     secret is the PSK, mixed into message 1 so the inviter verifies it
//     before answering — security review M-03).
//   - KK:     sessions between paired peers (no static key ever on the wire).
// NN/IK/KKpsk0/IKpsk2 are included because the official test vectors cover them.

import 'dart:convert';
import 'dart:typed_data';

import 'primitives.dart';

class KeyPair {
  KeyPair(this.privateKey) : publicKey = x25519Public(privateKey);
  KeyPair.generate() : this(randomBytes(dhLen));

  final Uint8List privateKey;
  final Uint8List publicKey;
}

class CipherState {
  Uint8List? _k;
  int n = 0;

  bool get hasKey => _k != null;

  void initializeKey(Uint8List? key) {
    _k = key;
    n = 0;
  }

  Uint8List encryptWithAd(List<int> ad, List<int> plaintext) {
    final k = _k;
    if (k == null) return Uint8List.fromList(plaintext);
    return aeadEncrypt(k, n++, ad, plaintext);
  }

  Uint8List decryptWithAd(List<int> ad, List<int> ciphertext) {
    final k = _k;
    if (k == null) return Uint8List.fromList(ciphertext);
    final plain = aeadDecrypt(k, n, ad, ciphertext);
    if (plain == null) throw const NoiseFailure('decryption failed');
    n++;
    return plain;
  }

  /// Explicit-nonce variant for UDP, where packets can be lost or reordered.
  /// The caller sends [nonce] in clear and protects against replay with a
  /// ReplayWindow (mark only after a successful decrypt).
  Uint8List encryptAt(int nonce, List<int> ad, List<int> plaintext) =>
      aeadEncrypt(_k!, nonce, ad, plaintext);

  Uint8List? decryptAt(int nonce, List<int> ad, List<int> ciphertext) =>
      aeadDecrypt(_k!, nonce, ad, ciphertext);
}

class NoiseFailure implements Exception {
  const NoiseFailure(this.message);
  final String message;
  @override
  String toString() => 'NoiseFailure: $message';
}

class _SymmetricState {
  _SymmetricState(String protocolName) {
    final name = utf8.encode(protocolName);
    h = name.length <= hashLen
        ? (Uint8List(hashLen)..setAll(0, name))
        : sha256(name);
    ck = Uint8List.fromList(h);
  }

  final cipher = CipherState();
  late Uint8List ck;
  late Uint8List h;

  List<Uint8List> _hkdf(List<int> ikm, int outputs) {
    final temp = hmacSha256(ck, ikm);
    final out1 = hmacSha256(temp, [1]);
    final out2 = hmacSha256(temp, [...out1, 2]);
    if (outputs == 2) return [out1, out2];
    return [
      out1,
      out2,
      hmacSha256(temp, [...out2, 3]),
    ];
  }

  void mixKey(List<int> ikm) {
    final [newCk, tempK] = _hkdf(ikm, 2);
    ck = newCk;
    cipher.initializeKey(tempK);
  }

  void mixHash(List<int> data) => h = sha256([...h, ...data]);

  void mixKeyAndHash(List<int> ikm) {
    final [newCk, tempH, tempK] = _hkdf(ikm, 3);
    ck = newCk;
    mixHash(tempH);
    cipher.initializeKey(tempK);
  }

  Uint8List encryptAndHash(List<int> plaintext) {
    final c = cipher.encryptWithAd(h, plaintext);
    mixHash(c);
    return c;
  }

  Uint8List decryptAndHash(List<int> ciphertext) {
    final p = cipher.decryptWithAd(h, ciphertext);
    mixHash(ciphertext);
    return p;
  }

  (CipherState, CipherState) split() {
    final [k1, k2] = _hkdf(const [], 2);
    return (CipherState()..initializeKey(k1), CipherState()..initializeKey(k2));
  }
}

enum Pattern { nn, kk, ik, kkPsk0, ikPsk1, ikPsk2 }

const _messages = {
  Pattern.nn: [
    ['e'],
    ['e', 'ee'],
  ],
  Pattern.kk: [
    ['e', 'es', 'ss'],
    ['e', 'ee', 'se'],
  ],
  Pattern.ik: [
    ['e', 'es', 's', 'ss'],
    ['e', 'ee', 'se'],
  ],
  Pattern.kkPsk0: [
    ['psk', 'e', 'es', 'ss'],
    ['e', 'ee', 'se'],
  ],
  Pattern.ikPsk1: [
    ['e', 'es', 's', 'ss', 'psk'],
    ['e', 'ee', 'se'],
  ],
  Pattern.ikPsk2: [
    ['e', 'es', 's', 'ss'],
    ['e', 'ee', 'se', 'psk'],
  ],
};

String protocolName(Pattern p) =>
    'Noise_${switch (p) {
      Pattern.nn => 'NN',
      Pattern.kk => 'KK',
      Pattern.ik => 'IK',
      Pattern.kkPsk0 => 'KKpsk0',
      Pattern.ikPsk1 => 'IKpsk1',
      Pattern.ikPsk2 => 'IKpsk2',
    }}_25519_ChaChaPoly_SHA256';

/// One side of a Noise handshake. After [isComplete], use [send]/[receive].
class Handshake {
  Handshake({
    required this.pattern,
    required this.initiator,
    List<int> prologue = const [],
    this.s,
    Uint8List? rs,
    this.psk,
    KeyPair? ephemeral, // fixed only by test vectors
  }) : _rs = rs,
       _fixedE = ephemeral,
       _ss = _SymmetricState(protocolName(pattern)) {
    _ss.mixHash(prologue);
    // Pre-messages: initiator's static first, then the responder's.
    switch (pattern) {
      case Pattern.kk || Pattern.kkPsk0:
        _ss.mixHash(initiator ? s!.publicKey : rs!);
        _ss.mixHash(initiator ? rs! : s!.publicKey);
      case Pattern.ik || Pattern.ikPsk1 || Pattern.ikPsk2:
        _ss.mixHash(initiator ? rs! : s!.publicKey);
      case Pattern.nn:
        break;
    }
  }

  final Pattern pattern;
  final bool initiator;
  final KeyPair? s;
  final Uint8List? psk;
  final KeyPair? _fixedE;
  final _SymmetricState _ss;
  KeyPair? _e;
  Uint8List? _rs;
  Uint8List? _re;
  int _index = 0;
  CipherState? send;
  CipherState? receive;

  bool get _psk =>
      pattern == Pattern.kkPsk0 ||
      pattern == Pattern.ikPsk1 ||
      pattern == Pattern.ikPsk2;
  bool get isComplete => send != null;
  Uint8List get handshakeHash => _ss.h;

  /// Remote static key: for the pairing responder (IK*), learned during the handshake.
  Uint8List? get remoteStatic => _rs;

  Uint8List writeMessage(List<int> payload) {
    final out = BytesBuilder();
    for (final token in _tokens(writing: true)) {
      switch (token) {
        case 'e':
          final e = _e = _fixedE ?? KeyPair.generate();
          out.add(e.publicKey);
          _ss.mixHash(e.publicKey);
          if (_psk) _ss.mixKey(e.publicKey);
        case 's':
          out.add(_ss.encryptAndHash(s!.publicKey));
        case 'psk':
          _ss.mixKeyAndHash(psk!);
        default:
          _ss.mixKey(_dh(token));
      }
    }
    out.add(_ss.encryptAndHash(payload));
    _advance();
    return out.toBytes();
  }

  Uint8List readMessage(List<int> message) {
    var offset = 0;
    List<int> take(int n) {
      if (offset + n > message.length) {
        throw const NoiseFailure('short message');
      }
      return message.sublist(offset, offset += n);
    }

    for (final token in _tokens(writing: false)) {
      switch (token) {
        case 'e':
          final re = _re = Uint8List.fromList(take(dhLen));
          _ss.mixHash(re);
          if (_psk) _ss.mixKey(re);
        case 's':
          _rs = _ss.decryptAndHash(
            take(_ss.cipher.hasKey ? dhLen + tagLen : dhLen),
          );
        case 'psk':
          _ss.mixKeyAndHash(psk!);
        default:
          _ss.mixKey(_dh(token));
      }
    }
    final payload = _ss.decryptAndHash(message.sublist(offset));
    _advance();
    return payload;
  }

  List<String> _tokens({required bool writing}) {
    final messages = _messages[pattern]!;
    if (_index >= messages.length) {
      throw StateError('handshake already complete');
    }
    final initiatorTurn = _index.isEven;
    if (writing != (initiatorTurn == initiator)) {
      throw StateError('not our turn');
    }
    return messages[_index];
  }

  Uint8List _dh(String token) => switch (token) {
    'ee' => x25519(_e!.privateKey, _re!),
    'ss' => x25519(s!.privateKey, _rs!),
    'es' =>
      initiator ? x25519(_e!.privateKey, _rs!) : x25519(s!.privateKey, _re!),
    'se' =>
      initiator ? x25519(s!.privateKey, _re!) : x25519(_e!.privateKey, _rs!),
    _ => throw StateError('unknown token $token'),
  };

  void _advance() {
    _index++;
    if (_index == _messages[pattern]!.length) {
      final (c1, c2) = _ss.split();
      send = initiator ? c1 : c2;
      receive = initiator ? c2 : c1;
    }
  }
}
