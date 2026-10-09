// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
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
      return await _keystore.unwrap(await file.readAsBytes(), name);
    } on PathNotFoundException {
      return const Ok(null);
    } on FileSystemException {
      return const Err(StorageFailure());
    }
  }

  /// A JSON document of [schemaVersion]: `Ok(null)` if it was never written,
  /// a [StorageFailure] if it cannot be read or has another schema version
  /// (no migration exists yet; `docs/release.md` §6).
  Future<Result<Map<String, dynamic>?>> readJson(
    String name, {
    required int schemaVersion,
  }) async {
    switch (await read(name)) {
      case Err(:final failure):
        return Err(failure);
      case Ok(value: null):
        return const Ok(null);
      case Ok(value: final bytes?):
        try {
          final doc = jsonDecode(utf8.decode(bytes));
          if (doc is Map<String, dynamic> &&
              doc['schemaVersion'] == schemaVersion) {
            return Ok(doc);
          }
        } on FormatException {
          // Falls through: unreadable.
        }
        return const Err(StorageFailure(permanent: true));
    }
  }

  Future<Result<void>> writeJson(
    String name, {
    required int schemaVersion,
    required Map<String, Object?> document,
  }) => write(
    name,
    utf8.encode(jsonEncode({'schemaVersion': schemaVersion, ...document})),
  );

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
    final Result<Uint8List> wrapped;
    try {
      wrapped = await _keystore.wrap(data, name);
    } finally {
      data.fillRange(0, data.length, 0);
    }
    final Uint8List blob;
    switch (wrapped) {
      case Err(:final failure):
        return Err(failure);
      case Ok(:final value):
        blob = value;
    }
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

  /// Deletes every document; with [Keystore.reset], starting over (T-34).
  Future<void> clear() async {
    await Future.wait(_writes.values);
    try {
      await _directory.delete(recursive: true);
    } on PathNotFoundException {
      // Nothing stored yet.
    }
  }

  File _file(String name) {
    if (!_validName.hasMatch(name)) {
      throw ArgumentError.value(name, 'name', 'not a document name');
    }
    return File('${_directory.path}/$name.bin');
  }
}
