// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:io';
import 'dart:ui' show Locale;

import 'package:flutter/foundation.dart';
import 'package:neartalk/app/voice_notices.dart';
import 'package:neartalk/core/audio/audio_service.dart';
import 'package:neartalk/core/audio/native_audio.dart';
import 'package:neartalk/core/contacts/contacts.dart';
import 'package:neartalk/core/identity/identity.dart';
import 'package:neartalk/core/platform/device.dart';
import 'package:neartalk/core/platform/foreground_service.dart';
import 'package:neartalk/core/platform/keystore.dart';
import 'package:neartalk/core/policy/policy.dart';
import 'package:neartalk/core/result.dart';
import 'package:neartalk/core/session/session.dart';
import 'package:neartalk/core/settings/settings.dart';
import 'package:neartalk/core/storage/secure_store.dart';
import 'package:neartalk/core/transport/discovery.dart';
import 'package:neartalk/l10n/gen/app_localizations.dart';

/// What the receiver policy needs from the device, read again for every
/// incoming request (OQ-011, ADR-0014).
@visibleForTesting
Future<DeviceConditions> readDeviceConditions(
  ForegroundPlatform fg, {
  Future<bool> Function() canNotifyVoice = Device.canNotifyVoice,
}) async {
  final (
    screenLocked,
    systemDoNotDisturb,
    inCall,
    notificationsAvailable,
  ) = await (
    fg.isScreenLocked(),
    fg.isSystemDndActive(),
    fg.isInCall(),
    canNotifyVoice(),
  ).wait;
  return DeviceConditions(
    screenLocked: screenLocked,
    systemDoNotDisturb: systemDoNotDisturb,
    inPhoneCall: inCall,
    canNotifyVoice: notificationsAvailable,
  );
}

/// App-wide services, created once by `main.dart` and passed down explicitly
/// (ADR-0004, `architecture.md` §7).
final class AppDependencies {
  AppDependencies._(
    this.identity,
    this._actionsSubscription,
    this._receiveStateListener,
    this._voiceNotices, {
    required this.contacts,
    required this.settings,
    required this.discovery,
    required this.session,
    required this.audioService,
    required this.foreground,
    required this.lastExitInfo,
    required this.appVisible,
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
  final VoidCallback _receiveStateListener;
  final VoiceNotices _voiceNotices;

  /// The app's UI is on screen; the shell keeps it current (TD-020).
  final ValueNotifier<bool> appVisible;

  /// Clears the last exit info banner after user acknowledgment.
  void dismissLastExitInfo() {
    lastExitInfo.value = null;
  }

  /// Opens the local store: identity, settings, contacts, discovery and session.
  static Future<Result<AppDependencies>> open(
    SecureStore store, {
    PeerDiscovery? discovery,
    SessionManager? session,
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
            LanSessionManager(
              identity: value,
              contacts: contacts,
              discovery: disc,
              receiveState: settings.receiveState,
              audioService: audio,
              deviceConditionsProvider: () => readDeviceConditions(fg),
            );

        // The service keeps reception alive while it can happen (ADR-0002).
        final initialState = settings.receiveState.value;
        if (initialState == ReceiveState.available ||
            initialState == ReceiveState.favoritesOnly) {
          await fg.startService(state: initialState);
        }

        // Platform calls never throw (MethodChannelForegroundPlatform swallows
        // errors), so the listeners below fire and forget.
        void onReceiveStateChanged() {
          final currentState = settings.receiveState.value;
          switch (currentState) {
            case ReceiveState.available || ReceiveState.favoritesOnly:
              unawaited(fg.startService(state: currentState));
            case ReceiveState.doNotDisturb:
              unawaited(fg.updateService(state: currentState));
            case ReceiveState.offline:
              unawaited(fg.stopService());
          }
        }

        settings.receiveState.addListener(onReceiveStateChanged);

        // ignore: cancel_subscriptions, cancelled in dispose
        final actionsSub = fg.actions.listen((action) {
          final next = switch (action) {
            ForegroundAction.dnd => ReceiveState.doNotDisturb,
            ForegroundAction.disconnect => ReceiveState.offline,
          };
          // A failed write keeps the previous state visible (T-38).
          unawaited(settings.update(receiveState: next));
        });

        await disc.start();
        await sess.start();

        final appVisible = ValueNotifier(true);
        final voiceNotices = VoiceNotices(
          session: sess,
          foreground: fg,
          contacts: contacts,
          settings: settings,
          appVisible: appVisible,
          // Notifications have no BuildContext; Spanish is the only locale.
          l10n: lookupAppLocalizations(const Locale('es')),
        );

        return Ok(
          AppDependencies._(
            value,
            actionsSub,
            onReceiveStateChanged,
            voiceNotices,
            contacts: contacts,
            settings: settings,
            discovery: disc,
            session: sess,
            audioService: audio,
            foreground: fg,
            lastExitInfo: lastExitInfoNotifier,
            appVisible: appVisible,
          ),
        );
    }
  }

  /// Stops discovery, session, foreground listeners and audio.
  void dispose() {
    settings.receiveState.removeListener(_receiveStateListener);
    unawaited(_actionsSubscription.cancel());
    _voiceNotices.dispose();
    appVisible.dispose();
    discovery.dispose();
    session.dispose();
    unawaited(audioService.dispose());
    foreground.dispose();
    lastExitInfo.dispose();
    contacts.dispose();
  }

  /// Starts over after a permanent failure (T-34): deletes every document
  /// and the Keystore key. The identity and all contacts are gone for good.
  static Future<void> startOver(SecureStore store, Keystore keystore) async {
    await store.clear();
    await keystore.reset();
  }
}
