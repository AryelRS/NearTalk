// SPDX-License-Identifier: GPL-3.0-or-later
// INV-001 / ADR-0005: voice never reaches the file system. Complements the
// grep guardrail in tool/check.sh and the device inspection (docs/testing.md).

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/core/policy/policy.dart';
import 'package:neartalk/core/result.dart';
import 'package:neartalk/core/session/session.dart';

import '../session/session_harness.dart';

/// Records every [File] the code under test creates, in this zone and in
/// every callback it schedules (timers, sockets).
final class _FileRecorder extends IOOverrides {
  final paths = <String>[];

  @override
  File createFile(String path) {
    paths.add(path);
    return super.createFile(path);
  }
}

/// The encrypted documents of SecureStore, written atomically through a
/// temporary file (ADR-0016).
final _storeDocument = RegExp(
  r'[\\/](identity|settings|contacts)\.bin(\.tmp)?$',
);

void main() {
  test('a whole transmission creates no file but store documents', () async {
    final recorder = _FileRecorder();
    var framesPlayed = 0;

    await IOOverrides.runWithIOOverrides(() async {
      final alice = await Peer.create(syntheticCapture: true);
      final bob = await Peer.create();
      try {
        await alice.pair(bob);
        await bob.pair(
          alice,
          policy: const ContactPolicy(liveVoice: LiveVoice.allow),
        );

        expect(
          await alice.manager.startTransmission(alice.contactOf(bob)),
          isA<Ok<void>>(),
        );
        await eventually(() => bob.audio.playedFrames.length >= 5);
        framesPlayed = bob.audio.playedFrames.length;
        await alice.manager.stopTransmission();
        await eventually(() => bob.state is SessionIdle);
      } finally {
        await alice.dispose();
        await bob.dispose();
      }
    }, recorder);

    expect(framesPlayed, greaterThanOrEqualTo(5), reason: 'audio did flow');
    expect(recorder.paths, isNotEmpty, reason: 'the recorder sees the store');
    for (final path in recorder.paths) {
      expect(
        _storeDocument.hasMatch(path),
        isTrue,
        reason: 'unexpected file during a transmission: $path',
      );
    }
  });
}
