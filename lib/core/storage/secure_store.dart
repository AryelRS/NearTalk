// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';
import 'dart:typed_data';

import 'package:neartalk/core/platform/keystore.dart';
import 'package:neartalk/core/result.dart';

/// Encrypted local documents (ADR-0016): one file per document in a directory
/// excluded from backups, wrapped by the [Keystore] and replaced atomically.
// ponytail: every write rewrites the whole document; fine for tens of contacts
// (AS-016), revisit with ADR-0016 if documents grow.
/// Every document starts with its own `schemaVersion` (`docs/release.md` §6).
final class SecureStore {
  SecureStore(this._directory, this._keystore);

  final Directory _directory;
  final Keystore _keystore;

  static final _validName = RegExp(r'^[a-z][a-z0-9_]*$');

  /// The last write of each document; the next one waits for it.
  final _writes = <String, Future<void>>{};

  /// The document, `Ok(null)` if it was never written, or a
  /// [StorageFailure] if it exists but cannot be read.
  Future<Result<Uint8List?>> read(String name) async {
    final file = _file(name);
    await _writes[name]; // read our own pending writes
    try {
      final plaintext = await _keystore.unwrap(await file.readAsBytes(), name);
      return plaintext == null ? const Err(StorageFailure()) : Ok(plaintext);
    } on PathNotFoundException {
      return const Ok(null);
    } on FileSystemException {
      return const Err(StorageFailure());
    }
  }

  /// Replaces the document: after a crash it holds the old or the new
  /// version, never a mix. Writes to one document run one at a time, in call
  /// order, so they never share the temporary file. Wipes [data].
  Future<Result<void>> write(String name, Uint8List data) {
    final file = _file(name);
    final previous = _writes[name] ?? Future<void>.value();
    final result = previous.then((_) => _replace(file, name, data));
    _writes[name] = result.then((_) {}, onError: (_) {});
    return result;
  }

  Future<Result<void>> _replace(File file, String name, Uint8List data) async {
    final Uint8List? blob;
    try {
      blob = await _keystore.wrap(data, name);
    } finally {
      data.fillRange(0, data.length, 0);
    }
    if (blob == null) return const Err(StorageFailure());
    try {
      await _directory.create(recursive: true);
      final temp = File('${file.path}.tmp');
      await temp.writeAsBytes(blob, flush: true);
      await temp.rename(file.path);
      return const Ok(null);
    } on FileSystemException {
      return const Err(StorageFailure());
    }
  }

  File _file(String name) {
    if (!_validName.hasMatch(name)) {
      throw ArgumentError.value(name, 'name', 'not a document name');
    }
    return File('${_directory.path}/$name.bin');
  }
}
