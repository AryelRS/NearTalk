// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:neartalk/core/audio/audio_service.dart';
import 'package:neartalk/core/audio/native_audio.dart';
import 'package:neartalk/core/contacts/contacts.dart';
import 'package:neartalk/core/identity/identity.dart';
import 'package:neartalk/core/platform/foreground_service.dart';
import 'package:neartalk/core/platform/keystore.dart';
import 'package:neartalk/core/policy/policy.dart';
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
    this.identity,
    this._actionsSubscription,
    this._restartsSubscription,
    this._receiveStateListener, {
    required this.contacts,
    required this.settings,
    required this.discovery,
    required this.session,
    required this.audioService,
    required this.foreground,
    required this.lastExitInfo,
  });

  /// Loaded (or created) at start-up, so a broken store shows up at once.
  final Identity identity;
  final ContactsRepository contacts;
  final SettingsRepository settings;
  final PeerDiscovery discovery;
  final SessionManager session;
  final AudioService audioService;
  final ForegroundPlatform foreground;

  /// Tracks the previous process termination reason (spec §12).
  final ValueNotifier<ExitInfo?> lastExitInfo;

  final StreamSubscription<ForegroundAction> _actionsSubscription;
  final StreamSubscription<bool> _restartsSubscription;
  final VoidCallback _receiveStateListener;

  /// Exposes [session] as a [PresenceManager] for backwards compatibility.
  PresenceManager get presence => session;

  /// Clears the last exit info banner after user acknowledgment.
  void dismissLastExitInfo() {
    lastExitInfo.value = null;
  }

  /// Opens the local store: identity, settings, contacts, discovery, session and presence.
  static Future<Result<AppDependencies>> open(
    SecureStore store, {
    PeerDiscovery? discovery,
    SessionManager? session,
    PresenceManager? presence,
    AudioService? audioService,
    ForegroundPlatform? foregroundPlatform,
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

        final fg =
            foregroundPlatform ??
            (Platform.isAndroid
                ? MethodChannelForegroundPlatform()
                : MemoryForegroundPlatform());
        final exitInfo = await fg.getLastExitInfo();
        final lastExitInfoNotifier = ValueNotifier<ExitInfo?>(exitInfo);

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
                    deviceConditionsProvider: () async {
                      final dnd = await fg.isSystemDndActive();
                      final locked = await fg.isScreenLocked();
                      return DeviceConditions(
                        screenLocked: locked,
                        systemDoNotDisturb: dnd,
                        inPhoneCall: false,
                      );
                    },
                  ));

        // Synchronize foreground service with receive state
        final initialState = settings.receiveState.value;
        if (initialState == ReceiveState.available ||
            initialState == ReceiveState.favoritesOnly) {
          await fg.startService(state: initialState);
        }

        void onReceiveStateChanged() {
          final currentState = settings.receiveState.value;
          switch (currentState) {
            case ReceiveState.available || ReceiveState.favoritesOnly:
              fg.startService(state: currentState);
            case ReceiveState.doNotDisturb:
              fg.updateService(state: currentState);
            case ReceiveState.offline:
              fg.stopService();
          }
        }

        settings.receiveState.addListener(onReceiveStateChanged);

        // ignore: cancel_subscriptions
        final actionsSub = fg.actions.listen((action) {
          switch (action) {
            case ForegroundAction.dnd:
              settings.update(receiveState: ReceiveState.doNotDisturb);
            case ForegroundAction.disconnect:
              settings.update(receiveState: ReceiveState.offline);
          }
        });

        // ignore: cancel_subscriptions
        final restartsSub = fg.restarts.listen((restarted) {
          if (restarted) {
            // Service was restarted by system: start in conservative state (ADR-0002).
          }
        });

        await disc.start();
        await sess.start();

        return Ok(
          AppDependencies._(
            value,
            actionsSub,
            restartsSub,
            onReceiveStateChanged,
            contacts: contacts,
            settings: settings,
            discovery: disc,
            session: sess,
            audioService: audio,
            foreground: fg,
            lastExitInfo: lastExitInfoNotifier,
          ),
        );
    }
  }

  /// Stops discovery, session, foreground listeners and audio.
  void dispose() {
    settings.receiveState.removeListener(_receiveStateListener);
    _actionsSubscription.cancel();
    _restartsSubscription.cancel();
    discovery.dispose();
    session.dispose();
    audioService.dispose();
    foreground.dispose();
  }

  /// Starts over after a permanent failure (T-34): deletes every document
  /// and the Keystore key. The identity and all contacts are gone for good.
  static Future<void> startOver(SecureStore store, Keystore keystore) async {
    await store.clear();
    await keystore.reset();
  }
}
