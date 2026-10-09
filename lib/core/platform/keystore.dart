// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:neartalk/core/logging/log.dart';
import 'package:neartalk/core/result.dart';

/// Wraps local store documents with a non-exportable Android Keystore key
/// (ADR-0016, AS-005). [context] names the document and is authenticated, so a
/// blob cannot be moved into another document.
///
/// Failures are [StorageFailure]s: permanent when the key is lost or the blob
/// does not authenticate, transient otherwise (T-34).
abstract interface class Keystore {
  Future<Result<Uint8List>> wrap(Uint8List plaintext, String context);

  /// The caller owns the returned plaintext and wipes it.
  Future<Result<Uint8List>> unwrap(Uint8List blob, String context);

  /// Deletes the key: everything it wrapped is lost for good.
  Future<void> reset();
}

/// The Keystore behind `KeystoreChannel.kt`.
final class AndroidKeystore implements Keystore {
  const AndroidKeystore();

  static const _channel = MethodChannel('org.neartalk/keystore');

  /// The app's directory excluded from backups (`getNoBackupFilesDir`).
  static Future<Directory> storageDirectory() async =>
      Directory((await _channel.invokeMethod<String>('storageDir'))!);

  @override
  Future<Result<Uint8List>> wrap(Uint8List plaintext, String context) =>
      _call('wrap', plaintext, context);

  @override
  Future<Result<Uint8List>> unwrap(Uint8List blob, String context) =>
      _call('unwrap', blob, context);

  @override
  Future<void> reset() => _channel.invokeMethod('reset');

  Future<Result<Uint8List>> _call(
    String method,
    Uint8List data,
    String context,
  ) async {
    try {
      final reply = await _channel.invokeMethod<Uint8List>(method, {
        'data': data,
        'context': context,
      });
      // The codec hands back an unmodifiable view: copy it so the caller can
      // wipe it. The codec's own buffer waits for the GC (T-20, ADR-0016).
      return Ok(Uint8List.fromList(reply!));
    } on PlatformException catch (e) {
      // Codes from KeystoreChannel.kt; only these two mean the data is gone.
      final permanent = e.code == 'key_lost' || e.code == 'tampered';
      Log.warning('keystore', '$method failed: ${e.code}');
      return Err(StorageFailure(permanent: permanent));
    } on MissingPluginException {
      // An engine without the channel registered.
      Log.warning('keystore', '$method failed: no channel');
      return const Err(StorageFailure());
    }
  }
}
