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
  hello: Duration(seconds: 2),
  sas: Duration(seconds: 2),
  commit: Duration(seconds: 2),
);

final class _Side {
  _Side(this.identity, this.contacts);
  final Identity identity;
  final ContactsRepository contacts;
}

Future<_Side> _side(Directory dir, String name) async {
  final store = SecureStore(Directory('${dir.path}/$name'), FakeKeystore());
  final identity =
      (await IdentityRepository(store).loadOrCreate() as Ok<Identity>).value;
  final contacts = ContactsRepository(store);
  await contacts.load();
  return _Side(identity, contacts);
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
  final networks = <LocalNetwork>[
    for (final i in await NetworkInterface.list(type: InternetAddressType.IPv4))
      for (final a in i.addresses)
        if (isLocalIPv4(a)) (interface: i.name, address: a, prefixLength: 24),
  ].take(1).toList();
  final noLan = networks.isEmpty
      ? 'no private IPv4 address on this host'
      : null;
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

  PairingContext context(_Side side, {String name = ''}) => PairingContext(
    identity: side.identity,
    contacts: side.contacts,
    displayName: name,
    networks: networks,
    timeouts: _timeouts,
  );

  Future<(PairingHost, PairingGuest, String)> connect({
    String Function(String)? tamper,
  }) async {
    final host = PairingHost(context(alice, name: 'Alicia'), port: port);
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

  test('a blocked peer sees a SAS that never completes (DP-015)', () async {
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
    final (host, guest, _) = await connect();
    await _until<PeerBlocked>(host);
    await _until<Verifying>(guest);
    guest.confirm();
    expect((await _until<Failed>(guest)).reason, PairingFailure.timeout);
    expect(alice.contacts.contacts.value.single.policy.blocked, isTrue);
  }, skip: noLan);

  test('re-pairing a contact keeps its policy', () async {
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
    final (host, guest, _) = await connect();
    expect((await _until<Verifying>(host)).repairing, isTrue);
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

  test('with 8 pending pairings a new one fails before saving', () async {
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
    final (host, guest, _) = await connect();
    await _until<Verifying>(host);
    host.confirm();
    guest.confirm();
    expect((await _until<Failed>(host)).reason, PairingFailure.tooManyPending);
    expect((await _until<Failed>(guest)).reason, PairingFailure.peerCancelled);
    expect(bob.contacts.contacts.value, isEmpty, reason: 'pending forgotten');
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
