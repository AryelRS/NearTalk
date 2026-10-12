// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:typed_data';

import 'package:neartalk/core/crypto/sodium.dart';
import 'package:neartalk/core/result.dart';
import 'package:neartalk/core/storage/secure_store.dart';

/// This installation's permanent identity (protocol v1 §4.1, ADR-0006).
final class Identity {
  Identity._(this.privateKey, this.deviceId)
    : publicKey = x25519PublicKey(privateKey);

  /// X25519 static key, in guarded native memory for the whole process.
  final SecretKey privateKey;
  final Uint8List publicKey;

  /// Random, 16 bytes; informative only (protocol v1 §4.1).
  final Uint8List deviceId;
}

/// Loads the identity from the [SecureStore], creating it on first use.
final class IdentityRepository {
  IdentityRepository(this._store);

  final SecureStore _store;
  Future<Result<Identity>>? _identity;

  static const _document = 'identity';

  /// Stored as `schemaVersion u8 || private key [32] || device_id [16]`.
  static const _schemaVersion = 1;
  static const _deviceIdLength = 16;
  static const _length = 1 + keyLength + _deviceIdLength;

  /// The identity, or a [StorageFailure] when a stored identity cannot be
  /// read. A stored identity is never replaced silently: contacts know its key.
  Future<Result<Identity>> loadOrCreate() => _identity ??= _loadOnce();

  /// Failures are not cached: a later call retries.
  Future<Result<Identity>> _loadOnce() async {
    try {
      final result = await _load();
      if (result is Err) _identity = null;
      return result;
    } catch (_) {
      _identity = null;
      rethrow;
    }
  }

  Future<Result<Identity>> _load() async {
    switch (await _store.read(_document)) {
      case Err(:final failure):
        return Err(failure);
      case Ok(value: final bytes?):
        if (bytes.length != _length || bytes[0] != _schemaVersion) {
          bytes.fillRange(0, bytes.length, 0);
          return const Err(StorageFailure(permanent: true));
        }
        final deviceId = bytes.sublist(1 + keyLength);
        final key = SecretKey.take(
          Uint8List.sublistView(bytes, 1, 1 + keyLength),
        );
        bytes.fillRange(0, bytes.length, 0);
        return Ok(Identity._(key, deviceId));
      case Ok(value: null):
        final identity = Identity._(
          SecretKey.random(),
          randomBytes(_deviceIdLength),
        );
        final key = identity.privateKey.copyBytes();
        final document = Uint8List(_length)
          ..[0] = _schemaVersion
          ..setAll(1, key)
          ..setAll(1 + keyLength, identity.deviceId);
        key.fillRange(0, keyLength, 0);
        final written = await _store.write(_document, document); // wipes it
        if (written case Err(:final failure)) {
          identity.privateKey.destroy();
          return Err(failure);
        }
        return Ok(identity);
    }
  }
}
