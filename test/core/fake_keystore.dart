// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:convert';
import 'dart:typed_data';

import 'package:neartalk/core/crypto/sodium.dart';
import 'package:neartalk/core/platform/keystore.dart';

/// In-memory stand-in for the Android Keystore: AEAD with the context as AD,
/// so tampering and swapped documents fail like on a device.
final class FakeKeystore implements Keystore {
  final _key = SecretKey.random();
  var _counter = 0;

  /// Makes every call fail, like a lost Keystore key.
  bool broken = false;

  @override
  Future<Uint8List?> wrap(Uint8List plaintext, String context) async {
    if (broken) return null;
    final n = _counter++;
    final header = Uint8List(8)..buffer.asByteData().setUint64(0, n);
    return Uint8List.fromList([
      ...header,
      ...aeadSeal(_key, n, utf8.encode(context), plaintext),
    ]);
  }

  @override
  Future<Uint8List?> unwrap(Uint8List blob, String context) async {
    if (broken || blob.length < 8) return null;
    final n = blob.buffer.asByteData(blob.offsetInBytes).getUint64(0);
    return aeadOpen(_key, n, utf8.encode(context), blob.sublist(8));
  }
}
