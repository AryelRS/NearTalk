// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/foundation.dart';

/// The receiver's own availability (spec §4).
enum ReceiveState { offline, available, favoritesOnly, doNotDisturb }

enum LiveVoice { allow, askOrBlock, block }

enum LockedScreenOutput { speaker, notifyOnly, block }

enum BuzzPermission { allow, favoritesOnly, mute, block }

enum OutputRoute { speaker, earpiece, bluetooth, followSystem }

/// Per-contact permissions, local and revocable (spec §5). Defaults are the
/// conservative values a contact gets right after pairing.
@immutable
class ContactPolicy {
  const ContactPolicy({
    this.liveVoice = LiveVoice.askOrBlock,
    this.lockedScreen = LockedScreenOutput.notifyOnly, // ADR-0014
    this.buzz = BuzzPermission.favoritesOnly,
    this.outputRoute = OutputRoute.followSystem,
    this.favorite = false,
    this.blocked = false,
  });

  final LiveVoice liveVoice;
  final LockedScreenOutput lockedScreen;
  final BuzzPermission buzz;
  final OutputRoute outputRoute;
  final bool favorite;
  final bool blocked;

  ContactPolicy copyWith({
    LiveVoice? liveVoice,
    LockedScreenOutput? lockedScreen,
    BuzzPermission? buzz,
    OutputRoute? outputRoute,
    bool? favorite,
    bool? blocked,
  }) => ContactPolicy(
    liveVoice: liveVoice ?? this.liveVoice,
    lockedScreen: lockedScreen ?? this.lockedScreen,
    buzz: buzz ?? this.buzz,
    outputRoute: outputRoute ?? this.outputRoute,
    favorite: favorite ?? this.favorite,
    blocked: blocked ?? this.blocked,
  );
}

/// Device conditions the decision depends on, read from the platform.
@immutable
class DeviceConditions {
  const DeviceConditions({
    this.screenLocked = false,
    this.systemDoNotDisturb = false,
    this.inPhoneCall = false,
    this.canNotifyVoice = true,
  });

  final bool screenLocked;
  final bool systemDoNotDisturb;
  final bool inPhoneCall;
  final bool canNotifyVoice;
}

/// Why a request was refused. Stays on the receiver: the sender only ever
/// learns a generic "unavailable" (OQ-003).
enum RejectReason {
  unknownSender,
  blocked,
  offline,
  doNotDisturb,
  deviceBusy,
  notFavorite,
  notAllowed,
  lockedScreen,
  notificationsUnavailable,
}

sealed class VoiceDecision {
  const VoiceDecision();
}

/// Play the live stream now.
final class AcceptVoice extends VoiceDecision {
  const AcceptVoice();
}

/// Ask the receiver in the app before any audio is played (OQ-001).
final class AskReceiver extends VoiceDecision {
  const AskReceiver();
}

/// Live notification only; audio is discarded unless the user joins (ADR-0014).
final class NotifyOnly extends VoiceDecision {
  const NotifyOnly();
}

final class RejectVoice extends VoiceDecision {
  const RejectVoice(this.reason);
  final RejectReason reason;

  @override
  bool operator ==(Object other) =>
      other is RejectVoice && other.reason == reason;

  @override
  int get hashCode => reason.hashCode;
}

/// Receiver-side decision for an incoming live voice request
/// (architecture.md §10). Pure: the same inputs always give the same answer,
/// and nothing the sender controls can bypass blocking or do-not-disturb.
/// [policy] is null when the sender is not a paired contact.
VoiceDecision decideVoice({
  required ContactPolicy? policy,
  required ReceiveState state,
  required DeviceConditions device,
}) {
  if (policy == null) return const RejectVoice(RejectReason.unknownSender);
  if (policy.blocked) return const RejectVoice(RejectReason.blocked);
  switch (state) {
    case ReceiveState.offline:
      return const RejectVoice(RejectReason.offline);
    case ReceiveState.doNotDisturb:
      return const RejectVoice(RejectReason.doNotDisturb);
    case ReceiveState.favoritesOnly when !policy.favorite:
      return const RejectVoice(RejectReason.notFavorite);
    case ReceiveState.available || ReceiveState.favoritesOnly:
      break;
  }
  // Never more intrusive than the system (OQ-011, spec §6).
  if (device.systemDoNotDisturb || device.inPhoneCall) {
    return const RejectVoice(RejectReason.deviceBusy);
  }
  if (policy.liveVoice == LiveVoice.block) {
    return const RejectVoice(RejectReason.notAllowed);
  }
  if (device.screenLocked) {
    final notificationOnly =
        policy.lockedScreen == LockedScreenOutput.notifyOnly ||
        (policy.lockedScreen == LockedScreenOutput.speaker &&
            policy.liveVoice == LiveVoice.askOrBlock);
    if (notificationOnly && !device.canNotifyVoice) {
      return const RejectVoice(RejectReason.notificationsUnavailable);
    }
    return switch (policy.lockedScreen) {
      LockedScreenOutput.block => const RejectVoice(RejectReason.lockedScreen),
      LockedScreenOutput.notifyOnly => const NotifyOnly(),
      // Nobody can answer an in-app prompt on the lock screen.
      LockedScreenOutput.speaker
          when policy.liveVoice == LiveVoice.askOrBlock =>
        const NotifyOnly(),
      LockedScreenOutput.speaker => const AcceptVoice(),
    };
  }
  return policy.liveVoice == LiveVoice.allow
      ? const AcceptVoice()
      : const AskReceiver();
}

/// The receiver's authorization engine (architecture.md §10).
abstract final class PolicyEngine {
  /// Evaluates an incoming live voice request according to the receiver's
  /// current state, per-contact permissions, and device conditions.
  static VoiceDecision decide({
    required ContactPolicy? policy,
    required ReceiveState state,
    required DeviceConditions device,
  }) => decideVoice(policy: policy, state: state, device: device);
}

/// Returns the effective receive state taking into account whether the device
/// has a local network capable of receiving traffic (spec §4).
/// When there is no local network, the receiver cannot accept incoming sessions
/// and behaves as [ReceiveState.offline].
ReceiveState effectiveReceiveState({
  required ReceiveState intended,
  required bool hasLocalNetwork,
}) {
  if (!hasLocalNetwork) return ReceiveState.offline;
  return intended;
}
