// SPDX-License-Identifier: GPL-3.0-or-later
// Both sides of a pairing over real TCP sockets on this machine's LAN address
// (QR addresses must be private, so loopback does not qualify: T-29).
import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/core/contacts/contacts.dart';
import 'package:neartalk/core/identity/identity.dart';
import 'package:neartalk/core/pairing/pairing.dart';
import 'package:neartalk/core/platform/device.dart';
import 'package:neartalk/core/policy/policy.dart';
import 'package:neartalk/core/protocol/qr.dart';
import 'package:neartalk/core/result.dart';
import 'package:neartalk/core/storage/secure_store.dart';

import '../fake_keystore.dart';

const _timeouts = PairingTimeouts(
  qr: Duration(seconds: 30),
  hello: Duration(seconds: 3),
  sas: Duration(seconds: 5),
  commit: Duration(seconds: 3),
);

final class _Side {
  _Side(this.identity, this.contacts, this.keystore, this.store);
  final Identity identity;
  final ContactsRepository contacts;
  final FakeKeystore keystore;
  final SecureStore store;

  /// The contacts as a restart would read them from disk.
  Future<List<Contact>> onDisk() async {
    final reread = ContactsRepository(store);
    await reread.load();
    return reread.contacts.value;
  }
}

Future<_Side> _side(Directory dir, String name) async {
  final keystore = FakeKeystore();
  final store = SecureStore(Directory('${dir.path}/$name'), keystore);
  final identity =
      (await IdentityRepository(store).loadOrCreate() as Ok<Identity>).value;
  final contacts = ContactsRepository(store);
  await contacts.load();
  return _Side(identity, contacts, keystore, store);
}

Future<T> _until<T extends PairingState>(Pairing p) async {
  final done = Completer<T>();
  void check() {
    final s = p.state.value;
    if (s is T && !done.isCompleted) done.complete(s);
  }

  p.state.addListener(check);
  check();
  try {
    return await done.future.timeout(const Duration(seconds: 10));
  } finally {
    p.state.removeListener(check);
  }
}

Future<void> main() async {
  final allNetworks = <LocalNetwork>[
    for (final i in await NetworkInterface.list(type: InternetAddressType.IPv4))
      for (final a in i.addresses)
        if (isLocalIPv4(a)) (interface: i.name, address: a, prefixLength: 24),
  ];
  allNetworks.sort((a, b) {
    final aLinkLocal = a.address.rawAddress[0] == 169;
    final bLinkLocal = b.address.rawAddress[0] == 169;
    if (aLinkLocal != bLinkLocal) return aLinkLocal ? 1 : -1;
    return 0;
  });
  final networks = allNetworks.take(1).toList();
  final noLan = networks.isEmpty
      ? 'no private IPv4 address on this host'
      : null;
  if (noLan != null && Platform.environment['CI'] == 'true') {
    // On CI the sockets must run: a silent skip would hide a broken runner.
    test('the host has a private IPv4 address', () => fail(noLan));
  }
  late Directory dir;
  late _Side alice, bob;
  var port = 47200;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('neartalk_pairing');
    alice = await _side(dir, 'alice');
    bob = await _side(dir, 'bob');
    port++;
  });
  tearDown(() => dir.delete(recursive: true));

  PairingContext context(
    _Side side, {
    String name = '',
    Duration sas = const Duration(seconds: 5),
  }) => PairingContext(
    identity: side.identity,
    contacts: side.contacts,
    displayName: name,
    networks: networks,
    timeouts: PairingTimeouts(
      qr: _timeouts.qr,
      hello: _timeouts.hello,
      sas: sas,
      commit: _timeouts.commit,
    ),
  );

  Future<(PairingHost, PairingGuest, String)> connect({
    String Function(String)? tamper,
    Duration sas = const Duration(seconds: 5),
  }) async {
    final host = PairingHost(
      context(alice, name: 'Alicia', sas: sas),
      port: port,
    );
    await host.start();
    final qr = (host.state.value as Inviting).qrText;
    final invite = parseInvite(tamper == null ? qr : tamper(qr));
    final guest = PairingGuest(
      context(bob, name: 'Bob'),
      (invite as Ok<PairingInvite>).value,
    );
    unawaited(guest.start());
    return (host, guest, qr);
  }

  test('both confirm the same SAS and end up paired', () async {
    final (host, guest, _) = await connect();
    final h = await _until<Verifying>(host);
    final g = await _until<Verifying>(guest);
    expect(h.sas, hasLength(15));
    expect(g.sas, h.sas);
    expect(h.peerName, 'Bob');
    expect(g.peerName, 'Alicia');
    host.confirm();
    expect(host.state.value, isA<AwaitingPeer>());
    guest.confirm();
    final pairedHost = await _until<Paired>(host);
    final pairedGuest = await _until<Paired>(guest);
    expect(pairedHost.contact.publicKey, bob.identity.publicKey);
    expect(pairedGuest.contact.publicKey, alice.identity.publicKey);
    for (final side in [alice, bob]) {
      final c = side.contacts.contacts.value.single;
      expect(c.status, PairingStatus.paired);
      expect(c.awaitingAck, isFalse);
      expect(c.policy.lockedScreen, LockedScreenOutput.notifyOnly);
    }
    expect(alice.contacts.contacts.value.single.alias, 'Bob');
  }, skip: noLan);

  test(
    'a QR with another secret gets silence; the right one still works',
    () async {
      final (host, wrong, _) = await connect(
        tamper: (qr) =>
            '${qr.substring(0, 80)}${qr[80] == 'A' ? 'B' : 'A'}${qr.substring(81)}',
      );
      expect((await _until<Failed>(wrong)).reason, PairingFailure.unreachable);
      expect(host.state.value, isA<Inviting>());
      final qr = (host.state.value as Inviting).qrText;
      final guest = PairingGuest(
        context(bob),
        (parseInvite(qr) as Ok<PairingInvite>).value,
      );
      unawaited(guest.start());
      await _until<Verifying>(host);
      guest.cancel();
      expect((await _until<Failed>(host)).reason, PairingFailure.peerCancelled);
    },
    skip: noLan,
  );

  test('a cancel on either side leaves no contact behind', () async {
    final (host, guest, _) = await connect();
    await _until<Verifying>(guest);
    host.confirm();
    guest.cancel();
    expect((await _until<Failed>(guest)).reason, PairingFailure.cancelled);
    expect((await _until<Failed>(host)).reason, PairingFailure.peerCancelled);
    expect(alice.contacts.contacts.value, isEmpty);
    expect(bob.contacts.contacts.value, isEmpty);
  }, skip: noLan);

  test('an unpaired blocked peer still cannot complete SAS (TD-021)', () async {
    await alice.contacts.save(
      Contact(
        publicKey: bob.identity.publicKey,
        deviceId: bob.identity.deviceId,
        alias: 'Bob',
        pairingHash: Uint8List(32),
        status: PairingStatus.paired,
        since: DateTime.now(),
        policy: const ContactPolicy(blocked: true),
      ),
    );
    await alice.contacts.markUnpaired(bob.identity.publicKey);
    final (host, guest, _) = await connect(sas: const Duration(seconds: 2));
    await _until<PeerBlocked>(host);
    await _until<Verifying>(guest);
    guest.confirm();
    expect((await _until<Failed>(guest)).reason, PairingFailure.timeout);
    expect(alice.contacts.contacts.value.single.policy.blocked, isTrue);
  }, skip: noLan);

  test('re-pairing a remotely unpaired contact keeps its policy', () async {
    await alice.contacts.save(
      Contact(
        publicKey: bob.identity.publicKey,
        deviceId: bob.identity.deviceId,
        alias: 'Viejo',
        pairingHash: Uint8List(32),
        status: PairingStatus.paired,
        since: DateTime.now(),
        policy: const ContactPolicy(favorite: true),
      ),
    );
    await alice.contacts.markUnpaired(bob.identity.publicKey);
    final (host, guest, _) = await connect();
    expect((await _until<Verifying>(host)).repairing, isTrue);
    await _until<Verifying>(guest);
    host.confirm();
    guest.confirm();
    await _until<Paired>(host);
    final c = alice.contacts.contacts.value.single;
    expect(c.policy.favorite, isTrue);
    expect(c.alias, 'Bob');
  }, skip: noLan);

  test(
    'another device using the QR after PAIR_HELLO aborts it (T-31)',
    () async {
      final (host, guest, qr) = await connect();
      await _until<Verifying>(host);
      // The same QR, photographed and scanned by a third device.
      final carol = await _side(dir, 'carol');
      final copy = (parseInvite(qr) as Ok<PairingInvite>).value;
      unawaited(PairingGuest(context(carol), copy).start());
      expect((await _until<Failed>(host)).reason, PairingFailure.otherDevice);
      expect(host.otherDeviceTried.value, isTrue);
      await _until<Failed>(guest);
    },
    skip: noLan,
  );

  for (final repairing in [false, true]) {
    test(
      'with 8 pending pairings saving fails (repairing: $repairing)',
      () async {
        for (var i = 0; i < ContactsRepository.maxPending; i++) {
          await alice.contacts.save(
            Contact(
              publicKey: Uint8List(32)..fillRange(0, 32, i + 2),
              deviceId: Uint8List(16)..[0] = i + 2,
              alias: '',
              pairingHash: Uint8List(32),
              status: PairingStatus.pending,
              since: DateTime.now(),
            ),
          );
        }
        if (repairing) {
          await alice.contacts.save(
            Contact(
              publicKey: bob.identity.publicKey,
              deviceId: bob.identity.deviceId,
              alias: 'Bob',
              pairingHash: Uint8List(32),
              status: PairingStatus.unpaired,
              since: DateTime.now(),
            ),
          );
        }
        final (host, guest, _) = await connect();
        await _until<Verifying>(host);
        await _until<Verifying>(guest);
        host.confirm();
        guest.confirm();
        expect(
          (await _until<Failed>(host)).reason,
          PairingFailure.tooManyPending,
        );
        expect(
          (await _until<Failed>(guest)).reason,
          PairingFailure.peerCancelled,
        );
        expect(
          bob.contacts.contacts.value,
          isEmpty,
          reason: 'pending forgotten',
        );
      },
      skip: noLan,
    );
  }

  test('hiding the app ends the QR visibly (§4.3)', () async {
    final host = PairingHost(context(alice), port: port);
    await host.start();
    final qr = (host.state.value as Inviting).qrText;
    host.hide();
    expect((host.state.value as Failed).reason, PairingFailure.expired);
    final guest = PairingGuest(
      context(bob),
      (parseInvite(qr) as Ok<PairingInvite>).value,
    );
    unawaited(guest.start());
    expect((await _until<Failed>(guest)).reason, PairingFailure.unreachable);
  }, skip: noLan);

  test('an abort while the other side saves leaves nothing behind', () async {
    // Both save slowly, so nobody has sent PAIR_COMMIT when the abort lands.
    alice.keystore.wrapDelay = const Duration(milliseconds: 300);
    bob.keystore.wrapDelay = const Duration(milliseconds: 500);
    final (host, guest, _) = await connect();
    await _until<Verifying>(host);
    await _until<Verifying>(guest);
    host.confirm();
    guest.confirm(); // both start saving their pending
    await Future<void>.delayed(const Duration(milliseconds: 100));
    host.cancel();
    expect((await _until<Failed>(guest)).reason, PairingFailure.peerCancelled);
    await Future<void>.delayed(const Duration(milliseconds: 1000));
    for (final (name, side) in [('alice', alice), ('bob', bob)]) {
      expect(side.contacts.contacts.value, isEmpty, reason: '$name memory');
      expect(await side.onDisk(), isEmpty, reason: '$name disk');
    }
  }, skip: noLan);

  test('an abort restores the record of a contact being re-paired', () async {
    await alice.contacts.save(
      Contact(
        publicKey: bob.identity.publicKey,
        deviceId: bob.identity.deviceId,
        alias: 'Viejo',
        pairingHash: Uint8List(32),
        status: PairingStatus.paired,
        since: DateTime.utc(2026),
        policy: const ContactPolicy(favorite: true),
      ),
    );
    bob.keystore.wrapDelay = const Duration(milliseconds: 500);
    final (host, guest, _) = await connect();
    await _until<Verifying>(host);
    await _until<Verifying>(guest);
    host.confirm();
    guest.confirm();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    guest.cancel(); // before his commit leaves
    expect((await _until<Failed>(host)).reason, PairingFailure.peerCancelled);
    final c = alice.contacts.contacts.value.single;
    expect(c.alias, 'Viejo');
    expect(c.awaitingAck, isFalse);
    expect(c.policy.favorite, isTrue);
    expect((await alice.onDisk()).single.alias, 'Viejo');
  }, skip: noLan);

  for (final revokedBy in ['block', 'early unpair', 'unpair']) {
    test(
      'an aborted re-pairing keeps a $revokedBy made meanwhile (TD-026)',
      () async {
        await alice.contacts.save(
          Contact(
            publicKey: bob.identity.publicKey,
            deviceId: bob.identity.deviceId,
            alias: 'Viejo',
            pairingHash: Uint8List(32),
            status: PairingStatus.paired,
            since: DateTime.utc(2026),
          ),
        );
        bob.keystore.wrapDelay = const Duration(milliseconds: 500);
        final (host, guest, _) = await connect();
        await _until<Verifying>(host);
        await _until<Verifying>(guest);
        // While Alice compares the code, she blocks Bob, or he unpairs her.
        if (revokedBy == 'block') {
          await alice.contacts.setBlocked(bob.identity.publicKey, true);
        }
        if (revokedBy == 'early unpair') {
          await alice.contacts.markUnpaired(bob.identity.publicKey);
        }
        host.confirm();
        guest.confirm();
        await Future<void>.delayed(const Duration(milliseconds: 100));
        if (revokedBy == 'unpair') {
          await alice.contacts.markUnpaired(bob.identity.publicKey);
        }
        guest.cancel(); // before his commit leaves
        expect(
          (await _until<Failed>(host)).reason,
          PairingFailure.peerCancelled,
        );
        for (final c in [
          alice.contacts.contacts.value.single,
          (await alice.onDisk()).single,
        ]) {
          if (revokedBy == 'block') {
            expect(c.policy.blocked, isTrue);
            expect(c.alias, 'Viejo', reason: 'the old pairing is back');
          } else {
            expect(c.status, PairingStatus.unpaired);
          }
        }
      },
      skip: noLan,
    );
  }

  test('a failed save aborts and shows no contact (T-38)', () async {
    final (host, guest, _) = await connect();
    await _until<Verifying>(host);
    await _until<Verifying>(guest);
    alice.keystore.broken = true; // alice cannot persist her pending
    host.confirm();
    guest.confirm();
    expect((await _until<Failed>(host)).reason, PairingFailure.storage);
    expect((await _until<Failed>(guest)).reason, PairingFailure.peerCancelled);
    expect(alice.contacts.contacts.value, isEmpty);
    expect(bob.contacts.contacts.value, isEmpty);
    expect(await bob.onDisk(), isEmpty);
  }, skip: noLan);

  test('cancelling while connecting leaves the host alone', () async {
    final (host, guest, _) = await connect();
    guest.cancel(); // the guest is still connecting
    expect(guest.state.value, isA<Failed>());
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    expect(host.state.value, isA<Inviting>(), reason: 'no ghost SAS');
    expect(host.otherDeviceTried.value, isFalse);
    host.cancel();
  }, skip: noLan);

  test('a device_id of another contact is refused (§4.5)', () async {
    await alice.contacts.save(
      Contact(
        publicKey: Uint8List(32)..fillRange(0, 32, 9),
        deviceId: bob.identity.deviceId, // the same device_id, another key
        alias: 'Otro',
        pairingHash: Uint8List(32),
        status: PairingStatus.paired,
        since: DateTime.utc(2026),
      ),
    );
    final (host, guest, _) = await connect();
    expect(
      (await _until<Failed>(host)).reason,
      PairingFailure.deviceIdCollision,
    );
    expect((await _until<Failed>(guest)).reason, PairingFailure.peerCancelled);
    expect(alice.contacts.contacts.value.single.alias, 'Otro');
  }, skip: noLan);

  test('a third silent connection from one address is refused', () async {
    final host = PairingHost(context(alice), port: port);
    await host.start();
    final address = networks.first.address;
    final closed = <int>[];
    final sockets = <Socket>[];
    for (var i = 0; i < 3; i++) {
      final socket = await Socket.connect(address, port);
      sockets.add(socket);
      socket.listen((_) {}, onDone: () => closed.add(i), onError: (_) {});
    }
    await Future<void>.delayed(const Duration(milliseconds: 400));
    expect(closed, [2], reason: 'only the third, at once');
    host.cancel();
    for (final socket in sockets) {
      socket.destroy();
    }
  }, skip: noLan);

  test('the QR expires', () async {
    final host = PairingHost(
      PairingContext(
        identity: alice.identity,
        contacts: alice.contacts,
        displayName: '',
        networks: networks,
        timeouts: const PairingTimeouts(qr: Duration(milliseconds: 300)),
      ),
      port: port,
    );
    await host.start();
    expect((await _until<Failed>(host)).reason, PairingFailure.expired);
  }, skip: noLan);
}
