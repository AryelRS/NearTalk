// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:neartalk/core/contacts/contacts.dart';
import 'package:neartalk/core/platform/foreground_service.dart';
import 'package:neartalk/core/policy/policy.dart';
import 'package:neartalk/core/session/session.dart';
import 'package:neartalk/core/settings/settings.dart';
import 'package:neartalk/l10n/gen/app_localizations.dart';

/// Incoming voice outside the app (OQ-001, ADR-0014, TD-020): a system
/// notification for a request that asks first while the app is not in
/// front, for a notify-only transmission (locked screen), and for a voice
/// playing while the app is not in front, so it can be cut from there
/// (spec §5). Its buttons, and unlocking the screen for a contact allowed
/// to sound, act on the session as the in-app controls would.
final class VoiceNotices {
  VoiceNotices({
    required this.session,
    required this.foreground,
    required this.contacts,
    required this.settings,
    required this.appVisible,
    required this.l10n,
  }) {
    session.sessionState.addListener(_sync);
    appVisible.addListener(_sync);
    _actions = foreground.voiceActions.listen(_onAction);
    _unlocks = foreground.unlocks.listen((_) => _onUnlock());
    // A notice left behind by a previous process (ADR-0014: no trace).
    unawaited(foreground.clearVoiceNotice());
    _sync();
  }

  final SessionManager session;
  final ForegroundPlatform foreground;
  final ContactsRepository contacts;
  final SettingsRepository settings;

  /// The app's UI is on screen: the in-app controls are enough.
  final ValueListenable<bool> appVisible;
  final AppLocalizations l10n;

  late final StreamSubscription<VoiceActionEvent> _actions;
  late final StreamSubscription<void> _unlocks;

  /// The notice on screen, by session and title (which tells its stage).
  (int, String)? _shown;

  void _sync() {
    final notice = _noticeFor(session.sessionState.value);
    if (notice == null) {
      if (_shown != null) {
        _shown = null;
        unawaited(foreground.clearVoiceNotice());
      }
      return;
    }
    final key = (notice.sessionId, notice.title);
    if (_shown == key) return;
    _shown = key;
    unawaited(foreground.showVoiceNotice(notice));
  }

  VoiceNotice? _noticeFor(SessionState state) => switch (state) {
    SessionAsking(:final contact, :final sessionId) when !appVisible.value =>
      VoiceNotice(
        kind: VoiceNoticeKind.ask,
        sessionId: sessionId,
        title: l10n.incomingRequestTitle(_name(contact)),
        text: l10n.incomingRequestHint,
        publicText: l10n.voiceNoticePublic,
        actions: {
          VoiceAction.listen: l10n.incomingRequestAccept,
          VoiceAction.reject: l10n.incomingRequestReject,
        },
      ),
    SessionReceiving(:final contact, :final sessionId, notifyOnly: true) =>
      VoiceNotice(
        kind: VoiceNoticeKind.live,
        sessionId: sessionId,
        title: l10n.pttReceivingSilent(_name(contact)),
        text: _joinsOnUnlock(contact)
            ? l10n.voiceNoticeLiveHint
            : l10n.voiceNoticeAskHint,
        publicText: l10n.voiceNoticePublic,
        actions: {
          VoiceAction.listen: l10n.incomingRequestAccept,
          VoiceAction.doNotDisturb: l10n.receiveStateDoNotDisturb,
          VoiceAction.block: l10n.contactBlock,
        },
      ),
    SessionReceiving(:final contact, :final sessionId) when !appVisible.value =>
      VoiceNotice(
        kind: VoiceNoticeKind.live,
        sessionId: sessionId,
        title: l10n.pttReceiving(_name(contact)),
        text: l10n.voiceNoticePlayingHint,
        publicText: l10n.voiceNoticePlayingPublic,
        actions: {
          VoiceAction.doNotDisturb: l10n.receiveStateDoNotDisturb,
          VoiceAction.block: l10n.contactBlock,
        },
      ),
    _ => null,
  };

  String _name(Contact contact) =>
      contact.alias.isEmpty ? l10n.contactUnnamed : contact.alias;

  /// Unlocking plays only a contact allowed to sound; one that asks first
  /// still needs Escuchar, as its policy promises.
  bool _joinsOnUnlock(Contact contact) =>
      contacts.find(contact.publicKey)?.policy.liveVoice == LiveVoice.allow;

  void _onAction(VoiceActionEvent event) {
    final state = session.sessionState.value;
    switch ((event.action, state)) {
      case (VoiceAction.listen, SessionAsking(:final sessionId))
          when sessionId == event.sessionId:
        unawaited(session.acceptIncoming(sessionId));
      case (VoiceAction.listen, SessionReceiving(:final sessionId))
          when sessionId == event.sessionId:
        unawaited(session.listenIncoming(sessionId));
      case (VoiceAction.reject, SessionAsking(:final sessionId))
          when sessionId == event.sessionId:
        unawaited(session.rejectIncoming(sessionId));
      case (VoiceAction.doNotDisturb, _):
        // The session cuts the transmission on its own (INV-003).
        unawaited(settings.update(receiveState: ReceiveState.doNotDisturb));
      // Only the contact the notice was about: a stale button must never
      // block whoever is talking now.
      case (
            VoiceAction.block,
            SessionReceiving(:final contact, :final sessionId) ||
                SessionAsking(:final contact, :final sessionId),
          )
          when sessionId == event.sessionId:
        unawaited(contacts.setBlocked(contact.publicKey, true));
      default:
        // A stale button: the transmission it was about already ended.
        break;
    }
  }

  /// ADR-0014: unlocking during a notify-only transmission plays it from
  /// that instant, live, for a contact allowed to sound.
  void _onUnlock() {
    final state = session.sessionState.value;
    if (state is SessionReceiving &&
        state.notifyOnly &&
        _joinsOnUnlock(state.contact)) {
      unawaited(session.listenIncoming(state.sessionId));
    }
  }

  void dispose() {
    session.sessionState.removeListener(_sync);
    appVisible.removeListener(_sync);
    unawaited(_actions.cancel());
    unawaited(_unlocks.cancel());
  }
}
