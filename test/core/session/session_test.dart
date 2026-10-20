// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/core/contacts/contacts.dart';
import 'package:neartalk/core/crypto/channel.dart';
import 'package:neartalk/core/crypto/noise.dart';
import 'package:neartalk/core/crypto/sodium.dart';
import 'package:neartalk/core/policy/policy.dart';
import 'package:neartalk/core/protocol/control.dart';
import 'package:neartalk/core/protocol/wire.dart';
import 'package:neartalk/core/result.dart';
import 'package:neartalk/core/session/session.dart';
import 'package:neartalk/core/transport/discovery.dart';
import 'package:neartalk/core/transport/frame_connection.dart';

import 'session_harness.dart';

const _allow = ContactPolicy(liveVoice: LiveVoice.allow);

void main() {
  group('EphemeralMemory', () {
    test('a remembered e is seen within 10 min, not after', () {
      var now = DateTime(2026, 10, 12, 12, 0);
      final memory = EphemeralMemory(capacity: 4, now: () => now);
      final e1 = Uint8List.fromList(List.generate(32, (i) => i));
      final e2 = Uint8List.fromList(List.generate(32, (i) => i + 10));

      expect(memory.seen(e1), isFalse);
      memory.remember(e1);
      expect(memory.seen(e1), isTrue, reason: 'replay within 10 min');
      expect(memory.seen(e2), isFalse);

      now = now.add(const Duration(minutes: 11));
      expect(memory.seen(e1), isFalse, reason: 'TTL expired');
    });

    test('seeing alone never remembers (protocol v1 §7.2)', () {
      final memory = EphemeralMemory();
      final e = Uint8List.fromList(List.filled(32, 7));
      expect(memory.seen(e), isFalse);
      expect(memory.seen(e), isFalse);
    });

    test('evicts the oldest when full', () {
      final memory = EphemeralMemory(capacity: 2);
      final e1 = Uint8List.fromList(List.filled(32, 1));
      final e2 = Uint8List.fromList(List.filled(32, 2));
      final e3 = Uint8List.fromList(List.filled(32, 3));
      memory
        ..remember(e1)
        ..remember(e2)
        ..remember(e3);
      expect(memory.seen(e1), isFalse, reason: 'evicted');
      expect(memory.seen(e2), isTrue);
      expect(memory.seen(e3), isTrue);
    });
  });

  group('IdentityQuotas (AS-020)', () {
    test('allows 10 per minute', () {
      var now = DateTime(2026, 10, 12, 12, 0);
      final quotas = IdentityQuotas(now: () => now);
      final pubKey = Uint8List(32);

      for (var i = 0; i < 10; i++) {
        expect(quotas.allow(pubKey), isTrue);
      }
      expect(quotas.allow(pubKey), isFalse, reason: '11th in the minute');

      now = now.add(const Duration(seconds: 61));
      expect(quotas.allow(pubKey), isTrue);
    });

    test('allows 60 per 10 minutes even when spread out', () {
      var now = DateTime(2026, 10, 12, 12, 0);
      final quotas = IdentityQuotas(now: () => now);
      final pubKey = Uint8List(32);

      // Bursts of 6, 61 s apart, never hit the per-minute limit; the 10th
      // burst ends 549 s after the first, inside the 10-minute window.
      for (var burst = 0; burst < 10; burst++) {
        if (burst > 0) now = now.add(const Duration(seconds: 61));
        for (var i = 0; i < 6; i++) {
          expect(quotas.allow(pubKey), isTrue, reason: 'burst $burst #$i');
        }
      }
      expect(quotas.allow(pubKey), isFalse, reason: '61st in 10 minutes');
    });

    test('counts each identity separately', () {
      final quotas = IdentityQuotas();
      final a = Uint8List(32);
      final b = Uint8List(32)..[0] = 1;
      for (var i = 0; i < 10; i++) {
        quotas.allow(a);
      }
      expect(quotas.allow(a), isFalse);
      expect(quotas.allow(b), isTrue);
    });
  });

  group('LanSessionManager', () {
    late Peer alice;
    late Peer bob;

    setUp(() async {
      alice = await Peer.create();
      bob = await Peer.create();
      await alice.pair(bob);
      await bob.pair(alice);
    });

    tearDown(() async {
      await alice.dispose();
      await bob.dispose();
    });

    test(
      'a transmission goes request -> talking -> released -> idle',
      () async {
        await bob.contacts.updatePolicy(alice.identity.publicKey, _allow);

        final result = alice.manager.startTransmission(alice.contactOf(bob));
        // Feedback before any network round trip (spec §6).
        expect(alice.state, isA<SessionConnecting>());

        expect(await result, isA<Ok<void>>());
        expect(alice.state, isA<SessionTalking>());
        await eventually(() => bob.state is SessionReceiving);
        expect((bob.state as SessionReceiving).notifyOnly, isFalse);
        expect(bob.audio.isPlaying, isTrue);

        await alice.manager.stopTransmission();
        expect(alice.state, isA<SessionIdle>());
        expect(alice.audio.isCapturing, isFalse);
        await eventually(() => bob.state is SessionIdle);
        expect(bob.audio.isPlaying, isFalse);
      },
    );

    test('a rejected sender shows «No disponible» and can try again', () async {
      await bob.contacts.setBlocked(alice.identity.publicKey, true);

      final first = await alice.manager.startTransmission(alice.contactOf(bob));
      expect(first, isA<Err<void>>());
      expect(alice.state, isA<SessionUnavailable>());
      expect(bob.state, isA<SessionIdle>(), reason: 'nothing on the receiver');

      // The feedback is transient: back to idle without any input.
      await eventually(() => alice.state is SessionIdle);

      await bob.contacts.setBlocked(alice.identity.publicKey, false);
      await bob.contacts.updatePolicy(alice.identity.publicKey, _allow);
      final second = await alice.manager.startTransmission(
        alice.contactOf(bob),
      );
      expect(second, isA<Ok<void>>());
      await alice.manager.stopTransmission();
    });

    test('a sender showing «No disponible» can still receive', () async {
      await bob.contacts.setBlocked(alice.identity.publicKey, true);
      await alice.contacts.updatePolicy(bob.identity.publicKey, _allow);
      await alice.manager.startTransmission(alice.contactOf(bob));
      expect(alice.state, isA<SessionUnavailable>());

      final result = await bob.manager.startTransmission(bob.contactOf(alice));
      expect(result, isA<Ok<void>>());
      await eventually(() => alice.state is SessionReceiving);
      await bob.manager.stopTransmission();
    });

    test('do-not-disturb rejects with the same answer as a block', () async {
      bob.receiveState.value = ReceiveState.doNotDisturb;
      await bob.contacts.updatePolicy(alice.identity.publicKey, _allow);

      final result = await alice.manager.startTransmission(
        alice.contactOf(bob),
      );
      expect(result, isA<Err<void>>());
      expect(
        alice.state,
        isA<SessionUnavailable>(),
        reason: 'the sender never learns why (OQ-003)',
      );
      expect(bob.state, isA<SessionIdle>());
      expect(bob.audio.isPlaying, isFalse);
    });

    test('an unreachable contact shows «No disponible», then idle', () async {
      final closed = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final port = closed.port;
      await closed.close();
      final contact = alice
          .contactOf(bob)
          .copyWith(lastAddress: InternetAddress.loopbackIPv4.address);
      final unreachable = contact.copyWith(lastPort: port);

      final result = await alice.manager.startTransmission(unreachable);
      expect(result, isA<Err<void>>());
      expect(
        alice.state,
        isA<SessionUnavailable>().having(
          (s) => s.reason,
          'reason',
          'unreachable',
        ),
      );
      await eventually(() => alice.state is SessionIdle);
    });

    test(
      'releasing while connecting cancels without «No disponible»',
      () async {
        // Accepts TCP but never answers the handshake.
        final silent = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
        final held = <Socket>[];
        silent.listen(held.add);
        addTearDown(() async {
          for (final s in held) {
            s.destroy();
          }
          await silent.close();
        });
        final contact = alice.contactOf(bob).copyWith(lastPort: silent.port);

        final result = alice.manager.startTransmission(contact);
        expect(alice.state, isA<SessionConnecting>());
        await eventually(() => held.isNotEmpty);
        await alice.manager.stopTransmission();
        expect(alice.state, isA<SessionIdle>());

        expect(await result, isA<Err<void>>());
        expect(alice.state, isA<SessionIdle>(), reason: 'no stale feedback');
        expect(alice.audio.isCapturing, isFalse);
      },
    );

    test('ask: the receiver accepts the prompt and audio flows', () async {
      // Default policy for a new contact asks first (OQ-001, INV-006).
      final result = alice.manager.startTransmission(alice.contactOf(bob));
      await eventually(() => bob.state is SessionAsking);
      expect(alice.state, isA<SessionConnecting>());
      expect(bob.audio.isPlaying, isFalse, reason: 'nothing before yes');

      await bob.manager.acceptIncoming((bob.state as SessionAsking).sessionId);
      expect(await result, isA<Ok<void>>());
      expect(alice.state, isA<SessionTalking>());
      expect(bob.state, isA<SessionReceiving>());
      expect(bob.audio.isPlaying, isTrue);
      await alice.manager.stopTransmission();
    });

    test('ask: the receiver rejects the prompt', () async {
      final result = alice.manager.startTransmission(alice.contactOf(bob));
      await eventually(() => bob.state is SessionAsking);

      await bob.manager.rejectIncoming((bob.state as SessionAsking).sessionId);
      expect(await result, isA<Err<void>>());
      expect(alice.state, isA<SessionUnavailable>());
      expect(bob.state, isA<SessionIdle>());
    });

    test('ask: an unanswered prompt is rejected after its timeout', () async {
      final quickBob = await Peer.create(
        askTimeout: const Duration(milliseconds: 200),
      );
      addTearDown(quickBob.dispose);
      await alice.pair(quickBob);
      await quickBob.pair(alice);

      final result = alice.manager.startTransmission(alice.contactOf(quickBob));
      await eventually(() => quickBob.state is SessionAsking);
      expect(await result, isA<Err<void>>());
      expect(alice.state, isA<SessionUnavailable>());
      expect(quickBob.state, isA<SessionIdle>());
    });

    test('ask: accepting a stale session id does nothing', () async {
      final result = alice.manager.startTransmission(alice.contactOf(bob));
      await eventually(() => bob.state is SessionAsking);
      final asking = bob.state as SessionAsking;

      await bob.manager.acceptIncoming(asking.sessionId + 1);
      expect(bob.state, isA<SessionAsking>());

      await bob.manager.rejectIncoming(asking.sessionId);
      await result;
    });

    test(
      'the screen-locked default notifies without playing (ADR-0014)',
      () async {
        bob.device = const DeviceConditions(screenLocked: true);

        expect(
          await alice.manager.startTransmission(alice.contactOf(bob)),
          isA<Ok<void>>(),
          reason: 'the sender cannot tell notify-only apart',
        );
        await eventually(() => bob.state is SessionReceiving);
        expect((bob.state as SessionReceiving).notifyOnly, isTrue);
        expect(bob.audio.isPlaying, isFalse);
        await alice.manager.stopTransmission();
        await eventually(() => bob.state is SessionIdle);
      },
    );

    test('system do-not-disturb on the receiver rejects (OQ-011)', () async {
      bob.device = const DeviceConditions(systemDoNotDisturb: true);
      await bob.contacts.updatePolicy(alice.identity.publicKey, _allow);

      expect(
        await alice.manager.startTransmission(alice.contactOf(bob)),
        isA<Err<void>>(),
      );
      expect(bob.state, isA<SessionIdle>());
    });

    test(
      'notify-only without notifications rejects, then recovers (TD-022)',
      () async {
        bob.device = const DeviceConditions(
          screenLocked: true,
          canNotifyVoice: false,
        );
        expect(
          await alice.manager.startTransmission(alice.contactOf(bob)),
          isA<Err<void>>(),
        );
        expect(bob.state, isA<SessionIdle>());
        expect(bob.audio.isPlaying, isFalse);
        bob.device = const DeviceConditions(
          screenLocked: true,
          canNotifyVoice: true,
        );
        expect(
          await alice.manager.startTransmission(alice.contactOf(bob)),
          isA<Ok<void>>(),
        );
        expect((bob.state as SessionReceiving).notifyOnly, isTrue);
        expect(bob.audio.isPlaying, isFalse);
      },
    );

    test(
      'pending contacts cannot request voice even with allow (TD-023)',
      () async {
        await bob.contacts.update(
          alice.identity.publicKey,
          (c) => c.copyWith(
            status: PairingStatus.pending,
            policy: _allow,
            clearEndpoint: true,
          ),
        );
        final channel = await alice.rawChannelTo(bob);
        addTearDown(channel.close);
        expect(
          (await channel.receive() as Status).state,
          StatusState.unavailable,
        );
        channel.send(
          const TxRequest(
            sessionId: 11,
            frameMs: 20,
            bitrateKbps: 24,
            fec: true,
          ),
        );
        final error = await channel.receive();
        expect(error, isA<ErrorMessage>());
        expect((error as ErrorMessage).error, ProtocolError.unexpectedMessage);
        expect(await channel.receive(), isNull);
        expect(bob.state, isA<SessionIdle>());
        expect(bob.audio.isPlaying, isFalse);
        expect(bob.contactOf(alice).lastAddress, isNull);
        expect(bob.manager.presence.value, isEmpty);
      },
    );

    test('UNPAIR keeps blocking and closes every channel (TD-021)', () async {
      // Multiple authenticated channels can still be waiting for CONTROL.
      final first = await alice.rawChannelTo(bob);
      final second = await alice.rawChannelTo(bob);
      addTearDown(first.close);
      addTearDown(second.close);
      await first.receive();
      await second.receive();
      await bob.contacts.setBlocked(alice.identity.publicKey, true);
      first.send(const Unpair());
      await eventually(
        () => bob.contactOf(alice).status == PairingStatus.unpaired,
      );
      final kept = bob.contactOf(alice);
      expect(kept.policy.blocked, isTrue);
      expect(kept.lastAddress, isNull);
      expect(kept.lastPort, isNull);
      // There may be the STATUS(blocked) update before EOF, never acceptance.
      for (final c in [first, second]) {
        while (await c.receive() != null) {}
      }
      expect(await bob.manager.startTransmission(kept), isA<Err<void>>());
      expect(bob.audio.isPlaying, isFalse);
      final connections = bob.connections;
      expect(await bob.manager.probe(kept), isNull);
      expect(
        bob.connections,
        connections,
        reason: 'a revoked contact is never called',
      );
      // Even a modified peer with its old static key gets no new KK reply.
      final handshake = Handshake.kk(
        initiator: true,
        prologue: sessionPrologue,
        localStatic: alice.identity.privateKey,
        remoteStatic: bob.identity.publicKey,
      );
      final message = handshake.writeMessage();
      handshake.abandon();
      // ignore: close_sinks, closed through FrameConnection below
      final socket = await Socket.connect(
        InternetAddress.loopbackIPv4,
        bob.manager.listeningPort!,
      );
      final connection = FrameConnection(socket);
      addTearDown(connection.close);
      connection.send([protocolVersion, Kind.hsSession1, ...message]);
      expect(await connection.next(const Duration(seconds: 1)), isNull);
    });

    test(
      'UNPAIR revokes and closes every channel even if saving fails (TD-024)',
      () async {
        // Bob's own channel to Alice, and one from Alice.
        expect(
          await bob.manager.probe(bob.contactOf(alice)),
          StatusState.available,
        );
        final incoming = await alice.rawChannelTo(bob);
        addTearDown(incoming.close);
        await incoming.receive();

        bob.keystore.broken = true;
        incoming.send(const Unpair());
        await eventually(
          () => bob.contactOf(alice).status == PairingStatus.unpaired,
          reason: 'fails closed in memory',
        );
        while (await incoming.receive() != null) {}
        await eventually(
          () => bob.manager.presence.value.isEmpty,
          reason: 'the outgoing channel is closed too',
        );
        final revoked = bob.contactOf(alice);
        final connections = bob.connections;
        expect(await bob.manager.probe(revoked), isNull);
        expect(await bob.manager.startTransmission(revoked), isA<Err<void>>());
        expect(bob.connections, connections);
        expect(bob.audio.isPlaying, isFalse);
      },
    );

    test(
      'UNPAIR from a responder revokes the contact during TX (TD-021)',
      () async {
        final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
        SecureChannel? responder;
        server.listen((socket) async {
          final connection = FrameConnection(socket);
          final frame = await connection.next(const Duration(seconds: 2));
          final handshake = Handshake.kk(
            initiator: false,
            prologue: sessionPrologue,
            localStatic: bob.identity.privateKey,
            remoteStatic: alice.identity.publicKey,
          )..readMessage(frame!.sublist(2));
          connection.send([
            protocolVersion,
            Kind.hsSession2,
            ...handshake.writeMessage(),
          ]);
          final keys = deriveChannelKeys(handshake.finish(), media: true);
          keys.mediaI2R?.destroy();
          final channel = responder = SecureChannel(
            connection,
            sendKey: keys.controlR2I,
            receiveKey: keys.controlI2R,
          );
          channel.send(const Status(StatusState.available));
          expect(await channel.receive(), isA<StatusAck>(), reason: '§7.3');
          final request = await channel.receive() as TxRequest;
          channel.send(
            TxAccept(
              sessionId: request.sessionId,
              rxIndex: 1,
              mediaPort: 47110,
            ),
          );
        });
        addTearDown(() async {
          responder?.close();
          await server.close();
        });
        await alice.contacts.update(
          bob.identity.publicKey,
          (c) => c.copyWith(lastPort: server.port),
        );
        expect(
          await alice.manager.startTransmission(alice.contactOf(bob)),
          isA<Ok<void>>(),
        );
        expect(alice.audio.isCapturing, isTrue);
        responder!.send(const Unpair());
        await eventually(
          () => alice.contactOf(bob).status == PairingStatus.unpaired,
        );
        await eventually(() => !alice.audio.isCapturing);
        expect(alice.contactOf(bob).lastAddress, isNull);
        expect(await alice.manager.probe(alice.contactOf(bob)), isNull);
      },
    );

    test('a busy receiver rejects a second sender', () async {
      final carol = await Peer.create();
      addTearDown(carol.dispose);
      await carol.pair(bob);
      await bob.pair(carol, policy: _allow);
      await bob.contacts.updatePolicy(alice.identity.publicKey, _allow);

      expect(
        await alice.manager.startTransmission(alice.contactOf(bob)),
        isA<Ok<void>>(),
      );
      await eventually(() => bob.state is SessionReceiving);

      expect(
        await carol.manager.startTransmission(carol.contactOf(bob)),
        isA<Err<void>>(),
      );
      expect(carol.state, isA<SessionUnavailable>());
      expect(
        (bob.state as SessionReceiving).contact.publicKey,
        alice.identity.publicKey,
        reason: 'the first transmission goes on',
      );
      await alice.manager.stopTransmission();
    });

    test('consecutive transmissions reuse one channel', () async {
      await bob.contacts.updatePolicy(alice.identity.publicKey, _allow);

      for (var i = 0; i < 3; i++) {
        expect(
          await alice.manager.startTransmission(alice.contactOf(bob)),
          isA<Ok<void>>(),
          reason: 'transmission $i',
        );
        await eventually(() => bob.state is SessionReceiving);
        await alice.manager.stopTransmission();
        await eventually(() => bob.state is SessionIdle);
      }
      expect(alice.connections, 1);
    });

    test('the sender cuts at its limit with TX_END', () async {
      final shortAlice = await Peer.create(
        maxTransmissionDuration: const Duration(milliseconds: 300),
      );
      addTearDown(shortAlice.dispose);
      await shortAlice.pair(bob);
      await bob.pair(shortAlice, policy: _allow);

      expect(
        await shortAlice.manager.startTransmission(shortAlice.contactOf(bob)),
        isA<Ok<void>>(),
      );
      await eventually(() => shortAlice.state is SessionIdle);
      expect(shortAlice.audio.isCapturing, isFalse);
      await eventually(() => bob.state is SessionIdle);
    });

    group('the receiver ends a transmission it accepted', () {
      Future<void> talkToBob() async {
        await bob.contacts.updatePolicy(alice.identity.publicKey, _allow);
        expect(
          await alice.manager.startTransmission(alice.contactOf(bob)),
          isA<Ok<void>>(),
        );
        await eventually(() => bob.state is SessionReceiving);
        expect(alice.audio.isCapturing, isTrue);
      }

      Future<void> expectSenderCut() async {
        await eventually(() => alice.state is! SessionTalking);
        expect(alice.state, isA<SessionUnavailable>());
        expect(alice.audio.isCapturing, isFalse, reason: 'microphone closed');
      }

      test('by switching to do-not-disturb (INV-003)', () async {
        await talkToBob();
        bob.receiveState.value = ReceiveState.doNotDisturb;
        expect(bob.state, isA<SessionIdle>(), reason: 'at once, no bypass');
        expect(bob.audio.isPlaying, isFalse);
        await expectSenderCut();
      });

      test('by going offline', () async {
        await talkToBob();
        bob.receiveState.value = ReceiveState.offline;
        expect(bob.state, isA<SessionIdle>());
        await expectSenderCut();
      });

      test('by blocking the sender (spec §5)', () async {
        await talkToBob();
        await bob.contacts.setBlocked(alice.identity.publicKey, true);
        expect(bob.state, isA<SessionIdle>());
        await expectSenderCut();
      });

      test('by deleting the sender', () async {
        await talkToBob();
        await bob.contacts.remove(alice.identity.publicKey);
        expect(bob.state, isA<SessionIdle>());
        await expectSenderCut();
      });

      test('but not when an unrelated contact changes', () async {
        final carol = await Peer.create();
        addTearDown(carol.dispose);
        await bob.pair(carol);
        await talkToBob();
        await bob.contacts.setBlocked(carol.identity.publicKey, true);
        expect(bob.state, isA<SessionReceiving>());
        await alice.manager.stopTransmission();
      });

      test('after 2 s without media (protocol v1 §8.2)', () async {
        // Alice's microphone produces nothing: the stream is silent.
        await talkToBob();
        await eventually(
          () => bob.state is SessionIdle,
          timeout: const Duration(seconds: 5),
        );
        await expectSenderCut();
      });

      test('at its own limit, whatever the sender does (ADR-0015)', () async {
        final talkative = await Peer.create(syntheticCapture: true);
        final strictBob = await Peer.create(
          maxTransmissionDuration: const Duration(milliseconds: 100),
        );
        addTearDown(talkative.dispose);
        addTearDown(strictBob.dispose);
        await talkative.pair(strictBob);
        await strictBob.pair(talkative, policy: _allow);

        expect(
          await talkative.manager.startTransmission(
            talkative.contactOf(strictBob),
          ),
          isA<Ok<void>>(),
        );
        await eventually(() => strictBob.state is SessionReceiving);
        // Media keeps flowing; only the receiver's limit (+ grace) ends it.
        await eventually(
          () => strictBob.state is SessionIdle,
          timeout: const Duration(seconds: 5),
        );
        await eventually(() => talkative.state is! SessionTalking);
        expect(talkative.audio.isCapturing, isFalse);
      });
    });

    test('a sender that vanishes without TX_END ends the reception', () async {
      await bob.contacts.updatePolicy(alice.identity.publicKey, _allow);
      final raw = await alice.rawChannelTo(bob);
      expect(await raw.receive(), isA<Status>());
      raw.send(
        const TxRequest(sessionId: 7, frameMs: 20, bitrateKbps: 24, fec: true),
      );
      expect(await raw.receive(), isA<TxAccept>());
      await eventually(() => bob.state is SessionReceiving);

      raw.close(); // the TCP connection drops, nothing else is said
      await eventually(() => bob.state is SessionIdle);
      expect(bob.audio.isPlaying, isFalse);
    });

    test('a receiver learns the address, not the ephemeral port', () async {
      await bob.contacts.updatePolicy(alice.identity.publicKey, _allow);
      await bob.contacts.update(
        alice.identity.publicKey,
        (c) => c.copyWith(clearEndpoint: true),
      );

      await alice.manager.startTransmission(alice.contactOf(bob));
      await alice.manager.stopTransmission();

      await eventually(() => bob.contactOf(alice).lastAddress != null);
      final learned = bob.contactOf(alice);
      expect(learned.lastAddress, InternetAddress.loopbackIPv4.address);
      expect(learned.lastPort, defaultControlPort);
    });

    test(
      'OFFLINE closes the door: no listener, open channels told so',
      () async {
        final raw = await alice.rawChannelTo(bob);
        expect(await raw.receive(), isA<Status>());
        // Any first CONTROL makes it a live incoming channel (§7.2).
        raw.send(const RxReport(sessionId: 1, lossPermille: 0));
        await Future<void>.delayed(const Duration(milliseconds: 50));

        bob.receiveState.value = ReceiveState.offline;
        expect(
          await raw.receive(),
          isA<Close>().having((c) => c.reason, 'reason', CloseReason.offline),
        );
        await eventually(() => bob.manager.listeningPort == null);
        expect(
          await alice.manager.startTransmission(alice.contactOf(bob)),
          isA<Err<void>>(),
          reason: 'nobody answers in OFFLINE (spec §4)',
        );

        bob.receiveState.value = ReceiveState.available;
        await eventually(() => bob.manager.listeningPort != null);
      },
    );

    test('a message 1 that matches nobody is not remembered (§7.2)', () async {
      final port = bob.manager.listeningPort!;
      final ephemeral = SecretKey.random();
      addTearDown(ephemeral.destroy);
      Uint8List message1(SecretKey staticKey) {
        final handshake = Handshake.kk(
          initiator: true,
          prologue: sessionPrologue,
          localStatic: staticKey,
          remoteStatic: bob.identity.publicKey,
        )..debugUseEphemeral(ephemeral.sub(0, ephemeral.length));
        final m1 = handshake.writeMessage();
        handshake.abandon();
        return Uint8List.fromList([protocolVersion, Kind.hsSession1, ...m1]);
      }

      Future<Uint8List?> send(Uint8List frame) async {
        // ignore: close_sinks, closed below through the connection
        final socket = await Socket.connect(InternetAddress.loopbackIPv4, port);
        final connection = FrameConnection(socket);
        connection.send(frame);
        final reply = await connection.next(const Duration(seconds: 1));
        connection.close();
        return reply;
      }

      // A stranger copies the same e first: it matches no contact.
      final stranger = SecretKey.random();
      addTearDown(stranger.destroy);
      expect(await send(message1(stranger)), isNull);
      // Alice's real message 1 with that e still gets its answer.
      expect(await send(message1(alice.identity.privateKey)), isNotNull);
    });

    test(
      'a peer silent after the handshake does not hang «Conectando»',
      () async {
        // Answers message 1 as Bob would, then never sends STATUS.
        final mute = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
        final held = <FrameConnection>[];
        mute.listen((socket) async {
          final connection = FrameConnection(socket);
          held.add(connection);
          final frame = await connection.next(const Duration(seconds: 2));
          final handshake = Handshake.kk(
            initiator: false,
            prologue: sessionPrologue,
            localStatic: bob.identity.privateKey,
            remoteStatic: alice.identity.publicKey,
          )..readMessage(frame!.sublist(2));
          connection.send([
            protocolVersion,
            Kind.hsSession2,
            ...handshake.writeMessage(),
          ]);
          handshake.finish();
        });
        addTearDown(() async {
          for (final c in held) {
            c.close();
          }
          await mute.close();
        });
        final contact = alice.contactOf(bob).copyWith(lastPort: mute.port);

        final result = alice.manager.startTransmission(contact);
        expect(
          await result.timeout(const Duration(seconds: 5)),
          isA<Err<void>>(),
        );
        expect(alice.state, isA<SessionUnavailable>());
      },
    );

    test(
      'press, release and press while connecting share one connection',
      () async {
        // Accepts TCP but never answers the handshake (a slow peer).
        final silent = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
        final held = <Socket>[];
        silent.listen(held.add);
        addTearDown(() async {
          for (final s in held) {
            s.destroy();
          }
          await silent.close();
        });
        final contact = alice.contactOf(bob).copyWith(lastPort: silent.port);
        alice.connections = 0;

        final first = alice.manager.startTransmission(contact);
        await eventually(() => held.isNotEmpty);
        await alice.manager.stopTransmission();
        final second = alice.manager.startTransmission(contact);

        expect(await first, isA<Err<void>>());
        expect(await second, isA<Err<void>>());
        expect(alice.connections, 1, reason: 'no orphan channel with its keys');
      },
    );

    test('a replayed message 1 gets silence (ADR-0006 C2)', () async {
      final port = bob.manager.listeningPort!;
      final handshake = Handshake.kk(
        initiator: true,
        prologue: sessionPrologue,
        localStatic: alice.identity.privateKey,
        remoteStatic: bob.identity.publicKey,
      );
      final m1 = handshake.writeMessage();
      handshake.abandon();

      Future<Uint8List?> send(List<int> frame) async {
        // ignore: close_sinks, closed below through the connection
        final socket = await Socket.connect(InternetAddress.loopbackIPv4, port);
        final connection = FrameConnection(socket);
        connection.send(frame);
        final reply = await connection.next(const Duration(seconds: 1));
        connection.close();
        return reply;
      }

      final message1 = [protocolVersion, Kind.hsSession1, ...m1];
      expect(await send(message1), isNotNull);
      expect(await send(message1), isNull, reason: 'same e: silence');
    });

    test('an unknown wire version gets silence (AS-021)', () async {
      // ignore: close_sinks, closed below through the connection
      final socket = await Socket.connect(
        InternetAddress.loopbackIPv4,
        bob.manager.listeningPort!,
      );
      final connection = FrameConnection(socket);
      // Right length for message 1; only the version byte is wrong.
      connection.send([99, Kind.hsSession1, ...List.filled(48, 0)]);
      expect(await connection.next(const Duration(seconds: 1)), isNull);
      connection.close();
    });
  });

  group('MemorySessionManager', () {
    test('moves through talking and asking deterministically', () async {
      final manager = MemorySessionManager();
      addTearDown(manager.dispose);
      final contact = Contact(
        publicKey: Uint8List(32),
        deviceId: Uint8List(16),
        alias: 'Alice',
        pairingHash: Uint8List(32),
        status: PairingStatus.paired,
        since: DateTime(2026),
      );

      await manager.startTransmission(contact);
      expect(manager.sessionState.value, isA<SessionTalking>());
      await manager.stopTransmission();
      expect(manager.sessionState.value, isA<SessionIdle>());

      manager.setSessionState(SessionAsking(contact: contact, sessionId: 9));
      await manager.acceptIncoming(9);
      expect(manager.sessionState.value, isA<SessionReceiving>());
    });
  });
}
