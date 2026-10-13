// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:neartalk/core/audio/audio_service.dart';
import 'package:neartalk/core/audio/native_audio.dart';
import 'package:neartalk/core/contacts/contacts.dart';
import 'package:neartalk/core/identity/identity.dart';
import 'package:neartalk/core/platform/keystore.dart';
import 'package:neartalk/core/result.dart';
import 'package:neartalk/core/session/session.dart';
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
    required this.session,
    required this.audioService,
  });

  /// Loaded (or created) at start-up, so a broken store shows up at once.
  final Identity identity;
  final ContactsRepository contacts;
  final SettingsRepository settings;
  final PeerDiscovery discovery;
  final SessionManager session;
  final AudioService audioService;

  /// Exposes [session] as a [PresenceManager] for backwards compatibility.
  PresenceManager get presence => session;

  /// Opens the local store: identity, settings, contacts, discovery, session and presence.
  static Future<Result<AppDependencies>> open(
    SecureStore store, {
    PeerDiscovery? discovery,
    SessionManager? session,
    PresenceManager? presence,
    AudioService? audioService,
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
        final audio =
            audioService ??
            (NativeAudio.open() != null
                ? PlatformAudioService()
                : MemoryAudioService());
        final sess =
            session ??
            (presence is SessionManager
                ? presence
                : LanSessionManager(
                    identity: value,
                    contacts: contacts,
                    discovery: disc,
                    receiveState: settings.receiveState,
                    audioService: audio,
                  ));
        await disc.start();
        await sess.start();
        return Ok(
          AppDependencies._(
            value,
            contacts: contacts,
            settings: settings,
            discovery: disc,
            session: sess,
            audioService: audio,
          ),
        );
    }
  }

  /// Stops discovery and session listeners.
  void dispose() {
    discovery.dispose();
    session.dispose();
    audioService.dispose();
  }

  /// Starts over after a permanent failure (T-34): deletes every document
  /// and the Keystore key. The identity and all contacts are gone for good.
  static Future<void> startOver(SecureStore store, Keystore keystore) async {
    await store.clear();
    await keystore.reset();
  }
}
