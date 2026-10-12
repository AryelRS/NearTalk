// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:convert';
import 'dart:typed_data';

import 'package:neartalk/core/crypto/sodium.dart';
import 'package:neartalk/core/platform/keystore.dart';
import 'package:neartalk/core/result.dart';

/// In-memory stand-in for the Android Keystore: AEAD with the context as AD,
/// so tampering and swapped documents fail like on a device.
final class FakeKeystore implements Keystore {
  var _key = SecretKey.random();
  var _counter = 0;

  /// Makes every call fail transiently, like a busy Keystore.
  bool broken = false;

  /// How long `wrap` takes, to interleave other events with a write.
  Duration wrapDelay = Duration.zero;

  @override
  Future<Result<Uint8List>> wrap(Uint8List plaintext, String context) async {
    if (wrapDelay > Duration.zero) await Future<void>.delayed(wrapDelay);
    if (broken) return const Err(StorageFailure());
    final n = _counter++;
    final header = Uint8List(8)..buffer.asByteData().setUint64(0, n);
    return Ok(
      Uint8List.fromList([
        ...header,
        ...aeadSeal(_key, n, utf8.encode(context), plaintext),
      ]),
    );
  }

  @override
  Future<Result<Uint8List>> unwrap(Uint8List blob, String context) async {
    if (broken) return const Err(StorageFailure());
    if (blob.length < 8) return const Err(StorageFailure(permanent: true));
    final n = blob.buffer.asByteData(blob.offsetInBytes).getUint64(0);
    final plaintext = aeadOpen(_key, n, utf8.encode(context), blob.sublist(8));
    return plaintext == null
        ? const Err(StorageFailure(permanent: true)) // tampered or key lost
        : Ok(plaintext);
  }

  @override
  Future<void> reset() async {
    _key.destroy();
    _key = SecretKey.random();
  }
}
