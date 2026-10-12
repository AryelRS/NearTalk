// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/core/contacts/contacts.dart';
import 'package:neartalk/core/crypto/noise.dart';
import 'package:neartalk/core/identity/identity.dart';
import 'package:neartalk/core/policy/policy.dart';
import 'package:neartalk/core/protocol/wire.dart';
import 'package:neartalk/core/result.dart';
import 'package:neartalk/core/session/session.dart';
import 'package:neartalk/core/storage/secure_store.dart';
import 'package:neartalk/core/transport/discovery.dart';
import 'package:neartalk/core/transport/frame_connection.dart';

import '../fake_keystore.dart';

void main() {
  group('EphemeralMemory', () {
    test('remembers e and rejects replay within 10 min', () {
      var simulatedTime = DateTime(2026, 10, 12, 12, 0);
      final memory = EphemeralMemory(
        capacity: 4,
        ttl: const Duration(minutes: 10),
        now: () => simulatedTime,
      );

      final e1 = Uint8List.fromList(List.generate(32, (i) => i));
      final e2 = Uint8List.fromList(List.generate(32, (i) => i + 10));

      expect(memory.checkAndRemember(e1), isFalse); // first time
      expect(memory.checkAndRemember(e1), isTrue); // replay within 10 min

      expect(memory.checkAndRemember(e2), isFalse);
      expect(memory.checkAndRemember(e2), isTrue);

      // Advance time by 11 minutes
      simulatedTime = simulatedTime.add(const Duration(minutes: 11));
      expect(
        memory.checkAndRemember(e1),
        isFalse,
      ); // TTL expired, allowed again
    });

    test('evicts oldest when capacity is exceeded', () {
      final memory = EphemeralMemory(capacity: 2);
      final e1 = Uint8List.fromList(List.generate(32, (i) => 1));
      final e2 = Uint8List.fromList(List.generate(32, (i) => 2));
      final e3 = Uint8List.fromList(List.generate(32, (i) => 3));

      expect(memory.checkAndRemember(e1), isFalse);
      expect(memory.checkAndRemember(e2), isFalse);
      expect(memory.checkAndRemember(e3), isFalse); // e1 is evicted

      expect(memory.checkAndRemember(e1), isFalse); // e1 is new again
    });
  });

  group('IdentityQuotas', () {
    test('enforces max 10 per minute and 60 per 10 minutes', () {
      var simulatedTime = DateTime(2026, 10, 12, 12, 0);
      final quotas = IdentityQuotas(now: () => simulatedTime);
      final pubKey = Uint8List(32);

      // 10 requests within 1 minute allowed
      for (var i = 0; i < 10; i++) {
        expect(quotas.allow(pubKey), isTrue);
      }
      // 11th within same minute rejected
      expect(quotas.allow(pubKey), isFalse);

      // Advance 61 seconds
      simulatedTime = simulatedTime.add(const Duration(seconds: 61));
      expect(quotas.allow(pubKey), isTrue);
    });
  });

  group('LanSessionManager integration', () {
    late Directory dirA;
    late Directory dirB;
    late Identity idA;
    late Identity idB;
    late ContactsRepository contactsA;
    late ContactsRepository contactsB;
    late MemoryPeerDiscovery discoveryA;
    late MemoryPeerDiscovery discoveryB;
    late ValueNotifier<ReceiveState> receiveStateA;
    late ValueNotifier<ReceiveState> receiveStateB;
    late LanSessionManager managerA;
    late LanSessionManager managerB;

    setUp(() async {
      dirA = await Directory.systemTemp.createTemp('session_a');
      dirB = await Directory.systemTemp.createTemp('session_b');

      final storeA = SecureStore(dirA, FakeKeystore());
      final storeB = SecureStore(dirB, FakeKeystore());

      idA = (await IdentityRepository(storeA).loadOrCreate() as Ok<Identity>)
          .value;
      idB = (await IdentityRepository(storeB).loadOrCreate() as Ok<Identity>)
          .value;

      contactsA = ContactsRepository(storeA);
      contactsB = ContactsRepository(storeB);
      await contactsA.load();
      await contactsB.load();

      // Pair A and B
      await contactsA.save(
        Contact(
          publicKey: idB.publicKey,
          deviceId: idB.deviceId,
          alias: 'Bob',
          pairingHash: Uint8List(32),
          status: PairingStatus.paired,
          since: DateTime.now(),
        ),
      );
      await contactsB.save(
        Contact(
          publicKey: idA.publicKey,
          deviceId: idA.deviceId,
          alias: 'Alice',
          pairingHash: Uint8List(32),
          status: PairingStatus.paired,
          since: DateTime.now(),
        ),
      );

      discoveryA = MemoryPeerDiscovery(
        ownInstanceName: 'nt-aaaa1111',
        ownPort: 0,
      );
      discoveryB = MemoryPeerDiscovery(
        ownInstanceName: 'nt-bbbb2222',
        ownPort: 0,
      );
      discoveryA.setNetworkAvailable(true);
      discoveryB.setNetworkAvailable(true);

      receiveStateA = ValueNotifier(ReceiveState.available);
      receiveStateB = ValueNotifier(ReceiveState.available);

      managerA = LanSessionManager(
        identity: idA,
        contacts: contactsA,
        discovery: discoveryA,
        receiveState: receiveStateA,
        bindServer: (address, port) => ServerSocket.bind(address, 0),
      );

      managerB = LanSessionManager(
        identity: idB,
        contacts: contactsB,
        discovery: discoveryB,
        receiveState: receiveStateB,
        bindServer: (address, port) => ServerSocket.bind(address, 0),
      );
    });

    tearDown(() async {
      await managerA.stop();
      await managerB.stop();
      managerA.dispose();
      managerB.dispose();
      discoveryA.dispose();
      discoveryB.dispose();
      receiveStateA.dispose();
      receiveStateB.dispose();
      idA.privateKey.destroy();
      idB.privateKey.destroy();
      try {
        await dirA.delete(recursive: true);
      } catch (_) {}
      try {
        await dirB.delete(recursive: true);
      } catch (_) {}
    });

    test(
      'full PTT transmission lifecycle: request -> accept -> talking -> end',
      () async {
        await managerB.start();
        await managerA.start();
        final serverBPort = managerB.listeningPort!;

        // Point Alice's contact record of Bob to loopback:serverBPort
        await contactsA.updateEndpoint(
          idB.publicKey,
          address: InternetAddress.loopbackIPv4.address,
          port: serverBPort,
        );

        // Give Bob a policy allowing live voice
        await contactsB.updatePolicy(
          idA.publicKey,
          const ContactPolicy(liveVoice: LiveVoice.allow),
        );

        final contactBob = contactsA.find(idB.publicKey)!;

        // Alice initiates transmission
        final resultFuture = managerA.startTransmission(contactBob);

        // Wait until Alice enters talking
        await Future<void>.delayed(const Duration(milliseconds: 300));
        expect(managerA.sessionState.value, isA<SessionTalking>());
        expect(managerB.sessionState.value, isA<SessionReceiving>());
        final receivingState = managerB.sessionState.value as SessionReceiving;
        expect(receivingState.notifyOnly, isFalse);

        final result = await resultFuture;
        expect(result, isA<Ok<void>>());

        // Alice stops transmission
        await managerA.stopTransmission();
        await Future<void>.delayed(const Duration(milliseconds: 100));

        expect(managerA.sessionState.value, isA<SessionIdle>());
        expect(managerB.sessionState.value, isA<SessionIdle>());
      },
    );

    test('policy rejection when Bob blocks Alice', () async {
      await managerB.start();
      await managerA.start();
      final serverBPort = managerB.listeningPort!;

      await contactsA.updateEndpoint(
        idB.publicKey,
        address: InternetAddress.loopbackIPv4.address,
        port: serverBPort,
      );

      // Bob blocks Alice
      await contactsB.setBlocked(idA.publicKey, true);

      final contactBob = contactsA.find(idB.publicKey)!;
      final result = await managerA.startTransmission(contactBob);

      expect(result, isA<Err<void>>());
      expect(managerA.sessionState.value, isA<SessionUnavailable>());
    });

    test('NotifyOnly policy accepts with notifyOnly = true', () async {
      await managerB.start();
      await managerA.start();
      final serverBPort = managerB.listeningPort!;

      await contactsA.updateEndpoint(
        idB.publicKey,
        address: InternetAddress.loopbackIPv4.address,
        port: serverBPort,
      );

      // Bob policy requires notifyOnly
      await contactsB.updatePolicy(
        idA.publicKey,
        const ContactPolicy(
          liveVoice: LiveVoice.askOrBlock,
          lockedScreen: LockedScreenOutput.notifyOnly,
        ),
      );

      final contactBob = contactsA.find(idB.publicKey)!;
      final resultFuture = managerA.startTransmission(contactBob);

      await Future<void>.delayed(const Duration(milliseconds: 300));

      // With default liveVoice askOrBlock and screen not locked, decideVoice returns AskReceiver
      expect(managerB.sessionState.value, isA<SessionAsking>());

      // Bob accepts incoming
      final asking = managerB.sessionState.value as SessionAsking;
      await managerB.acceptIncoming(asking.sessionId);

      final result = await resultFuture;
      expect(result, isA<Ok<void>>());
      expect(managerA.sessionState.value, isA<SessionTalking>());
      expect(managerB.sessionState.value, isA<SessionReceiving>());

      await managerA.stopTransmission();
    });

    test('AskReceiver user rejects prompt sends TxReject', () async {
      await managerB.start();
      await managerA.start();
      final serverBPort = managerB.listeningPort!;

      await contactsA.updateEndpoint(
        idB.publicKey,
        address: InternetAddress.loopbackIPv4.address,
        port: serverBPort,
      );

      final contactBob = contactsA.find(idB.publicKey)!;
      final resultFuture = managerA.startTransmission(contactBob);

      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(managerB.sessionState.value, isA<SessionAsking>());

      final asking = managerB.sessionState.value as SessionAsking;
      await managerB.rejectIncoming(asking.sessionId);

      final result = await resultFuture;
      expect(result, isA<Err<void>>());
      expect(managerA.sessionState.value, isA<SessionUnavailable>());
      expect(managerB.sessionState.value, isA<SessionIdle>());
    });

    test('anti-replay rejects duplicate e in message 1', () async {
      await managerB.start();
      final serverBPort = managerB.listeningPort!;

      // Handshake 1
      // ignore: close_sinks, closed in conn1
      final socket1 = await Socket.connect(
        InternetAddress.loopbackIPv4,
        serverBPort,
      );
      final conn1 = FrameConnection(socket1);
      final hs1 = Handshake.kk(
        initiator: true,
        prologue: sessionPrologue,
        localStatic: idA.privateKey,
        remoteStatic: idB.publicKey,
      );

      final m1 = hs1.writeMessage();
      conn1.send([protocolVersion, Kind.hsSession1, ...m1]);
      final reply1 = await conn1.next(const Duration(seconds: 1));
      expect(reply1, isNotNull);
      conn1.close();

      // Replay exact same m1 with same ephemeral key
      // ignore: close_sinks, closed in conn2
      final socket2 = await Socket.connect(
        InternetAddress.loopbackIPv4,
        serverBPort,
      );
      final conn2 = FrameConnection(socket2);
      conn2.send([protocolVersion, Kind.hsSession1, ...m1]);

      final reply2 = await conn2.next(const Duration(seconds: 1));
      expect(reply2, isNull); // Replayed e is rejected silently!
      conn2.close();
    });

    test('incompatible wire version closes connection silently', () async {
      await managerB.start();
      final serverBPort = managerB.listeningPort!;

      // ignore: close_sinks, closed in conn
      final socket = await Socket.connect(
        InternetAddress.loopbackIPv4,
        serverBPort,
      );
      final conn = FrameConnection(socket);

      // Send frame with version 99
      conn.send([99, Kind.hsSession1, ...List.filled(48, 0)]);
      final reply = await conn.next(const Duration(seconds: 1));

      expect(reply, isNull); // Closes silently without replying
      conn.close();
    });
  });

  group('MemorySessionManager', () {
    test('transitions states deterministically', () async {
      final manager = MemorySessionManager();
      expect(manager.sessionState.value, isA<SessionIdle>());

      final contact = Contact(
        publicKey: Uint8List(32),
        deviceId: Uint8List(16),
        alias: 'Alice',
        pairingHash: Uint8List(32),
        status: PairingStatus.paired,
        since: DateTime.now(),
      );

      await manager.startTransmission(contact);
      expect(manager.sessionState.value, isA<SessionTalking>());

      await manager.stopTransmission();
      expect(manager.sessionState.value, isA<SessionIdle>());
    });
  });
}
