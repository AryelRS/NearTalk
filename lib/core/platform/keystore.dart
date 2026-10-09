// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter/services.dart';

/// Wraps local store documents with a non-exportable Android Keystore key
/// (ADR-0016, AS-005). [context] names the document and is authenticated, so a
/// blob cannot be moved into another document.
abstract interface class Keystore {
  /// The wrapped blob, or null if the Keystore failed.
  Future<Uint8List?> wrap(Uint8List plaintext, String context);

  /// The plaintext, or null if the blob does not authenticate (tampered,
  /// another document or a lost Keystore key).
  Future<Uint8List?> unwrap(Uint8List blob, String context);
}

/// The Keystore behind `KeystoreChannel.kt`.
final class AndroidKeystore implements Keystore {
  const AndroidKeystore();

  static const _channel = MethodChannel('org.neartalk/keystore');

  /// The app's directory excluded from backups (`getNoBackupFilesDir`).
  static Future<Directory> storageDirectory() async =>
      Directory((await _channel.invokeMethod<String>('storageDir'))!);

  @override
  Future<Uint8List?> wrap(Uint8List plaintext, String context) =>
      _call('wrap', plaintext, context);

  @override
  Future<Uint8List?> unwrap(Uint8List blob, String context) =>
      _call('unwrap', blob, context);

  Future<Uint8List?> _call(
    String method,
    Uint8List data,
    String context,
  ) async {
    try {
      return await _channel.invokeMethod<Uint8List>(method, {
        'data': data,
        'context': context,
      });
    } on PlatformException {
      return null;
    }
  }
}
