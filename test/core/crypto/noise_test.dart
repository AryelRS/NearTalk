// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/core/crypto/channel.dart';
import 'package:neartalk/core/crypto/noise.dart';
import 'package:neartalk/core/crypto/sodium.dart';

import '../fixtures.dart';

const _sessionPrologue = [0x4e, 0x65, 0x61, 0x72, 0x54, 0x61, 0x6c, 0x6b, 1, 2];

/// A KK pair with fresh keys, for property tests.
(Handshake, Handshake, Uint8List, Uint8List) _kkPair({
  List<int> prologueI = _sessionPrologue,
  List<int> prologueR = _sessionPrologue,
}) {
  final a = SecretKey.random(), b = SecretKey.random();
  final pa = x25519PublicKey(a), pb = x25519PublicKey(b);
  return (
    Handshake.kk(
      initiator: true,
      prologue: prologueI,
      localStatic: a,
      remoteStatic: pb,
    ),
    Handshake.kk(
      initiator: false,
      prologue: prologueR,
      localStatic: b,
      remoteStatic: pa,
    ),
    pa,
    pb,
  );
}

void main() {
  group('official Noise vectors (cacophony)', () {
    for (final v in fixture('noise_reference')['vectors'] as List) {
      final vector = v as Map<String, dynamic>;
      test(vector['protocol_name'] as String, () {
        final kk = (vector['protocol_name'] as String).contains('_KK_');
        final prologue = hex(vector['init_prologue']);
        final Handshake i, r;
        if (kk) {
          i = Handshake.kk(
            initiator: true,
            prologue: prologue,
            localStatic: secret(vector['init_static']),
            remoteStatic: hex(vector['init_remote_static']),
          );
          r = Handshake.kk(
            initiator: false,
            prologue: prologue,
            localStatic: secret(vector['resp_static']),
            remoteStatic: hex(vector['resp_remote_static']),
          );
        } else {
          final psk = (vector['init_psks'] as List).single;
          i = Handshake.pairingInvitee(
            prologue: prologue,
            localStatic: secret(vector['init_static']),
            inviterStatic: hex(vector['init_remote_static']),
            psk: secret(psk),
          );
          r = Handshake.pairingInviter(
            prologue: prologue,
            localStatic: secret(vector['resp_static']),
            psk: secret(psk),
          );
        }
        i.debugUseEphemeral(secret(vector['init_ephemeral']));
        r.debugUseEphemeral(secret(vector['resp_ephemeral']));
        final messages = [
          for (final m in vector['messages'] as List) m as Map<String, dynamic>,
        ];

        final m1 = i.writeMessage(hex(messages[0]['payload']));
        expect(toHex(m1), messages[0]['ciphertext']);
        expect(toHex(r.readMessage(m1)), messages[0]['payload']);
        final m2 = r.writeMessage(hex(messages[1]['payload']));
        expect(toHex(m2), messages[1]['ciphertext']);
        expect(toHex(i.readMessage(m2)), messages[1]['payload']);

        final fi = i.finish(), fr = r.finish();
        expect(toHex(fi.handshakeHash), vector['handshake_hash']);
        expect(fr.handshakeHash, fi.handshakeHash);
        for (final (n, m) in messages.skip(2).indexed) {
          final key = n.isEven
              ? fi.initiatorToResponder
              : fi.responderToInitiator;
          expect(
            toHex(aeadSeal(key, n ~/ 2, const [], hex(m['payload']))),
            m['ciphertext'],
          );
        }
      });
    }
  });

  group('NearTalk handshakes (handshake.json)', () {
    final vectors = fixture('handshake');

    test('session: Noise_KK between contacts', () {
      final v = vectors['session_kk'] as Map<String, dynamic>;
      final a = secret(v['initiator_static']),
          b = secret(v['responder_static']);
      final i = Handshake.kk(
        initiator: true,
        prologue: hex(v['prologue']),
        localStatic: a,
        remoteStatic: x25519PublicKey(b),
      )..debugUseEphemeral(secret(v['initiator_ephemeral']));
      final r = Handshake.kk(
        initiator: false,
        prologue: hex(v['prologue']),
        localStatic: b,
        remoteStatic: x25519PublicKey(a),
      )..debugUseEphemeral(secret(v['responder_ephemeral']));

      final m1 = i.writeMessage();
      // Frame = version, kind, Noise message (protocol v1 §6.1).
      expect(toHex([1, 0x03, ...m1]), toHex(unframe(v['hs_session_1_tcp'])));
      r.readMessage(m1);
      final m2 = r.writeMessage();
      expect(toHex([1, 0x04, ...m2]), toHex(unframe(v['hs_session_2_tcp'])));
      i.readMessage(m2);

      final result = r.finish();
      expect(toHex(result.handshakeHash), v['handshake_hash']);
      expect(secretHex(result.initiatorToResponder), v['k_i2r']);
      expect(secretHex(result.responderToInitiator), v['k_r2i']);
      final keys = deriveChannelKeys(result, media: true);
      expect(secretHex(keys.controlI2R), v['k_control_i2r']);
      expect(secretHex(keys.controlR2I), v['k_control_r2i']);
      expect(secretHex(keys.mediaI2R!), v['k_media_i2r']);
      expect(result.initiatorToResponder.isDestroyed, isTrue);

      final status = FrameSealer(keys.controlR2I).seal([1, 0x10], [0x01, 0]);
      expect(toHex(status), toHex(unframe(v['first_status_tcp'])));
    });

    test('pairing: Noise_IKpsk1, SAS and the first PAIR_HELLO', () {
      final v = vectors['pairing_ikpsk1'] as Map<String, dynamic>;
      final invitee = secret(v['invitee_static']);
      final inviter = secret(v['inviter_static']);
      final i = Handshake.pairingInvitee(
        prologue: hex(v['prologue']),
        localStatic: invitee,
        inviterStatic: x25519PublicKey(inviter),
        psk: secret(v['psk']),
      )..debugUseEphemeral(secret(v['invitee_ephemeral']));
      final r = Handshake.pairingInviter(
        prologue: hex(v['prologue']),
        localStatic: inviter,
        psk: secret(v['psk']),
      )..debugUseEphemeral(secret(v['inviter_ephemeral']));

      final m1 = i.writeMessage();
      expect(toHex([1, 0x01, ...m1]), toHex(unframe(v['hs_pair_1_tcp'])));
      r.readMessage(m1);
      final m2 = r.writeMessage();
      expect(toHex([1, 0x02, ...m2]), toHex(unframe(v['hs_pair_2_tcp'])));
      i.readMessage(m2);

      final result = r.finish();
      expect(result.remoteStatic, x25519PublicKey(invitee));
      expect(toHex(result.handshakeHash), v['handshake_hash']);
      final sas = v['sas'] as Map<String, dynamic>;
      expect(safetyNumber(result.handshakeHash), sas['digits']);
      final keys = deriveChannelKeys(i.finish(), media: false);
      expect(keys.mediaI2R, isNull);
      expect(secretHex(keys.controlI2R), v['k_control_i2r']);
      final hello = unframe(v['first_pair_hello_tcp']);
      final opened = ControlOpener(keys.controlI2R).open(hello, 10);
      expect(opened, isNotNull);
      expect(opened![0], 0x20);
    });

    test('rejected message 1: wrong psk and a stranger fail closed', () {
      final rejected = vectors['rejected_message_1'] as List;
      final pairing = vectors['pairing_ikpsk1'] as Map<String, dynamic>;
      final session = vectors['session_kk'] as Map<String, dynamic>;

      final badPair = (rejected[0] as Map)['hs_pair_1_tcp'];
      final inviter = Handshake.pairingInviter(
        prologue: hex(pairing['prologue']),
        localStatic: secret(pairing['inviter_static']),
        psk: secret(pairing['psk']),
      );
      expect(
        () => inviter.readMessage(unframe(badPair).sublist(2)),
        throwsA(isA<CryptoFailure>()),
      );

      final stranger = (rejected[1] as Map)['hs_session_1_tcp'];
      final responder = Handshake.kk(
        initiator: false,
        prologue: hex(session['prologue']),
        localStatic: secret(session['responder_static']),
        remoteStatic: x25519PublicKey(secret(session['initiator_static'])),
      );
      expect(
        () => responder.readMessage(unframe(stranger).sublist(2)),
        throwsA(isA<CryptoFailure>()),
      );
    });

    test('SAS vectors (keys.json)', () {
      for (final s in fixture('keys')['sas'] as List) {
        final sas = s as Map<String, dynamic>;
        expect(safetyNumber(hex(sas['h'])), sas['digits']);
      }
    });
  });

  group('fails closed (ADR-0006 B-02, B-07)', () {
    test('a KK pair agrees on h and keys', () {
      final (i, r, _, _) = _kkPair();
      r.readMessage(i.writeMessage());
      i.readMessage(r.writeMessage());
      final fi = i.finish(), fr = r.finish();
      expect(fi.handshakeHash, fr.handshakeHash);
      expect(
        secretHex(fi.initiatorToResponder),
        secretHex(fr.initiatorToResponder),
      );
    });

    test('a different prologue fails on message 1', () {
      final (i, r, _, _) = _kkPair(prologueR: [..._sessionPrologue, 0]);
      expect(
        () => r.readMessage(i.writeMessage()),
        throwsA(isA<CryptoFailure>()),
      );
    });

    test('truncated, extended and oversized messages fail', () {
      for (final mutate in <List<int> Function(Uint8List)>[
        (m) => m.sublist(0, m.length - 1),
        (m) => m.sublist(0, 31),
        (m) => [...m, 0],
        (m) => Uint8List(maxNoiseMessage + 1),
      ]) {
        final (i, r, _, _) = _kkPair();
        expect(
          () => r.readMessage(mutate(i.writeMessage())),
          throwsA(isA<CryptoFailure>()),
        );
      }
    });

    test('a failed handshake stays failed and wipes its state', () {
      final (i, r, _, _) = _kkPair();
      final m1 = i.writeMessage();
      final bad = Uint8List.fromList(m1)..[40] ^= 1;
      expect(() => r.readMessage(bad), throwsA(isA<CryptoFailure>()));
      expect(() => r.readMessage(m1), throwsA(isA<CryptoFailure>()));
      expect(r.writeMessage, throwsA(isA<CryptoFailure>()));
      expect(r.finish, throwsStateError);
    });

    test('low-order ephemeral keys are rejected', () {
      for (final lowOrder in [Uint8List(32), Uint8List(32)..[0] = 1]) {
        final (i, r, _, _) = _kkPair();
        final m1 = i.writeMessage()..setAll(0, lowOrder);
        expect(() => r.readMessage(m1), throwsA(isA<CryptoFailure>()));
      }
    });

    test('a low-order static from a QR fails before sending', () {
      final i = Handshake.pairingInvitee(
        prologue: const [],
        localStatic: SecretKey.random(),
        inviterStatic: Uint8List(32),
        psk: SecretKey.random(),
      );
      expect(i.writeMessage, throwsA(isA<CryptoFailure>()));
    });

    test('the inviter without the QR secret never answers', () {
      final inviter = SecretKey.random();
      final i = Handshake.pairingInvitee(
        prologue: const [7],
        localStatic: SecretKey.random(),
        inviterStatic: x25519PublicKey(inviter),
        psk: SecretKey.random(),
      );
      final r = Handshake.pairingInviter(
        prologue: const [7],
        localStatic: inviter,
        psk: SecretKey.random(),
      );
      expect(
        () => r.readMessage(i.writeMessage()),
        throwsA(isA<CryptoFailure>()),
      );
    });

    test('reads out of order fail closed; writes out of turn are bugs', () {
      final (i, _, _, _) = _kkPair();
      expect(() => i.readMessage(Uint8List(48)), throwsA(isA<CryptoFailure>()));
      expect(i.writeMessage, throwsA(isA<CryptoFailure>()), reason: 'failed');

      final (i2, r2, _, _) = _kkPair();
      expect(r2.writeMessage, throwsStateError);
      expect(
        () => r2.readMessage(i2.writeMessage()),
        throwsA(isA<CryptoFailure>()),
        reason: 'a bug also leaves it failed',
      );

      final (i3, r3, _, _) = _kkPair();
      final m1 = i3.writeMessage();
      r3.readMessage(m1);
      expect(() => r3.readMessage(m1), throwsA(isA<CryptoFailure>()));
    });

    test('finish wipes the ephemeral key; nothing is read after it', () {
      final (i, r, _, _) = _kkPair();
      final e = SecretKey.random();
      i.debugUseEphemeral(e);
      expect(() => i.debugUseEphemeral(SecretKey.random()), throwsStateError);
      final m1 = i.writeMessage();
      r.readMessage(m1);
      i.readMessage(r.writeMessage());
      i.finish();
      expect(e.isDestroyed, isTrue);
      expect(i.writeMessage, throwsStateError);
      expect(() => i.readMessage(m1), throwsA(isA<CryptoFailure>()));
    });

    test('abandon after the last message leaves nothing to finish', () {
      final (i, r, _, _) = _kkPair();
      r.readMessage(i.writeMessage());
      i.readMessage(r.writeMessage());
      expect(i.isComplete, isTrue);
      i.abandon();
      expect(i.finish, throwsStateError);
    });

    test('a tampered message 2 fails, in KK and in IKpsk1', () {
      final (i, r, _, _) = _kkPair();
      r.readMessage(i.writeMessage());
      final m2 = r.writeMessage()..[40] ^= 1;
      expect(() => i.readMessage(m2), throwsA(isA<CryptoFailure>()));

      final inviter = SecretKey.random(), psk = SecretKey.random();
      final invitee = Handshake.pairingInvitee(
        prologue: const [7],
        localStatic: SecretKey.random(),
        inviterStatic: x25519PublicKey(inviter),
        psk: psk,
      );
      final host = Handshake.pairingInviter(
        prologue: const [7],
        localStatic: inviter,
        psk: psk,
      );
      host.readMessage(invitee.writeMessage());
      final p2 = host.writeMessage()..[10] ^= 1;
      expect(() => invitee.readMessage(p2), throwsA(isA<CryptoFailure>()));
    });

    test('pairing with another prologue (QR) fails (C5)', () {
      final inviter = SecretKey.random(), psk = SecretKey.random();
      final invitee = Handshake.pairingInvitee(
        prologue: const [1],
        localStatic: SecretKey.random(),
        inviterStatic: x25519PublicKey(inviter),
        psk: psk,
      );
      final host = Handshake.pairingInviter(
        prologue: const [2],
        localStatic: inviter,
        psk: psk,
      );
      expect(
        () => host.readMessage(invitee.writeMessage()),
        throwsA(isA<CryptoFailure>()),
      );
    });

    test('a static key of the wrong length is a bug', () {
      expect(
        () => Handshake.kk(
          initiator: true,
          prologue: const [],
          localStatic: SecretKey.random(),
          remoteStatic: Uint8List(31),
        ),
        throwsArgumentError,
      );
    });
  });
}
