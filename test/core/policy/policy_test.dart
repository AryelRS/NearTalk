// SPDX-License-Identifier: GPL-3.0-or-later
// Exhaustive checks of the receiver policy (NFR-007): every combination of
// receive state, contact policy and device conditions (4 × 3 × 3 × 2⁶ = 2304).

import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/core/policy/policy.dart';

typedef Case = ({
  ContactPolicy policy,
  ReceiveState state,
  DeviceConditions device,
});

Iterable<Case> _baseCases() sync* {
  for (final state in ReceiveState.values) {
    for (final liveVoice in LiveVoice.values) {
      for (final lockedScreen in LockedScreenOutput.values) {
        for (final favorite in [false, true]) {
          for (final blocked in [false, true]) {
            for (final screenLocked in [false, true]) {
              for (final systemDnd in [false, true]) {
                for (final inCall in [false, true]) {
                  yield (
                    policy: ContactPolicy(
                      liveVoice: liveVoice,
                      lockedScreen: lockedScreen,
                      favorite: favorite,
                      blocked: blocked,
                    ),
                    state: state,
                    device: DeviceConditions(
                      screenLocked: screenLocked,
                      systemDoNotDisturb: systemDnd,
                      inPhoneCall: inCall,
                    ),
                  );
                }
              }
            }
          }
        }
      }
    }
  }
}

VoiceDecision decide(Case c) =>
    decideVoice(policy: c.policy, state: c.state, device: c.device);

Iterable<Case> allCases() sync* {
  for (final c in _baseCases()) {
    for (final canNotify in [false, true]) {
      yield (
        policy: c.policy,
        state: c.state,
        device: DeviceConditions(
          screenLocked: c.device.screenLocked,
          systemDoNotDisturb: c.device.systemDoNotDisturb,
          inPhoneCall: c.device.inPhoneCall,
          canNotifyVoice: canNotify,
        ),
      );
    }
  }
}

void main() {
  final cases = allCases().toList();

  test('enumerates every combination', () => expect(cases, hasLength(2304)));

  test('unknown senders are always rejected', () {
    for (final state in ReceiveState.values) {
      expect(
        decideVoice(
          policy: null,
          state: state,
          device: const DeviceConditions(),
        ),
        const RejectVoice(RejectReason.unknownSender),
      );
    }
  });

  test('blocking takes precedence over everything (spec §5)', () {
    for (final c in cases.where((c) => c.policy.blocked)) {
      expect(decide(c), const RejectVoice(RejectReason.blocked));
    }
  });

  test('offline and do-not-disturb have no bypass (spec §4)', () {
    for (final c in cases.where((c) => !c.policy.blocked)) {
      if (c.state == ReceiveState.offline) {
        expect(decide(c), const RejectVoice(RejectReason.offline));
      }
      if (c.state == ReceiveState.doNotDisturb) {
        expect(decide(c), const RejectVoice(RejectReason.doNotDisturb));
      }
    }
  });

  test('never plays audio or notifies unless every precondition holds', () {
    for (final c in cases) {
      final d = decide(c);
      if (d is RejectVoice) continue;
      if (d is NotifyOnly) expect(c.device.canNotifyVoice, isTrue);
      final reason = '$c -> $d';
      expect(c.policy.blocked, isFalse, reason: reason);
      expect(
        c.state == ReceiveState.available ||
            (c.state == ReceiveState.favoritesOnly && c.policy.favorite),
        isTrue,
        reason: reason,
      );
      expect(
        c.device.systemDoNotDisturb || c.device.inPhoneCall,
        isFalse,
        reason: reason,
      );
      expect(c.policy.liveVoice, isNot(LiveVoice.block), reason: reason);
      if (c.device.screenLocked) {
        expect(
          c.policy.lockedScreen,
          isNot(LockedScreenOutput.block),
          reason: reason,
        );
      }
      if (d is AcceptVoice && c.device.screenLocked) {
        expect(
          c.policy.lockedScreen,
          LockedScreenOutput.speaker,
          reason: reason,
        );
        expect(c.policy.liveVoice, LiveVoice.allow, reason: reason);
      }
      if (d is AcceptVoice && !c.device.screenLocked) {
        expect(c.policy.liveVoice, LiveVoice.allow, reason: reason);
      }
    }
  });

  test('outcomes for eligible requests', () {
    for (final c in cases) {
      final eligible =
          !c.policy.blocked &&
          (c.state == ReceiveState.available ||
              (c.state == ReceiveState.favoritesOnly && c.policy.favorite)) &&
          !c.device.systemDoNotDisturb &&
          !c.device.inPhoneCall &&
          c.policy.liveVoice != LiveVoice.block;
      if (!eligible) continue;
      final VoiceDecision expected;
      if (!c.device.screenLocked) {
        expected = c.policy.liveVoice == LiveVoice.allow
            ? const AcceptVoice()
            : const AskReceiver();
      } else if (!c.device.canNotifyVoice &&
          (c.policy.lockedScreen == LockedScreenOutput.notifyOnly ||
              (c.policy.lockedScreen == LockedScreenOutput.speaker &&
                  c.policy.liveVoice == LiveVoice.askOrBlock))) {
        expected = const RejectVoice(RejectReason.notificationsUnavailable);
      } else {
        expected = switch (c.policy.lockedScreen) {
          LockedScreenOutput.block => const RejectVoice(
            RejectReason.lockedScreen,
          ),
          LockedScreenOutput.notifyOnly => const NotifyOnly(),
          LockedScreenOutput.speaker =>
            c.policy.liveVoice == LiveVoice.allow
                ? const AcceptVoice()
                : const NotifyOnly(),
        };
      }
      final d = decide(c);
      expect(d.runtimeType, expected.runtimeType, reason: '$c');
      if (expected is RejectVoice) expect(d, expected);
    }
  });

  test('favorites-only rejects non-favorites', () {
    for (final c in cases.where(
      (c) =>
          !c.policy.blocked &&
          c.state == ReceiveState.favoritesOnly &&
          !c.policy.favorite,
    )) {
      expect(decide(c), const RejectVoice(RejectReason.notFavorite));
    }
  });

  test('a freshly paired contact gets the conservative spec defaults', () {
    const policy = ContactPolicy();
    expect(policy.liveVoice, LiveVoice.askOrBlock);
    expect(policy.lockedScreen, LockedScreenOutput.notifyOnly);
    expect(policy.buzz, BuzzPermission.favoritesOnly);
    expect(policy.outputRoute, OutputRoute.followSystem);
    expect(policy.favorite, isFalse);
    expect(policy.blocked, isFalse);

    expect(
      decideVoice(
        policy: policy,
        state: ReceiveState.available,
        device: const DeviceConditions(),
      ),
      isA<AskReceiver>(),
    );
    expect(
      decideVoice(
        policy: policy,
        state: ReceiveState.available,
        device: const DeviceConditions(screenLocked: true),
      ),
      isA<NotifyOnly>(),
      reason: 'ADR-0014: notify, never play, on the lock screen by default',
    );
  });
}
