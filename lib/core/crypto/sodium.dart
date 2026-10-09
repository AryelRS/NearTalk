// SPDX-License-Identifier: GPL-3.0-or-later
/// libsodium primitives for NearTalk (ADR-0006).
///
/// The only file that touches libsodium. Every primitive comes from libsodium;
/// this file only moves bytes, checks each length before native code reads it
/// (security review M-05) and wipes native buffers before freeing them.
library;

import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:sodium/sodium.ffi.dart';

/// Length of X25519 keys, ChaCha20-Poly1305 keys and SHA-256 digests.
const keyLength = 32;

/// Length of a Poly1305 tag.
const tagLength = 16;

/// Initialized on first use, so no primitive can run before `sodium_init`.
final LibSodiumFFI _sodium = () {
  const lib = LibSodiumFFI();
  if (lib.sodium_init() < 0) throw StateError('sodium_init failed');
  return lib;
}();

/// The only failure of a cryptographic check (ADR-0006 B-02). It never says
/// why: callers drop the input silently or close the channel.
final class CryptoFailure implements Exception {
  const CryptoFailure();

  @override
  String toString() => 'CryptoFailure';
}

/// A secret in guarded native memory from `sodium_malloc` (M-06), never in
/// the Dart heap. [destroy] wipes and frees it; a finalizer does the same for
/// a key dropped without [destroy].
// ponytail: one sodium_malloc per key, transient Noise keys included; a KK
// handshake costs 13-15 ms on the Redmi instead of 1.9 ms. Before F1.6 tries
// candidates (C2), move transient keys to one guarded arena per handshake.
final class SecretKey implements Finalizable {
  SecretKey._(this.length) : _ptr = _secureAlloc(length) {
    _finalizer.attach(this, _ptr.cast(), detach: this);
  }

  /// Moves [bytes] into a new key and wipes [bytes].
  factory SecretKey.take(Uint8List bytes) {
    final key = SecretKey._(bytes.length).._bytes.setAll(0, bytes);
    bytes.fillRange(0, bytes.length, 0);
    return key;
  }

  /// [length] bytes from libsodium's CSPRNG.
  factory SecretKey.random([int length = keyLength]) {
    final key = SecretKey._(length);
    _sodium.randombytes_buf(key._live.cast(), length);
    return key;
  }

  static final _finalizer = NativeFinalizer(_sodium.sodium_freePtr!);

  final int length;
  Pointer<UnsignedChar> _ptr;

  bool get isDestroyed => _ptr == nullptr;

  Pointer<UnsignedChar> get _live {
    if (_ptr == nullptr) throw StateError('SecretKey used after destroy');
    return _ptr;
  }

  Uint8List get _bytes => _live.cast<Uint8>().asTypedList(length);

  /// A new key with [count] bytes of this one from [offset].
  SecretKey sub(int offset, int count) {
    RangeError.checkValidRange(offset, offset + count, length);
    // Native to native: a `sublist` would leave a copy in the Dart heap.
    return SecretKey._(count).._bytes.setRange(0, count, _bytes, offset);
  }

  /// A copy in the Dart heap, only to wrap the key for storage or to compare
  /// it in tests. The caller wipes it as soon as possible (T-20).
  Uint8List copyBytes() => Uint8List.fromList(_bytes);

  void destroy() {
    if (_ptr == nullptr) return;
    _finalizer.detach(this);
    _sodium.sodium_free(_ptr.cast());
    _ptr = nullptr;
  }
}

Pointer<UnsignedChar> _secureAlloc(int length) {
  if (length < 0) throw ArgumentError.value(length, 'length');
  final ptr = _sodium.sodium_malloc(length == 0 ? 1 : length);
  if (ptr == nullptr) throw StateError('sodium_malloc failed');
  return ptr.cast();
}

void _checkLength(List<int> bytes, int length, String name) {
  if (bytes.length != length) {
    throw ArgumentError('$name must be $length bytes, not ${bytes.length}');
  }
}

void _checkKey(SecretKey key, String name) {
  if (key.length != keyLength) {
    throw ArgumentError('$name must be $keyLength bytes, not ${key.length}');
  }
}

/// Runs [body] with [data] copied into native memory, wiped afterwards.
R _withCopy<R>(List<int> data, R Function(Pointer<UnsignedChar> ptr) body) {
  final ptr = calloc<UnsignedChar>(data.isEmpty ? 1 : data.length);
  try {
    ptr.cast<Uint8>().asTypedList(data.length).setAll(0, data);
    return body(ptr);
  } finally {
    _sodium.sodium_memzero(ptr.cast(), data.length);
    calloc.free(ptr);
  }
}

/// Runs [body] on a zeroed native buffer of [length] bytes and returns a copy.
Uint8List _output(int length, void Function(Pointer<UnsignedChar> out) body) =>
    _withCopy(Uint8List(length), (out) {
      body(out);
      return Uint8List.fromList(out.cast<Uint8>().asTypedList(length));
    });

/// Public random bytes (identifiers, not keys).
Uint8List randomBytes(int length) =>
    _output(length, (out) => _sodium.randombytes_buf(out.cast(), length));

Uint8List sha256(List<int> data) => _withCopy(
  data,
  (input) => _output(
    keyLength,
    (out) => _sodium.crypto_hash_sha256(out, input, data.length),
  ),
);

Uint8List x25519PublicKey(SecretKey privateKey) {
  _checkKey(privateKey, 'X25519 private key');
  return _output(keyLength, (out) {
    if (_sodium.crypto_scalarmult_curve25519_base(out, privateKey._live) != 0) {
      throw const CryptoFailure();
    }
  });
}

/// X25519. Throws [CryptoFailure] for a low-order [publicKey] (libsodium
/// rejects an all-zero result).
SecretKey x25519(SecretKey privateKey, List<int> publicKey) {
  _checkKey(privateKey, 'X25519 private key');
  _checkLength(publicKey, keyLength, 'X25519 public key');
  final shared = SecretKey._(keyLength);
  final rc = _withCopy(
    publicKey,
    (pk) => _sodium.crypto_scalarmult_curve25519(
      shared._live,
      privateKey._live,
      pk,
    ),
  );
  if (rc != 0) {
    shared.destroy();
    throw const CryptoFailure();
  }
  return shared;
}

/// HKDF-SHA256 (RFC 5869). A null [salt] is the empty salt, which HMAC treats
/// like 32 zero bytes.
SecretKey hkdf(
  SecretKey? salt,
  SecretKey ikm, {
  List<int> info = const [],
  int length = keyLength,
}) {
  RangeError.checkValueInInterval(length, 1, 255 * keyLength, 'length');
  final prk = SecretKey._(keyLength);
  try {
    final extracted = _sodium.crypto_kdf_hkdf_sha256_extract(
      prk._live,
      salt?._live ?? nullptr,
      salt?.length ?? 0,
      ikm._live,
      ikm.length,
    );
    final out = SecretKey._(length);
    final expanded = _withCopy(
      info,
      (ctx) => _sodium.crypto_kdf_hkdf_sha256_expand(
        out._live,
        length,
        ctx.cast(),
        info.length,
        prk._live,
      ),
    );
    if (extracted != 0 || expanded != 0) {
      out.destroy();
      throw const CryptoFailure();
    }
    return out;
  } finally {
    prk.destroy();
  }
}

/// The Noise ChaChaPoly nonce: 4 zero bytes and the counter as u64
/// little-endian (protocol v1 §5.4).
Uint8List _nonce(int counter) {
  if (counter < 0) throw ArgumentError.value(counter, 'counter');
  return Uint8List(12)
    ..buffer.asByteData().setUint64(4, counter, Endian.little);
}

/// ChaCha20-Poly1305 IETF: ciphertext followed by the 16-byte tag.
Uint8List aeadSeal(
  SecretKey key,
  int counter,
  List<int> ad,
  List<int> plaintext,
) {
  _checkKey(key, 'AEAD key');
  return _withCopy(
    _nonce(counter),
    (nonce) => _withCopy(
      ad,
      (a) => _withCopy(
        plaintext,
        (m) => _output(
          plaintext.length + tagLength,
          (out) => _sodium.crypto_aead_chacha20poly1305_ietf_encrypt(
            out,
            nullptr,
            m,
            plaintext.length,
            a,
            ad.length,
            nullptr,
            nonce,
            key._live,
          ),
        ),
      ),
    ),
  );
}

/// The plaintext, or null when authentication fails.
Uint8List? aeadOpen(
  SecretKey key,
  int counter,
  List<int> ad,
  List<int> ciphertext,
) {
  _checkKey(key, 'AEAD key');
  if (ciphertext.length < tagLength) return null;
  final length = ciphertext.length - tagLength;
  return _withCopy(
    _nonce(counter),
    (nonce) => _withCopy(
      ad,
      (a) => _withCopy(ciphertext, (c) {
        Uint8List? plaintext;
        _withCopy(Uint8List(length), (out) {
          final rc = _sodium.crypto_aead_chacha20poly1305_ietf_decrypt(
            out,
            nullptr,
            nullptr,
            c,
            ciphertext.length,
            a,
            ad.length,
            nonce,
            key._live,
          );
          if (rc == 0) {
            plaintext = Uint8List.fromList(
              out.cast<Uint8>().asTypedList(length),
            );
          }
        });
        return plaintext;
      }),
    ),
  );
}
