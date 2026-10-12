// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:neartalk/core/contacts/contacts.dart';
import 'package:neartalk/core/identity/identity.dart';
import 'package:neartalk/core/platform/keystore.dart';
import 'package:neartalk/core/result.dart';
import 'package:neartalk/core/settings/settings.dart';
import 'package:neartalk/core/storage/secure_store.dart';
import 'package:neartalk/core/transport/discovery.dart';
import 'package:neartalk/core/transport/presence.dart';

/// App-wide services, created once by `main.dart` and passed down explicitly
/// (ADR-0004, `architecture.md` §7).
final class AppDependencies {
  AppDependencies._(
    this.identity, {
    required this.contacts,
    required this.settings,
    required this.discovery,
    required this.presence,
  });

  /// Loaded (or created) at start-up, so a broken store shows up at once.
  final Identity identity;
  final ContactsRepository contacts;
  final SettingsRepository settings;
  final PeerDiscovery discovery;
  final PresenceManager presence;

  /// Opens the local store: identity, settings, contacts, discovery and presence.
  static Future<Result<AppDependencies>> open(
    SecureStore store, {
    PeerDiscovery? discovery,
    PresenceManager? presence,
  }) async {
    final identity = await IdentityRepository(store).loadOrCreate();
    switch (identity) {
      case Err(:final failure):
        return Err(failure);
      case Ok(:final value):
        final contacts = ContactsRepository(store);
        final settings = SettingsRepository(store);
        for (final loaded in [await settings.load(), await contacts.load()]) {
          if (loaded case Err(:final failure)) return Err(failure);
        }
        final disc =
            discovery ?? LanPeerDiscovery(receiveState: settings.receiveState);
        final pres =
            presence ??
            LanPresenceManager(
              identity: value,
              contacts: contacts,
              discovery: disc,
              receiveState: settings.receiveState,
            );
        await disc.start();
        await pres.start();
        return Ok(
          AppDependencies._(
            value,
            contacts: contacts,
            settings: settings,
            discovery: disc,
            presence: pres,
          ),
        );
    }
  }

  /// Stops discovery and presence listeners.
  void dispose() {
    discovery.dispose();
    presence.dispose();
  }

  /// Starts over after a permanent failure (T-34): deletes every document
  /// and the Keystore key. The identity and all contacts are gone for good.
  static Future<void> startOver(SecureStore store, Keystore keystore) async {
    await store.clear();
    await keystore.reset();
  }
}
