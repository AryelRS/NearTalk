// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:neartalk/core/contacts/contacts.dart';
import 'package:neartalk/core/identity/identity.dart';
import 'package:neartalk/core/platform/keystore.dart';
import 'package:neartalk/core/result.dart';
import 'package:neartalk/core/settings/settings.dart';
import 'package:neartalk/core/storage/secure_store.dart';

/// App-wide services, created once by `main.dart` and passed down explicitly
/// (ADR-0004, `architecture.md` §7).
final class AppDependencies {
  AppDependencies._(SecureStore store, this.identity)
    : contacts = ContactsRepository(store),
      settings = SettingsRepository(store);

  /// Loaded (or created) at start-up, so a broken store shows up at once.
  final Identity identity;
  final ContactsRepository contacts;
  final SettingsRepository settings;

  /// Opens the local store: identity, settings and contacts.
  static Future<Result<AppDependencies>> open(SecureStore store) async {
    final identity = await IdentityRepository(store).loadOrCreate();
    switch (identity) {
      case Err(:final failure):
        return Err(failure);
      case Ok(:final value):
        final deps = AppDependencies._(store, value);
        for (final loaded in [
          await deps.settings.load(),
          await deps.contacts.load(),
        ]) {
          if (loaded case Err(:final failure)) return Err(failure);
        }
        return Ok(deps);
    }
  }

  /// Starts over after a permanent failure (T-34): deletes every document
  /// and the Keystore key. The identity and all contacts are gone for good.
  static Future<void> startOver(SecureStore store, Keystore keystore) async {
    await store.clear();
    await keystore.reset();
  }
}
