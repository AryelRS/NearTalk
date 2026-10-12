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

  var _queue = Future<void>.value();

  /// Sanitizes [displayName] (OQ-010) and persists; the new value is
  /// published only once it is on disk (T-38). Changes apply in call order.
  Future<Result<void>> update({String? displayName, bool? onboardingSeen}) {
    final result = _queue.then((_) async {
      final current = _settings.value;
      final next = Settings(
        displayName: displayName == null
            ? current.displayName
            : sanitizeName(displayName),
        onboardingSeen: onboardingSeen ?? current.onboardingSeen,
      );
      final saved = await _store.writeJson(
        _document,
        schemaVersion: _schemaVersion,
        document: {
          'displayName': next.displayName,
          'onboardingSeen': next.onboardingSeen,
        },
      );
      if (saved is Ok) _settings.value = next;
      return saved;
    });
    _queue = result.then((_) {}, onError: (_) {});
    return result;
  }
}
