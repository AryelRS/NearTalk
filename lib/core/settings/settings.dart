// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/foundation.dart';
import 'package:neartalk/core/protocol/control.dart';
import 'package:neartalk/core/result.dart';
import 'package:neartalk/core/storage/secure_store.dart';

@immutable
final class Settings {
  const Settings({this.displayName = '', this.onboardingSeen = false});

  /// The name sent in `PAIR_HELLO`; always a valid `name` (protocol v1 §2).
  final String displayName;
  final bool onboardingSeen;
}

/// Local settings document (`architecture.md` §8).
final class SettingsRepository {
  SettingsRepository(this._store);

  final SecureStore _store;
  final _settings = ValueNotifier(const Settings());

  static const _document = 'settings';
  static const _schemaVersion = 1;

  ValueListenable<Settings> get settings => _settings;

  Future<Result<void>> load() async {
    switch (await _store.readJson(_document, schemaVersion: _schemaVersion)) {
      case Err(:final failure):
        return Err(failure);
      case Ok(value: null):
        return const Ok(null);
      case Ok(value: final doc?):
        final name = doc['displayName'];
        final seen = doc['onboardingSeen'];
        if (name is! String || !isValidName(name) || seen is! bool) {
          return const Err(StorageFailure(permanent: true));
        }
        _settings.value = Settings(displayName: name, onboardingSeen: seen);
        return const Ok(null);
    }
  }

  /// Sanitizes [displayName] (OQ-010) and persists.
  Future<Result<void>> update({String? displayName, bool? onboardingSeen}) {
    final current = _settings.value;
    _settings.value = Settings(
      displayName: displayName == null
          ? current.displayName
          : sanitizeName(displayName),
      onboardingSeen: onboardingSeen ?? current.onboardingSeen,
    );
    return _store.writeJson(
      _document,
      schemaVersion: _schemaVersion,
      document: {
        'displayName': _settings.value.displayName,
        'onboardingSeen': _settings.value.onboardingSeen,
      },
    );
  }
}
