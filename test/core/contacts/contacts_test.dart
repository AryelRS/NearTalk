// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/core/contacts/contacts.dart';
import 'package:neartalk/core/policy/policy.dart';
import 'package:neartalk/core/result.dart';
import 'package:neartalk/core/settings/settings.dart';
import 'package:neartalk/core/storage/secure_store.dart';

import '../fake_keystore.dart';

Contact _contact(
  int key, {
  PairingStatus status = PairingStatus.paired,
  DateTime? since,
}) => Contact(
  publicKey: Uint8List(32)..fillRange(0, 32, key),
  deviceId: Uint8List(16)..[0] = key,
  alias: 'Contacto $key',
  pairingHash: Uint8List(32)..[0] = key,
  status: status,
  since: since ?? DateTime.utc(2026, 10, 9),
);

void main() {
  late Directory dir;
  late SecureStore store;
  var now = DateTime.utc(2026, 10, 9);

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('neartalk_contacts');
    store = SecureStore(dir, FakeKeystore());
    now = DateTime.utc(2026, 10, 9);
  });
  tearDown(() => dir.delete(recursive: true));

  ContactsRepository repository() => ContactsRepository(store, now: () => now);

  test(
    'listening choice preserves changes queued before it and persists both pairs',
    () async {
      final r = repository();
      await r.load();
      final contact = _contact(1).copyWith(
        policy: const ContactPolicy(
          buzz: BuzzPermission.block,
          outputRoute: OutputRoute.earpiece,
        ),
      );
      await r.save(contact);
      final block = r.setBlocked(contact.publicKey, true);
      final favorite = r.setFavorite(contact.publicKey, true);
      final choice = r.setAlwaysListen(contact.publicKey, true);
      await block;
      await favorite;
      expect(await choice, isA<Ok<void>>());
      final stored = repository();
      await stored.load();
      var policy = stored.find(contact.publicKey)!.policy;
      expect(policy.liveVoice, LiveVoice.allow);
      expect(policy.lockedScreen, LockedScreenOutput.speaker);
      expect(policy.blocked, isTrue);
      expect(policy.favorite, isTrue);
      expect(policy.buzz, BuzzPermission.block);
      expect(policy.outputRoute, OutputRoute.earpiece);
      expect(
        await stored.setAlwaysListen(contact.publicKey, false),
        isA<Ok<void>>(),
      );
      await stored.load();
      policy = stored.find(contact.publicKey)!.policy;
      expect(policy.liveVoice, LiveVoice.askOrBlock);
      expect(policy.lockedScreen, LockedScreenOutput.notifyOnly);
      expect(policy.blocked, isTrue);
      expect(policy.favorite, isTrue);
    },
  );

  test(
    'listening choice never authorizes missing, pending or revoked contacts',
    () async {
      final r = repository();
      await r.load();
      final contact = _contact(1);
      expect(
        await r.setAlwaysListen(contact.publicKey, true),
        isA<Err<void>>(),
      );
      for (final status in [PairingStatus.pending, PairingStatus.unpaired]) {
        await r.save(contact.copyWith(status: status));
        expect(
          await r.setAlwaysListen(contact.publicKey, true),
          isA<Err<void>>(),
        );
        expect(
          r.find(contact.publicKey)!.policy.liveVoice,
          LiveVoice.askOrBlock,
        );
      }
      await r.save(contact);
      final revoked = r.markUnpaired(contact.publicKey);
      final choice = r.setAlwaysListen(contact.publicKey, true);
      await revoked;
      expect(await choice, isA<Err<void>>());
      expect(r.find(contact.publicKey)!.status, PairingStatus.unpaired);
      expect(r.find(contact.publicKey)!.policy.liveVoice, LiveVoice.askOrBlock);
    },
  );

  test('failed consent write preserves the conservative policy', () async {
    final key = FakeKeystore();
    final r = ContactsRepository(SecureStore(dir, key));
    await r.load();
    final contact = _contact(1);
    await r.save(contact);
    key.broken = true;
    expect(await r.setAlwaysListen(contact.publicKey, true), isA<Err<void>>());
    expect(r.find(contact.publicKey)!.policy.liveVoice, LiveVoice.askOrBlock);
    key.broken = false;
    await r.load();
    expect(
      r.find(contact.publicKey)!.policy.lockedScreen,
      LockedScreenOutput.notifyOnly,
    );
  });

  test('contacts persist, keyed by public key, with their policy', () async {
    final r = repository();
    expect(await r.load(), isA<Ok<void>>());
    await r.save(_contact(1));
    await r.save(
      _contact(2).copyWith(
        awaitingAck: true,
        policy: const ContactPolicy(favorite: true, liveVoice: LiveVoice.allow),
      ),
    );
    await r.save(
      _contact(1).copyWith(alias: 'Ana'),
    ); // replaces, never duplicates

    final again = repository();
    await again.load();
    expect(again.contacts.value, hasLength(2));
    final two = again.find(Uint8List(32)..fillRange(0, 32, 2))!;
    expect(two.awaitingAck, isTrue);
    expect(two.policy.favorite, isTrue);
    expect(two.policy.liveVoice, LiveVoice.allow);
    expect(again.find(Uint8List(32)..fillRange(0, 32, 1))!.alias, 'Ana');

    await again.remove(two.publicKey);
    final third = repository();
    await third.load();
    expect(third.contacts.value.map((c) => c.alias), ['Ana']);
  });

  test('pending pairings expire after 7 days; paired ones stay', () async {
    final r = repository();
    await r.load();
    await r.save(_contact(1, status: PairingStatus.pending));
    await r.save(_contact(2));
    expect(r.pendingCount, 1);
    now = now.add(const Duration(days: 7));
    final later = repository();
    await later.load();
    expect(later.contacts.value.map((c) => c.status), [PairingStatus.paired]);
    final reread = repository();
    await reread.load();
    expect(reread.pendingCount, 0, reason: 'the expiry was persisted');
  });

  test('remote unpair persists blocking and never expires (TD-021)', () async {
    final r = repository();
    await r.load();
    final contact = _contact(1).copyWith(
      awaitingAck: true,
      lastAddress: '192.168.1.2',
      lastPort: 47121,
      policy: const ContactPolicy(blocked: true, favorite: true),
    );
    await r.save(contact);
    expect(await r.markUnpaired(contact.publicKey), isA<Ok<void>>());
    // A connection already in flight must not restore its endpoint.
    await r.updateEndpoint(contact.publicKey, address: '192.168.1.3', port: 7);
    now = now.add(const Duration(days: 30));
    final reloaded = repository();
    await reloaded.load();
    final kept = reloaded.find(contact.publicKey)!;
    expect(kept.status, PairingStatus.unpaired);
    expect(kept.policy.blocked, isTrue);
    expect(kept.policy.favorite, isTrue);
    expect(kept.alias, contact.alias);
    expect(kept.awaitingAck, isFalse);
    expect(kept.lastAddress, isNull);
    expect(kept.lastPort, isNull);
    expect(reloaded.pendingCount, 0);
    await reloaded.setBlocked(kept.publicKey, false);
    expect(reloaded.find(kept.publicKey)!.status, PairingStatus.unpaired);
  });

  test(
    'a failed write publishes nothing and a later one still works',
    () async {
      final keystore = FakeKeystore();
      final failing = ContactsRepository(
        SecureStore(Directory('${dir.path}/failing'), keystore),
      );
      await failing.load();
      keystore.broken = true;
      expect(await failing.save(_contact(1)), isA<Err<void>>());
      expect(failing.contacts.value, isEmpty, reason: 'not on disk, not shown');
      expect(failing.pendingCount, 0);
      keystore.broken = false;
      expect(await failing.save(_contact(1)), isA<Ok<void>>());
      expect(failing.contacts.value, hasLength(1));
    },
  );

  test('a remote unpair that fails to save still revokes, and is saved later '
      '(TD-024)', () async {
    final keystore = FakeKeystore();
    final failingStore = SecureStore(
      Directory('${dir.path}/failing'),
      keystore,
    );
    final r = ContactsRepository(failingStore);
    await r.load();
    final contact = _contact(1).copyWith(lastAddress: '192.168.1.2');
    await r.save(contact);
    await r.save(_contact(2));

    keystore.broken = true;
    expect(await r.markUnpaired(contact.publicKey), isA<Err<void>>());
    final revoked = r.find(contact.publicKey)!;
    expect(revoked.status, PairingStatus.unpaired, reason: 'fails closed');
    expect(revoked.lastAddress, isNull);
    // A later change neither loses nor undoes the revocation.
    expect(await r.rename(_contact(2).publicKey, 'Beto'), isA<Err<void>>());
    expect(r.find(contact.publicKey)!.status, PairingStatus.unpaired);

    keystore.broken = false;
    final onDisk = ContactsRepository(failingStore);
    await onDisk.load();
    expect(
      onDisk.find(contact.publicKey)!.status,
      PairingStatus.paired,
      reason: 'nothing pretends it was saved',
    );

    expect(await r.rename(_contact(2).publicKey, 'Beto'), isA<Ok<void>>());
    final reloaded = ContactsRepository(failingStore);
    await reloaded.load();
    expect(reloaded.find(contact.publicKey)!.status, PairingStatus.unpaired);
    expect(reloaded.find(_contact(2).publicKey)!.alias, 'Beto');
  });

  test('an unsaved revocation is saved again on its own (TD-026)', () async {
    final keystore = FakeKeystore();
    final retryStore = SecureStore(Directory('${dir.path}/retry'), keystore);
    final r = ContactsRepository(
      retryStore,
      revocationRetries: List.filled(20, const Duration(milliseconds: 50)),
    );
    addTearDown(r.dispose);
    await r.load();
    await r.save(_contact(1));
    keystore.broken = true;
    expect(await r.markUnpaired(_contact(1).publicKey), isA<Err<void>>());
    // Some retries fail while the Keystore is still broken...
    await Future<void>.delayed(const Duration(milliseconds: 200));
    keystore.broken = false;
    // ...and a later one saves it, with nothing else written.
    Future<PairingStatus?> onDisk() async {
      final reloaded = ContactsRepository(retryStore);
      await reloaded.load();
      return reloaded.find(_contact(1).publicKey)?.status;
    }

    final deadline = DateTime.now().add(const Duration(seconds: 3));
    while (await onDisk() != PairingStatus.unpaired) {
      if (DateTime.now().isAfter(deadline)) fail('never saved');
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  });

  test('changes made together are applied in order, none lost', () async {
    final r = repository();
    await r.load();
    await Future.wait([
      for (var i = 1; i <= 5; i++) r.save(_contact(i)),
      r.remove(Uint8List(32)..fillRange(0, 32, 3)),
    ]);
    expect(r.contacts.value.map((c) => c.alias).toSet(), {
      'Contacto 1',
      'Contacto 2',
      'Contacto 4',
      'Contacto 5',
    });
    final again = repository();
    await again.load();
    expect(again.contacts.value, hasLength(4));
  });

  test('rename sanitizes the name and keeps the rest', () async {
    final r = repository();
    await r.load();
    await r.save(
      _contact(1).copyWith(policy: const ContactPolicy(favorite: true)),
    );
    final key = Uint8List(32)..fillRange(0, 32, 1);
    expect(await r.rename(key, '  Ana\u202E  '), isA<Ok<void>>());
    expect(r.find(key)!.alias, 'Ana');
    expect(r.find(key)!.policy.favorite, isTrue);
    expect(await r.rename(Uint8List(32), 'Nadie'), isA<Ok<void>>());
    expect(r.contacts.value, hasLength(1));
  });

  test('the last endpoint persists and can be forgotten (R-020)', () async {
    final r = repository();
    await r.load();
    final key = Uint8List(32)..fillRange(0, 32, 1);
    await r.save(_contact(1));

    await r.updateEndpoint(key, address: '192.168.1.20', port: 47110);
    final again = repository();
    await again.load();
    expect(again.find(key)!.lastAddress, '192.168.1.20');
    expect(again.find(key)!.lastPort, 47110);

    await again.clearEndpoint(key);
    final third = repository();
    await third.load();
    expect(third.find(key)!.lastAddress, isNull);
    expect(third.find(key)!.lastPort, isNull);
  });

  test(
    'a changed contact keeps changes made meanwhile (no stale copy)',
    () async {
      final r = repository();
      await r.load();
      final key = Uint8List(32)..fillRange(0, 32, 1);
      await r.save(_contact(1));

      // Two writers that each read "their" contact first.
      await Future.wait([
        r.setFavorite(key, true),
        r.updateEndpoint(key, address: '10.0.0.2', port: 47110),
        r.rename(key, 'Ana'),
      ]);
      final c = r.find(key)!;
      expect(c.policy.favorite, isTrue);
      expect(c.lastAddress, '10.0.0.2');
      expect(c.alias, 'Ana');
    },
  );

  test(
    'a malformed contacts document fails for good, never half-read',
    () async {
      await store.writeJson(
        'contacts',
        schemaVersion: 1,
        document: {
          'contacts': [
            {'publicKey': 'not base64!', 'alias': 3},
          ],
        },
      );
      final r = repository();
      expect(
        await r.load(),
        isA<Err<void>>().having(
          (e) => (e.failure as StorageFailure).permanent,
          'permanent',
          isTrue,
        ),
      );
      expect(r.contacts.value, isEmpty);
    },
  );

  test('a document of another schema version is refused', () async {
    await store.writeJson(
      'contacts',
      schemaVersion: 2,
      document: {'contacts': []},
    );
    expect(await repository().load(), isA<Err<void>>());
  });

  test(
    'policy updates: favorite, blocked, and custom policy persist',
    () async {
      final r = repository();
      await r.load();
      final key = Uint8List(32)..fillRange(0, 32, 1);
      await r.save(_contact(1));

      expect(await r.setFavorite(key, true), isA<Ok<void>>());
      expect(r.find(key)!.policy.favorite, isTrue);

      expect(await r.setBlocked(key, true), isA<Ok<void>>());
      expect(r.find(key)!.policy.blocked, isTrue);

      expect(
        await r.updatePolicy(
          key,
          const ContactPolicy(
            favorite: true,
            blocked: false,
            liveVoice: LiveVoice.allow,
            lockedScreen: LockedScreenOutput.speaker,
          ),
        ),
        isA<Ok<void>>(),
      );

      final again = repository();
      await again.load();
      final saved = again.find(key)!;
      expect(saved.policy.favorite, isTrue);
      expect(saved.policy.blocked, isFalse);
      expect(saved.policy.liveVoice, LiveVoice.allow);
      expect(saved.policy.lockedScreen, LockedScreenOutput.speaker);
    },
  );

  test('settings sanitize the display name and persist receiveState', () async {
    final s = SettingsRepository(store);
    await s.load();
    expect(s.settings.value.onboardingSeen, isFalse);
    expect(s.settings.value.receiveState, ReceiveState.available);
    expect(s.receiveState.value, ReceiveState.available);

    var notifiedState = ReceiveState.available;
    s.receiveState.addListener(() => notifiedState = s.receiveState.value);

    await s.update(
      displayName: '  Ana\u202E ',
      onboardingSeen: true,
      receiveState: ReceiveState.doNotDisturb,
    );
    expect(notifiedState, ReceiveState.doNotDisturb);

    final again = SettingsRepository(store);
    await again.load();
    expect(again.settings.value.displayName, 'Ana');
    expect(again.settings.value.onboardingSeen, isTrue);
    expect(again.settings.value.receiveState, ReceiveState.doNotDisturb);
    expect(again.receiveState.value, ReceiveState.doNotDisturb);
  });

  test('settings with missing receiveState defaults to available', () async {
    await store.writeJson(
      'settings',
      schemaVersion: 1,
      document: {'displayName': 'Bob', 'onboardingSeen': true},
    );
    final s = SettingsRepository(store);
    expect(await s.load(), isA<Ok<void>>());
    expect(s.settings.value.receiveState, ReceiveState.available);
  });

  test('settings with invalid receiveState fails permanently', () async {
    await store.writeJson(
      'settings',
      schemaVersion: 1,
      document: {
        'displayName': 'Bob',
        'onboardingSeen': true,
        'receiveState': 'invalidState',
      },
    );
    final s = SettingsRepository(store);
    expect(await s.load(), isA<Err<void>>());
  });

  test(
    'PolicyEngine.decide delegates to decideVoice and effectiveReceiveState',
    () {
      const policy = ContactPolicy(favorite: true);
      final decision = PolicyEngine.decide(
        policy: policy,
        state: ReceiveState.available,
        device: const DeviceConditions(),
      );
      expect(decision, isA<AskReceiver>());

      expect(
        effectiveReceiveState(
          intended: ReceiveState.available,
          hasLocalNetwork: true,
        ),
        ReceiveState.available,
      );
      expect(
        effectiveReceiveState(
          intended: ReceiveState.available,
          hasLocalNetwork: false,
        ),
        ReceiveState.offline,
      );
    },
  );
}
