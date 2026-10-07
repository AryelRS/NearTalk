// SPDX-License-Identifier: GPL-3.0-or-later
// F0.5 spike: the only file that touches libsodium. Every primitive comes from
// libsodium (ADR-0006: no home-made cryptography); this file only marshals bytes.

import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:sodium/sodium.ffi.dart';

const dhLen = 32;
const hashLen = 32;
const keyLen = 32;
const tagLen = 16;

const _lib = LibSodiumFFI();
var _initialized = false;

void sodiumInit() {
  if (_initialized) return;
  if (_lib.sodium_init() < 0) throw StateError('sodium_init failed');
  _initialized = true;
}

/// Native buffer that is wiped with sodium_memzero before being freed.
final class _Buf {
  _Buf(int length)
    : length = length,
      ptr = calloc<UnsignedChar>(length == 0 ? 1 : length);

  factory _Buf.of(List<int> bytes) => _Buf(bytes.length)..view.setAll(0, bytes);

  final int length;
  final Pointer<UnsignedChar> ptr;

  Uint8List get view => ptr.cast<Uint8>().asTypedList(length);
  Uint8List copy() => Uint8List.fromList(view);

  void free() {
    _lib.sodium_memzero(ptr.cast(), length);
    calloc.free(ptr);
  }
}

T _using<T>(List<_Buf> bufs, T Function() body) {
  try {
    return body();
  } finally {
    for (final b in bufs) {
      b.free();
    }
  }
}

Uint8List randomBytes(int n) {
  final out = _Buf(n);
  return _using([out], () {
    _lib.randombytes_buf(out.ptr.cast(), n);
    return out.copy();
  });
}

Uint8List sha256(List<int> data) {
  final out = _Buf(hashLen), input = _Buf.of(data);
  return _using([out, input], () {
    _lib.crypto_hash_sha256(out.ptr, input.ptr, data.length);
    return out.copy();
  });
}

/// HMAC-SHA256 with a 32-byte key (all Noise HKDF keys are HASHLEN = 32 bytes).
Uint8List hmacSha256(List<int> key, List<int> data) {
  if (key.length != keyLen) throw ArgumentError('HMAC key must be 32 bytes');
  final out = _Buf(hashLen), k = _Buf.of(key), input = _Buf.of(data);
  return _using([out, k, input], () {
    _lib.crypto_auth_hmacsha256(out.ptr, input.ptr, data.length, k.ptr);
    return out.copy();
  });
}

Uint8List x25519Public(List<int> privateKey) {
  final out = _Buf(dhLen), sk = _Buf.of(privateKey);
  return _using([out, sk], () {
    _lib.crypto_scalarmult_curve25519_base(out.ptr, sk.ptr);
    return out.copy();
  });
}

/// X25519. Fails closed on low-order points (libsodium returns -1).
Uint8List x25519(List<int> privateKey, List<int> publicKey) {
  final out = _Buf(dhLen), sk = _Buf.of(privateKey), pk = _Buf.of(publicKey);
  return _using([out, sk, pk], () {
    if (_lib.crypto_scalarmult_curve25519(out.ptr, sk.ptr, pk.ptr) != 0) {
      throw StateError('invalid X25519 public key');
    }
    return out.copy();
  });
}

/// Noise ChaChaPoly nonce: 32 bits of zeros followed by the 64-bit
/// little-endian counter (RFC 7539 / IETF variant).
_Buf _nonce(int n) {
  final buf = _Buf(12);
  ByteData.sublistView(buf.view).setUint64(4, n, Endian.little);
  return buf;
}

Uint8List aeadEncrypt(List<int> key, int n, List<int> ad, List<int> plaintext) {
  final out = _Buf(plaintext.length + tagLen),
      k = _Buf.of(key),
      nonce = _nonce(n),
      a = _Buf.of(ad),
      m = _Buf.of(plaintext);
  return _using([out, k, nonce, a, m], () {
    _lib.crypto_aead_chacha20poly1305_ietf_encrypt(
      out.ptr,
      nullptr,
      m.ptr,
      plaintext.length,
      a.ptr,
      ad.length,
      nullptr,
      nonce.ptr,
      k.ptr,
    );
    return out.copy();
  });
}

/// Returns null when authentication fails.
Uint8List? aeadDecrypt(
  List<int> key,
  int n,
  List<int> ad,
  List<int> ciphertext,
) {
  if (ciphertext.length < tagLen) return null;
  final out = _Buf(ciphertext.length - tagLen),
      k = _Buf.of(key),
      nonce = _nonce(n),
      a = _Buf.of(ad),
      c = _Buf.of(ciphertext);
  return _using([out, k, nonce, a, c], () {
    final rc = _lib.crypto_aead_chacha20poly1305_ietf_decrypt(
      out.ptr,
      nullptr,
      nullptr,
      c.ptr,
      ciphertext.length,
      a.ptr,
      ad.length,
      nonce.ptr,
      k.ptr,
    );
    return rc == 0 ? out.copy() : null;
  });
}
