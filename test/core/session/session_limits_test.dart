// SPDX-License-Identifier: GPL-3.0-or-later
// Limits of the responder before and after the handshake, and the initiator's
// sweep (protocol v1 §7.1–§7.3, §11; TD-023).

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/core/contacts/contacts.dart';
import 'package:neartalk/core/policy/policy.dart';
import 'package:neartalk/core/protocol/control.dart';
import 'package:neartalk/core/session/session.dart';
import 'package:neartalk/core/transport/discovery.dart';
import 'package:neartalk/core/transport/frame_connection.dart';

import 'session_harness.dart';

void main() {
  late Peer alice;
  late Peer bob;
  var clock = DateTime.utc(2026, 10, 19);

  Future<void> start({
    bool bobClock = false,
    Random? aliceRandom,
    bool aliceSpeaks = false,
  }) async {
    clock = DateTime.utc(2026, 10, 19);
    alice = await Peer.create(
      random: aliceRandom,
      syntheticCapture: aliceSpeaks,
    );
    bob = await Peer.create(
      now: bobClock ? () => clock : null,
      deviceRecheck: const Duration(milliseconds: 200),
    );
    await alice.pair(bob);
    await bob.pair(alice);
  }

  tearDown(() async {
    await alice.dispose();
    await bob.dispose();
  });

  /// A channel from Alice to Bob that has read its first STATUS.
  Future<(SecureChannel, StatusState)> open() async {
    final channel = await alice.rawChannelTo(bob);
    addTearDown(channel.close);
    return (channel, (await channel.receive() as Status).state);
  }

  test('only a confirmed channel hears STATUS change (T-41)', () async {
    await start();
    final (unconfirmed, _) = await open();
    final (confirmed, _) = await open();
    confirmed.send(const StatusAck());
    // The first CONTROL takes effect before the change below.
    await eventually(() => bob.contactOf(alice).lastAddress != null);

    final next = unconfirmed.receive();
    var arrived = false;
    unawaited(next.then((_) => arrived = true));
    bob.receiveState.value = ReceiveState.doNotDisturb;
    expect(
      (await confirmed.receive() as Status).state,
      StatusState.doNotDisturb,
    );
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(arrived, isFalse, reason: 'a replayed message 1 learns nothing');

    // Confirming late brings the current STATUS first (§7.3).
    unconfirmed.send(const StatusAck());
    expect((await next as Status).state, StatusState.doNotDisturb);
  });

  for (final cause in ['call', 'system DND']) {
    test('a $cause that starts mid-transmission stops it (TD-025)', () async {
      await start(aliceSpeaks: true);
      await bob.contacts.updatePolicy(
        alice.identity.publicKey,
        const ContactPolicy(liveVoice: LiveVoice.allow),
      );
      await alice.manager.startTransmission(alice.contactOf(bob));
      await eventually(() => bob.audio.isPlaying);
      bob.device = cause == 'call'
          ? const DeviceConditions(inPhoneCall: true)
          : const DeviceConditions(systemDoNotDisturb: true);
      // Within the next RX_REPORT (1 s), well before the 2 s media silence.
      await eventually(
        () => bob.state is! SessionReceiving && !bob.audio.isPlaying,
        timeout: const Duration(milliseconds: 1500),
      );
      await eventually(() => alice.state is! SessionTalking);
    });
  }

  test('the end of a call reaches an open probe channel (TD-025)', () async {
    await start();
    bob.device = const DeviceConditions(inPhoneCall: true);
    expect(
      await alice.manager.probe(alice.contactOf(bob)),
      StatusState.unavailable,
    );
    // Hanging up raises no event: Bob reads his device again by himself.
    bob.device = const DeviceConditions();
    final key = base64.encode(bob.identity.publicKey);
    await eventually(
      () => alice.manager.presence.value[key] == StatusState.available,
      reason: 'without a new probe',
    );
  });

  test('STATUS follows rule 4: system DND and calls (§9.1)', () async {
    await start();
    bob.device = const DeviceConditions(inPhoneCall: true);
    final (channel, status) = await open();
    expect(status, StatusState.unavailable);
    channel.send(const StatusAck());
    bob.device = const DeviceConditions();
    // The device is read again with the next request.
    channel.send(
      const TxRequest(sessionId: 7, frameMs: 20, bitrateKbps: 24, fec: true),
    );
    expect((await channel.receive() as Status).state, StatusState.available);
  });

  test('their probe of us never overrides their STATUS to us (§10)', () async {
    await start();
    await bob.contacts.updatePolicy(
      alice.identity.publicKey,
      const ContactPolicy(liveVoice: LiveVoice.block),
    );
    expect(
      await alice.manager.probe(alice.contactOf(bob)),
      StatusState.unavailable,
    );
    // Bob probes Alice: his confirmed channel reaches her listener.
    expect(
      await bob.manager.probe(bob.contactOf(alice)),
      StatusState.available,
    );
    await eventually(() => bob.contactOf(alice).lastAddress != null);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    final key = base64.encode(bob.identity.publicKey);
    expect(alice.manager.presence.value[key], StatusState.unavailable);
  });

  test('STATUS_ACK from a pending contact is allowed (§4.5)', () async {
    await start();
    await bob.contacts.update(
      alice.identity.publicKey,
      (c) => c.copyWith(status: PairingStatus.pending),
    );
    final (channel, status) = await open();
    expect(status, StatusState.unavailable);
    channel.send(const StatusAck());
    channel.send(const Close(CloseReason.idle));
    expect(await channel.receive(), isNull, reason: 'no ERROR on the way');
    expect(bob.contactOf(alice).status, PairingStatus.pending);
  });

  test('a peer outside our networks gets no answer (§7.1)', () async {
    await start();
    bob.discovery.localAddresses = (_) => false;
    await expectLater(alice.rawChannelTo(bob), throwsA(anything));
  });

  test('3 confirmed channels of a contact every 10 s (§7.2)', () async {
    await start(bobClock: true);
    final channels = <SecureChannel>[];
    for (var i = 0; i < 3; i++) {
      final (channel, _) = await open();
      channel.send(const StatusAck());
      channels.add(channel);
    }
    // Each confirmed channel replaces the previous one: all 3 confirmed.
    expect(await channels[0].receive(), isNull);
    expect(await channels[1].receive(), isNull);
    await expectLater(alice.rawChannelTo(bob), throwsA(anything));
    clock = clock.add(const Duration(seconds: 10));
    await open();
  });

  test(
    'at 32 channels, a new one replaces the oldest unconfirmed (§11)',
    () async {
      await start(bobClock: true);
      final channels = <SecureChannel>[];
      for (var i = 0; i < 32; i++) {
        // Spread over windows: 30 message 1 per 10 s from a known address.
        if (i == 30) clock = clock.add(const Duration(seconds: 10));
        channels.add((await open()).$1);
      }
      await open();
      expect(await channels.first.receive(), isNull, reason: 'evicted');
    },
  );

  test('stalling announced instances do not hide the contact (§7.1)', () async {
    // Announced instances in their own order: the contact comes last.
    await start(aliceRandom: _NoShuffle());
    await alice.contacts.update(
      bob.identity.publicKey,
      (c) => c.copyWith(clearEndpoint: true),
    );
    // Instances that accept and never answer the handshake.
    final stalls = <ServerSocket>[];
    final held = <Socket>[];
    for (var i = 0; i < 7; i++) {
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      server.listen(held.add);
      stalls.add(server);
      alice.discovery.addPeer(
        DiscoveredPeer(
          instanceName: 'nt-stall$i',
          address: InternetAddress.loopbackIPv4,
          port: server.port,
          discoveredAt: DateTime.now(),
        ),
      );
    }
    addTearDown(() async {
      for (final s in held) {
        s.destroy();
      }
      for (final s in stalls) {
        await s.close();
      }
    });
    alice.discovery.addPeer(
      DiscoveredPeer(
        instanceName: 'nt-bob',
        address: InternetAddress.loopbackIPv4,
        port: bob.manager.listeningPort!,
        discoveredAt: DateTime.now(),
      ),
    );
    // One at a time, each stall costs 2 s and the 3 s budget runs out.
    expect(
      await alice.manager.probe(alice.contactOf(bob)),
      StatusState.available,
    );
  });

  test('a stalling old address does not delay the announced instances '
      '(§7.1)', () async {
    await start();
    final stall = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final held = <Socket>[];
    stall.listen(held.add);
    addTearDown(() async {
      for (final s in held) {
        s.destroy();
      }
      await stall.close();
    });
    await alice.contacts.update(
      bob.identity.publicKey,
      (c) => c.copyWith(lastPort: stall.port),
    );
    alice.discovery.addPeer(
      DiscoveredPeer(
        instanceName: 'nt-bob',
        address: InternetAddress.loopbackIPv4,
        port: bob.manager.listeningPort!,
        discoveredAt: DateTime.now(),
      ),
    );
    final watch = Stopwatch()..start();
    expect(
      await alice.manager.probe(alice.contactOf(bob)),
      StatusState.available,
    );
    // From 700 ms, not after the old address gives up (2 s).
    expect(watch.elapsedMilliseconds, lessThan(1500));
  });
}

/// `shuffle` with it keeps the order.
final class _NoShuffle implements Random {
  @override
  int nextInt(int max) => max - 1;
  @override
  double nextDouble() => 0;
  @override
  bool nextBool() => false;
}
