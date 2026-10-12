// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/core/crypto/sodium.dart';

import '../fixtures.dart';

void main() {
  test('SecretKey.take wipes the source; a destroyed key is never used', () {
    final source = Uint8List(32)..fillRange(0, 32, 7);
    final key = SecretKey.take(source);
    expect(source, everyElement(0));
    expect(key.copyBytes(), everyElement(7));
    key
      ..destroy()
      ..destroy(); // idempotent
    expect(key.isDestroyed, isTrue);
    expect(key.copyBytes, throwsStateError);
    expect(() => aeadSeal(key, 0, const [], const [1]), throwsStateError);
    expect(() => x25519PublicKey(key), throwsStateError);
  });

  test('primitives check lengths before native code reads (M-05)', () {
    final key = SecretKey.random();
    expect(() => x25519(key, Uint8List(31)), throwsArgumentError);
    expect(() => x25519(key, Uint8List(33)), throwsArgumentError);
    final short = SecretKey.random(16);
    expect(() => x25519PublicKey(short), throwsArgumentError);
    expect(() => aeadSeal(short, 0, const [], const []), throwsArgumentError);
    expect(() => aeadSeal(key, -1, const [], const []), throwsArgumentError);
    expect(aeadOpen(key, 0, const [], Uint8List(tagLength - 1)), isNull);
    expect(() => hkdf(null, key, length: 0), throwsRangeError);
    expect(() => hkdf(null, key, length: 255 * 32 + 1), throwsRangeError);
    expect(() => key.sub(30, 4), throwsRangeError);
  });

  test('AEAD round trip binds key, counter and AD', () {
    final key = SecretKey.random();
    final sealed = aeadSeal(key, 5, const [1, 2], const [3, 4, 5]);
    expect(aeadOpen(key, 5, const [1, 2], sealed), [3, 4, 5]);
    expect(aeadOpen(key, 6, const [1, 2], sealed), isNull);
    expect(aeadOpen(key, 5, const [1, 3], sealed), isNull);
    expect(aeadOpen(SecretKey.random(), 5, const [1, 2], sealed), isNull);
  });

  test('every low-order X25519 encoding is rejected', () {
    const points = [
      '0000000000000000000000000000000000000000000000000000000000000000',
      '0100000000000000000000000000000000000000000000000000000000000000',
      'e0eb7a7c3b41b8ae1656e3faf19fc46ada098deb9c32b1fd866205165f49b800',
      '5f9c95bca3508c24b1d0b1559c83ef5b04445cc4581c8e86d8224eddd09f1157',
      'ecffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f',
      'edffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f',
      'eeffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f',
    ];
    final key = SecretKey.random();
    for (final point in points) {
      final u = hex(point);
      expect(
        () => x25519(key, u),
        throwsA(isA<CryptoFailure>()),
        reason: point,
      );
      final highBit = Uint8List.fromList(u)..[31] |= 0x80;
      expect(() => x25519(key, highBit), throwsA(isA<CryptoFailure>()));
    }
  });

  test('X25519 agrees and HKDF is deterministic', () {
    final a = SecretKey.random(), b = SecretKey.random();
    final ab = x25519(a, x25519PublicKey(b));
    final ba = x25519(b, x25519PublicKey(a));
    expect(ab.copyBytes(), ba.copyBytes());
    expect(
      hkdf(ab, ba, info: const [1]).copyBytes(),
      hkdf(ba, ab, info: const [1]).copyBytes(),
    );
    expect(randomBytes(16), isNot(randomBytes(16)));
  });
}
