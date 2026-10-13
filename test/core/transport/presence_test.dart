// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/core/contacts/contacts.dart';
import 'package:neartalk/core/crypto/noise.dart';
import 'package:neartalk/core/crypto/sodium.dart';
import 'package:neartalk/core/identity/identity.dart';
import 'package:neartalk/core/policy/policy.dart';
import 'package:neartalk/core/protocol/control.dart';
import 'package:neartalk/core/protocol/wire.dart';
import 'package:neartalk/core/result.dart';
import 'package:neartalk/core/storage/secure_store.dart';
import 'package:neartalk/core/transport/discovery.dart';
import 'package:neartalk/core/transport/frame_connection.dart';
import 'package:neartalk/core/transport/presence.dart';

import '../fake_keystore.dart';

void main() {
  group('statusStateForContact', () {
    final normalContact = Contact(
      publicKey: Uint8List(32),
      deviceId: Uint8List(16),
      alias: 'Alice',
      pairingHash: Uint8List(32),
      status: PairingStatus.paired,
      since: DateTime.now(),
    );

    final favoriteContact = normalContact.copyWith(
      policy: const ContactPolicy(favorite: true),
    );

    final blockedContact = normalContact.copyWith(
      policy: const ContactPolicy(blocked: true),
    );

    final pendingContact = normalContact.copyWith(
      status: PairingStatus.pending,
    );

    test('blocked contacts always receive unavailable (DP-015)', () {
      expect(
        statusStateForContact(blockedContact, ReceiveState.available),
        StatusState.unavailable,
      );
      expect(
        statusStateForContact(blockedContact, ReceiveState.doNotDisturb),
        StatusState.unavailable,
      );
    });

    test('pending contacts always receive unavailable', () {
      expect(
        statusStateForContact(pendingContact, ReceiveState.available),
        StatusState.unavailable,
      );
    });

    test('maps available, favoritesOnly, doNotDisturb correctly', () {
      expect(
        statusStateForContact(normalContact, ReceiveState.available),
        StatusState.available,
      );
      expect(
        statusStateForContact(normalContact, ReceiveState.favoritesOnly),
        StatusState.unavailable,
      );
      expect(
        statusStateForContact(favoriteContact, ReceiveState.favoritesOnly),
        StatusState.available,
      );
      expect(
        statusStateForContact(normalContact, ReceiveState.doNotDisturb),
        StatusState.doNotDisturb,
      );
      expect(
        statusStateForContact(normalContact, ReceiveState.offline),
        StatusState.unavailable,
      );
    });
  });

  group('LanPresenceManager with real loopback sockets', () {
    late Directory tempDir;
    late Identity idA;
    late Identity idB;
    late FakeKeystore keystoreA;
    late FakeKeystore keystoreB;
    late SecureStore storeA;
    late SecureStore storeB;
    late ContactsRepository contactsA;
    late ContactsRepository contactsB;
    late MemoryPeerDiscovery discoveryA;
    late MemoryPeerDiscovery discoveryB;
    late ValueNotifier<ReceiveState> receiveStateA;
    late ValueNotifier<ReceiveState> receiveStateB;
    late LanPresenceManager managerA;
    late LanPresenceManager managerB;
    var connectionsA = 0;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('presence_test_');
      keystoreA = FakeKeystore();
      keystoreB = FakeKeystore();
      storeA = SecureStore(Directory('${tempDir.path}/a'), keystoreA);
      storeB = SecureStore(Directory('${tempDir.path}/b'), keystoreB);

      idA = (await IdentityRepository(storeA).loadOrCreate() as Ok<Identity>)
          .value;
      idB = (await IdentityRepository(storeB).loadOrCreate() as Ok<Identity>)
          .value;

      contactsA = ContactsRepository(storeA);
      contactsB = ContactsRepository(storeB);
      await contactsA.load();
      await contactsB.load();

      // Pair A and B
      final contactB = Contact(
        publicKey: idB.publicKey,
        deviceId: idB.deviceId,
        alias: 'Bob',
        pairingHash: Uint8List(32),
        status: PairingStatus.paired,
        since: DateTime.now(),
      );
      final contactA = Contact(
        publicKey: idA.publicKey,
        deviceId: idA.deviceId,
        alias: 'Alice',
        pairingHash: Uint8List(32),
        status: PairingStatus.paired,
        since: DateTime.now(),
      );
      await contactsA.save(contactB);
      await contactsB.save(contactA);

      discoveryA = MemoryPeerDiscovery(ownInstanceName: 'nt-aaaa1111');
      discoveryB = MemoryPeerDiscovery(ownInstanceName: 'nt-bbbb2222');

      receiveStateA = ValueNotifier(ReceiveState.available);
      receiveStateB = ValueNotifier(ReceiveState.available);

      managerA = LanPresenceManager(
        identity: idA,
        contacts: contactsA,
        discovery: discoveryA,
        receiveState: receiveStateA,
        bindServer: (port) =>
            ServerSocket.bind(InternetAddress.loopbackIPv4, 0),
        connectSocket: (host, port, timeout) {
          connectionsA++;
          return Socket.connect(host, port, timeout: timeout);
        },
      );
      connectionsA = 0;

      managerB = LanPresenceManager(
        identity: idB,
        contacts: contactsB,
        discovery: discoveryB,
        receiveState: receiveStateB,
        bindServer: (port) =>
            ServerSocket.bind(InternetAddress.loopbackIPv4, 0),
      );
    });

    tearDown(() async {
      managerA.dispose();
      managerB.dispose();
      discoveryA.dispose();
      discoveryB.dispose();
      receiveStateA.dispose();
      receiveStateB.dispose();
      idA.privateKey.destroy();
      idB.privateKey.destroy();
      await tempDir.delete(recursive: true);
    });

    test(
      'probes paired contact and recognizes presence via Noise KK (OQ-004)',
      () async {
        await managerB.start();
        await managerA.start();

        // Discover B's endpoint
        final serverBPort = managerB.listeningPort;
        expect(serverBPort, isNotNull);

        discoveryA.addPeer(
          DiscoveredPeer(
            instanceName: 'nt-bbbb2222',
            address: InternetAddress.loopbackIPv4,
            port: serverBPort!,
            discoveredAt: DateTime.now(),
          ),
        );

        final contactB = contactsA.find(idB.publicKey)!;
        final status = await managerA.probe(contactB);

        expect(status, StatusState.available);

        // Check that A's presence map has B
        expect(managerA.presence.value, isNotEmpty);

        // And A learned B's endpoint
        final updatedB = contactsA.find(idB.publicKey)!;
        expect(updatedB.lastPort, serverBPort);
      },
    );

    test('concurrent probes of one contact share one connection', () async {
      await managerB.start();
      await managerA.start();
      final contactB = contactsA
          .find(idB.publicKey)!
          .copyWith(
            lastAddress: InternetAddress.loopbackIPv4.address,
            lastPort: managerB.listeningPort,
          );
      connectionsA = 0;

      final results = await Future.wait([
        managerA.probe(contactB),
        managerA.probe(contactB),
      ]);
      expect(results, [StatusState.available, StatusState.available]);
      expect(connectionsA, 1);
      expect(managerA.presence.value, hasLength(1));
    });

    test('stranger gets silent close without leaking identity', () async {
      await managerB.start();
      final serverBPort = managerB.listeningPort;

      // Stranger connects
      // ignore: close_sinks, closed via connection.close()
      final strangerSocket = await Socket.connect(
        InternetAddress.loopbackIPv4,
        serverBPort!,
      );
      final connection = FrameConnection(strangerSocket);

      // Send arbitrary unauthenticated or stranger frame
      final strangerKey = SecretKey.random();
      final strangerHandshake = Handshake.kk(
        initiator: true,
        prologue: sessionPrologue,
        localStatic: strangerKey,
        remoteStatic: idB.publicKey,
      );

      connection.send([
        protocolVersion,
        Kind.hsSession1,
        ...strangerHandshake.writeMessage(),
      ]);

      // Stranger waits for reply: should get null / closed
      final reply = await connection.next(const Duration(seconds: 1));
      expect(reply, isNull);

      connection.close();
      strangerKey.destroy();
    });
  });

  group('MemoryPresenceManager', () {
    test('updates presence deterministically', () async {
      final manager = MemoryPresenceManager();
      final key = Uint8List(32);
      final contact = Contact(
        publicKey: key,
        deviceId: Uint8List(16),
        alias: 'Test',
        pairingHash: Uint8List(32),
        status: PairingStatus.paired,
        since: DateTime.now(),
      );

      expect(manager.presence.value, isEmpty);
      expect(await manager.probe(contact), isNull);

      manager.setContactPresence(key, StatusState.available);
      expect(manager.presence.value, hasLength(1));
      expect(await manager.probe(contact), StatusState.available);

      manager.setContactPresence(key, null);
      expect(manager.presence.value, isEmpty);

      manager.dispose();
    });
  });
}
