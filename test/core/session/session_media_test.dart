// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/core/audio/audio_service.dart';
import 'package:neartalk/core/contacts/contacts.dart';
import 'package:neartalk/core/identity/identity.dart';
import 'package:neartalk/core/policy/policy.dart';
import 'package:neartalk/core/result.dart';
import 'package:neartalk/core/session/session.dart';
import 'package:neartalk/core/storage/secure_store.dart';
import 'package:neartalk/core/transport/discovery.dart';

import '../fake_keystore.dart';

void main() {
  group('LanSessionManager end-to-end audio media transmission', () {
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
    late MemoryAudioService audioA;
    late MemoryAudioService audioB;
    late LanSessionManager managerA;
    late LanSessionManager managerB;

    setUp(() async {
      dirA = await Directory.systemTemp.createTemp('session_media_a');
      dirB = await Directory.systemTemp.createTemp('session_media_b');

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

      audioA = MemoryAudioService(syntheticCapture: true);
      audioB = MemoryAudioService();

      managerA = LanSessionManager(
        identity: idA,
        contacts: contactsA,
        discovery: discoveryA,
        receiveState: receiveStateA,
        audioService: audioA,
        bindServer: (address, port) => ServerSocket.bind(address, 0),
      );
      managerB = LanSessionManager(
        identity: idB,
        contacts: contactsB,
        discovery: discoveryB,
        receiveState: receiveStateB,
        audioService: audioB,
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

    test('transmits Opus audio frames over encrypted UDP datagrams', () async {
      await managerB.start();
      await managerA.start();
      final serverBPort = managerB.listeningPort!;

      await contactsA.updateEndpoint(
        idB.publicKey,
        address: InternetAddress.loopbackIPv4.address,
        port: serverBPort,
      );

      await contactsB.updatePolicy(
        idA.publicKey,
        const ContactPolicy(liveVoice: LiveVoice.allow),
      );

      final contactBob = contactsA.find(idB.publicKey)!;
      final resultFuture = managerA.startTransmission(contactBob);

      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(managerA.sessionState.value, isA<SessionTalking>());
      expect(managerB.sessionState.value, isA<SessionReceiving>());

      final result = await resultFuture;
      expect(result, isA<Ok<void>>());

      // Wait for synthetic frames to be captured, sealed, transmitted, decrypted and pushed
      await Future<void>.delayed(const Duration(milliseconds: 150));

      expect(audioA.isCapturing, isTrue);
      expect(audioB.isPlaying, isTrue);
      expect(audioB.playedFrames, isNotEmpty);
      expect(audioB.playedFrames.first.frame.length, 60);

      // Stop transmission
      await managerA.stopTransmission();
      await Future<void>.delayed(const Duration(milliseconds: 100));

      expect(managerA.sessionState.value, isA<SessionIdle>());
      expect(managerB.sessionState.value, isA<SessionIdle>());
      expect(audioA.isCapturing, isFalse);
      expect(audioB.isPlaying, isFalse);
    });
  });
}
