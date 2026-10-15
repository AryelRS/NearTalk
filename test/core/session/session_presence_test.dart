// SPDX-License-Identifier: GPL-3.0-or-later
// Presence over session channels (protocol v1 §7.3, §7.4, §10; TD-015).

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/core/policy/policy.dart';
import 'package:neartalk/core/protocol/control.dart';
import 'package:neartalk/core/result.dart';
import 'package:neartalk/core/session/session.dart';
import 'package:neartalk/core/transport/discovery.dart';

import 'session_harness.dart';

const _allow = ContactPolicy(liveVoice: LiveVoice.allow);

/// No jitter: a presence round probes at once.
final class _ZeroRandom implements Random {
  @override
  int nextInt(int max) => 0;

  @override
  double nextDouble() => 0;

  @override
  bool nextBool() => false;
}

void main() {
  late Peer alice;
  late Peer bob;
  var clock = DateTime(2026);

  StatusState? presenceOfBob() =>
      alice.manager.presence.value[base64.encode(bob.identity.publicKey)];

  Future<void> start({
    Duration channelIdle = const Duration(seconds: 30),
    Duration bobIdle = const Duration(seconds: 40),
  }) async {
    alice = await Peer.create(
      channelIdle: channelIdle,
      now: () => clock,
      random: _ZeroRandom(),
    );
    bob = await Peer.create(responderIdle: bobIdle);
    await alice.pair(bob);
    await bob.pair(alice, policy: _allow);
  }

  setUp(() => clock = DateTime(2026));

  tearDown(() async {
    await alice.dispose();
    await bob.dispose();
  });

  test('a probe reports STATUS and its channel carries the next PTT', () async {
    await start();

    expect(
      await alice.manager.probe(alice.contactOf(bob)),
      StatusState.available,
    );
    expect(presenceOfBob(), StatusState.available);

    expect(
      await alice.manager.startTransmission(alice.contactOf(bob)),
      isA<Ok<void>>(),
    );
    await alice.manager.stopTransmission();
    expect(alice.connections, 1, reason: 'the probe channel is reused (§10)');
  });

  test('concurrent probes of one contact share one connection', () async {
    await start();

    final results = await Future.wait([
      alice.manager.probe(alice.contactOf(bob)),
      alice.manager.probe(alice.contactOf(bob)),
    ]);
    expect(results, [StatusState.available, StatusState.available]);
    expect(alice.connections, 1);
  });

  test('an open channel carries every STATUS change (§7.3)', () async {
    await start();
    await alice.manager.probe(alice.contactOf(bob));

    bob.receiveState.value = ReceiveState.doNotDisturb;
    await eventually(() => presenceOfBob() == StatusState.doNotDisturb);

    bob.receiveState.value = ReceiveState.available;
    await eventually(() => presenceOfBob() == StatusState.available);

    await bob.contacts.setBlocked(alice.identity.publicKey, true);
    await eventually(
      () => presenceOfBob() == StatusState.unavailable,
      reason: 'a block looks like any other «No disponible» (DP-015)',
    );
    expect(alice.connections, 1);
  });

  test('a contact going OFFLINE is «No disponible» at once', () async {
    await start();
    await alice.manager.probe(alice.contactOf(bob));

    bob.receiveState.value = ReceiveState.offline;
    await eventually(() => presenceOfBob() == null);
  });

  test('a contact nobody answers for is «No disponible»', () async {
    await start();
    bob.receiveState.value = ReceiveState.offline;
    await eventually(() => bob.manager.listeningPort == null);

    expect(await alice.manager.probe(alice.contactOf(bob)), isNull);
    expect(presenceOfBob(), isNull);
  });

  test('one probe per contact every 30 s (§10)', () async {
    await start(channelIdle: const Duration(milliseconds: 100));
    await alice.manager.probe(alice.contactOf(bob));
    expect(alice.connections, 1);

    // Closed as idle (§7.4): the last STATUS holds until the next probe.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(presenceOfBob(), StatusState.available);

    clock = clock.add(const Duration(seconds: 29));
    expect(
      await alice.manager.probe(alice.contactOf(bob)),
      StatusState.available,
    );
    expect(alice.connections, 1, reason: 'too soon for another probe');

    clock = clock.add(const Duration(seconds: 2));
    await alice.manager.probe(alice.contactOf(bob));
    expect(alice.connections, 2);
  });

  test('without an endpoint there is no probe to count', () async {
    await start();
    await alice.contacts.update(
      bob.identity.publicKey,
      (c) => c.copyWith(clearEndpoint: true),
    );
    expect(await alice.manager.probe(alice.contactOf(bob)), isNull);
    expect(alice.connections, 0);

    // Announced a moment later: probed at once, not 30 s later.
    await alice.contacts.updateEndpoint(
      bob.identity.publicKey,
      address: InternetAddress.loopbackIPv4.address,
      port: bob.manager.listeningPort!,
    );
    expect(
      await alice.manager.probe(alice.contactOf(bob)),
      StatusState.available,
    );
  });

  test('the initiator keeps a channel open while it transmits', () async {
    await start(channelIdle: const Duration(milliseconds: 100));

    await alice.manager.startTransmission(alice.contactOf(bob));
    await eventually(() => bob.state is SessionReceiving);
    await Future<void>.delayed(const Duration(milliseconds: 400));
    expect(alice.state, isA<SessionTalking>());
    expect(bob.state, isA<SessionReceiving>());

    await alice.manager.stopTransmission();
    await eventually(() => bob.state is SessionIdle);
    expect(alice.connections, 1);
  });

  group('watchPresence', () {
    test('probes paired contacts only while the list is visible', () async {
      await start();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(alice.connections, 0, reason: 'never in the background (§10)');

      alice.manager.watchPresence(true);
      await eventually(() => presenceOfBob() == StatusState.available);
      expect(alice.connections, 1);
      alice.manager.watchPresence(false);
    });

    test('skips blocked contacts', () async {
      await start();
      await alice.contacts.setBlocked(bob.identity.publicKey, true);

      alice.manager.watchPresence(true);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(alice.connections, 0);
      alice.manager.watchPresence(false);
    });

    test('probes a newly announced peer without waiting', () async {
      await start();
      await alice.contacts.update(
        bob.identity.publicKey,
        (c) => c.copyWith(clearEndpoint: true),
      );
      alice.manager.watchPresence(true);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(presenceOfBob(), isNull);

      alice.discovery.addPeer(
        DiscoveredPeer(
          instanceName: 'nt-bob',
          address: InternetAddress.loopbackIPv4,
          port: bob.manager.listeningPort!,
          discoveredAt: DateTime.now(),
        ),
      );
      await eventually(() => presenceOfBob() == StatusState.available);
      alice.manager.watchPresence(false);
    });

    test('stops when hidden', () async {
      await start();
      await alice.contacts.update(
        bob.identity.publicKey,
        (c) => c.copyWith(clearEndpoint: true),
      );
      alice.manager.watchPresence(true);
      alice.manager.watchPresence(false);

      alice.discovery.addPeer(
        DiscoveredPeer(
          instanceName: 'nt-bob',
          address: InternetAddress.loopbackIPv4,
          port: bob.manager.listeningPort!,
          discoveredAt: DateTime.now(),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(alice.connections, 0);
    });
  });

  group('OFFLINE neither answers nor calls (spec §4)', () {
    test('our channels close and presence is forgotten', () async {
      await start();
      await alice.manager.probe(alice.contactOf(bob));

      alice.receiveState.value = ReceiveState.offline;
      await eventually(() => presenceOfBob() == null);
      expect(await alice.manager.probe(alice.contactOf(bob)), isNull);
      expect(alice.connections, 1);
    });

    test('presence rounds stop, and come back with the state', () async {
      await start();
      alice.receiveState.value = ReceiveState.offline;
      alice.manager.watchPresence(true);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(alice.connections, 0);

      alice.receiveState.value = ReceiveState.available;
      await eventually(() => presenceOfBob() == StatusState.available);
      alice.manager.watchPresence(false);
    });
  });

  test('an address from another network is never called (T-29)', () async {
    await start();
    alice.discovery.localAddresses = (_) => false;

    expect(await alice.manager.probe(alice.contactOf(bob)), isNull);
    expect(alice.connections, 0);
  });

  test('blocking a contact closes our channel to it', () async {
    await start();
    await alice.manager.probe(alice.contactOf(bob));

    await alice.contacts.setBlocked(bob.identity.publicKey, true);
    await eventually(() => presenceOfBob() == null);
  });

  test('a contact that deletes us closes its side', () async {
    await start();
    await alice.manager.probe(alice.contactOf(bob));

    await bob.contacts.remove(alice.identity.publicKey);
    await eventually(() => presenceOfBob() == null);
  });

  group('the responder (§7.4)', () {
    test('closes a silent channel with CLOSE(idle)', () async {
      await start(bobIdle: const Duration(milliseconds: 100));
      final raw = await alice.rawChannelTo(bob);
      addTearDown(raw.close);

      expect(await raw.receive(), isA<Status>());
      expect(
        await raw.receive(),
        isA<Close>().having((c) => c.reason, 'reason', CloseReason.idle),
      );
    });

    test(
      'a routine close keeps the last STATUS until the next probe',
      () async {
        await start(bobIdle: const Duration(milliseconds: 100));
        await alice.manager.probe(alice.contactOf(bob));

        await Future<void>.delayed(const Duration(milliseconds: 300));
        expect(presenceOfBob(), StatusState.available);
      },
    );

    test('never closes under the transmission it carries', () async {
      await start(bobIdle: const Duration(milliseconds: 100));

      await alice.manager.startTransmission(alice.contactOf(bob));
      await eventually(() => bob.state is SessionReceiving);
      await Future<void>.delayed(const Duration(milliseconds: 400));
      expect(bob.state, isA<SessionReceiving>());

      await alice.manager.stopTransmission();
      await eventually(() => bob.state is SessionIdle);
    });
  });
}
