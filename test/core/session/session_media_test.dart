// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/core/policy/policy.dart';
import 'package:neartalk/core/result.dart';
import 'package:neartalk/core/session/session.dart';

import 'session_harness.dart';

void main() {
  group('LanSessionManager media over encrypted UDP', () {
    late Peer alice;
    late Peer bob;

    setUp(() async {
      alice = await Peer.create(syntheticCapture: true);
      bob = await Peer.create();
      await alice.pair(bob);
      await bob.pair(alice);
    });

    tearDown(() async {
      await alice.dispose();
      await bob.dispose();
    });

    test('Opus frames reach the receiver\'s player intact', () async {
      await bob.contacts.updatePolicy(
        alice.identity.publicKey,
        const ContactPolicy(liveVoice: LiveVoice.allow),
      );

      expect(
        await alice.manager.startTransmission(alice.contactOf(bob)),
        isA<Ok<void>>(),
      );
      expect(alice.audio.isCapturing, isTrue);
      await eventually(() => bob.audio.playedFrames.length >= 3);

      final played = bob.audio.playedFrames;
      expect(played.first.frame, hasLength(60), reason: 'constant S (DP-016)');
      expect(played.first.frame[0], 0x48, reason: 'TOC survived the AEAD');
      final seqs = [for (final f in played) f.frameSeq];
      expect(seqs, orderedEquals([...seqs]..sort()), reason: 'in order');

      await alice.manager.stopTransmission();
      expect(alice.audio.isCapturing, isFalse);
      await eventually(() => bob.state is SessionIdle);
      expect(bob.audio.isPlaying, isFalse);
      expect(bob.audio.playedFrames, isEmpty, reason: 'nothing kept');
    });

    test(
      'notify-only receives the stream but plays nothing (ADR-0014)',
      () async {
        bob.device = const DeviceConditions(screenLocked: true);

        expect(
          await alice.manager.startTransmission(alice.contactOf(bob)),
          isA<Ok<void>>(),
        );
        await eventually(() => bob.state is SessionReceiving);
        expect((bob.state as SessionReceiving).notifyOnly, isTrue);

        // Frames arrive for a while: the media-silence rule keeps quiet,
        // and the player stays closed.
        await Future<void>.delayed(const Duration(milliseconds: 300));
        expect(bob.state, isA<SessionReceiving>());
        expect(bob.audio.isPlaying, isFalse);
        expect(bob.audio.playedFrames, isEmpty);

        await alice.manager.stopTransmission();
        await eventually(() => bob.state is SessionIdle);
      },
    );

    test('Escuchar or unlocking plays notify-only from then on', () async {
      bob.device = const DeviceConditions(screenLocked: true);
      await alice.manager.startTransmission(alice.contactOf(bob));
      await eventually(() => bob.state is SessionReceiving);
      final sessionId = (bob.state as SessionReceiving).sessionId;

      await bob.manager.listenIncoming(sessionId + 1);
      expect((bob.state as SessionReceiving).notifyOnly, isTrue);
      expect(bob.audio.isPlaying, isFalse, reason: 'a stale button');

      await bob.manager.listenIncoming(sessionId);
      expect((bob.state as SessionReceiving).notifyOnly, isFalse);
      expect(bob.audio.isPlaying, isTrue);
      await eventually(() => bob.audio.playedFrames.isNotEmpty);

      await alice.manager.stopTransmission();
      await eventually(() => bob.state is SessionIdle);
      expect(bob.audio.isPlaying, isFalse);
    });
  });
}
