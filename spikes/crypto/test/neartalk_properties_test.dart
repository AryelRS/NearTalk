// SPDX-License-Identifier: GPL-3.0-or-later
// Properties NearTalk relies on (ADR-0006), with fresh random keys.

import 'dart:typed_data';

import 'package:crypto_spike/noise.dart';
import 'package:crypto_spike/primitives.dart';
import 'package:crypto_spike/replay_window.dart';
import 'package:test/test.dart';

(Handshake, Handshake) _kk(KeyPair a, KeyPair b, {Uint8List? respKnowsAs}) => (
  Handshake(pattern: Pattern.kk, initiator: true, s: a, rs: b.publicKey),
  Handshake(
    pattern: Pattern.kk,
    initiator: false,
    s: b,
    rs: respKnowsAs ?? a.publicKey,
  ),
);

void _complete(Handshake init, Handshake resp) {
  resp.readMessage(init.writeMessage(const []));
  init.readMessage(resp.writeMessage(const []));
}

void main() {
  sodiumInit();
  final alice = KeyPair.generate(),
      bob = KeyPair.generate(),
      mallory = KeyPair.generate();

  group('pairing (IKpsk1, QR secret as PSK)', () {
    final qrSecret = randomBytes(32);

    test(
      'inviter learns the joiner key; both share the handshake hash (SAS source)',
      () {
        final joiner = Handshake(
          pattern: Pattern.ikPsk1,
          initiator: true,
          s: alice,
          rs: bob.publicKey,
          psk: qrSecret,
        );
        final inviter = Handshake(
          pattern: Pattern.ikPsk1,
          initiator: false,
          s: bob,
          psk: qrSecret,
        );
        _complete(joiner, inviter);
        expect(inviter.remoteStatic, alice.publicKey);
        expect(joiner.handshakeHash, inviter.handshakeHash);
      },
    );

    test('a joiner without the QR secret cannot complete pairing', () {
      final joiner = Handshake(
        pattern: Pattern.ikPsk1,
        initiator: true,
        s: mallory,
        rs: bob.publicKey,
        psk: randomBytes(32),
      );
      final inviter = Handshake(
        pattern: Pattern.ikPsk1,
        initiator: false,
        s: bob,
        psk: qrSecret,
      );
      // The inviter rejects message 1 and never answers (no oracle, review M-03).
      expect(
        () => inviter.readMessage(joiner.writeMessage(const [])),
        throwsA(isA<NoiseFailure>()),
      );
    });
  });

  group('sessions between paired peers (KK)', () {
    test('complete and exchange data both ways', () {
      final (a, b) = _kk(alice, bob);
      _complete(a, b);
      expect(
        b.receive!.decryptWithAd(
          const [],
          a.send!.encryptWithAd(const [], [1, 2, 3]),
        ),
        [1, 2, 3],
      );
      expect(
        a.receive!.decryptWithAd(
          const [],
          b.send!.encryptWithAd(const [], [4]),
        ),
        [4],
      );
    });

    test(
      'fail closed when the responder does not have the initiator as contact',
      () {
        final (a, b) = _kk(alice, bob, respKnowsAs: mallory.publicKey);
        expect(
          () => b.readMessage(a.writeMessage(const [])),
          throwsA(isA<NoiseFailure>()),
        );
      },
    );

    test('an impostor without the private key cannot open a session', () {
      // Mallory claims to be Alice: Bob expects Alice's key, Mallory lacks her private key.
      final fake = Handshake(
        pattern: Pattern.kk,
        initiator: true,
        s: mallory,
        rs: bob.publicKey,
      );
      final b = Handshake(
        pattern: Pattern.kk,
        initiator: false,
        s: bob,
        rs: alice.publicKey,
      );
      expect(
        () => b.readMessage(fake.writeMessage(const [])),
        throwsA(isA<NoiseFailure>()),
      );
    });
  });

  group('UDP transport: explicit nonces + anti-replay', () {
    late CipherState tx, rx;
    setUp(() {
      final (a, b) = _kk(alice, bob);
      _complete(a, b);
      tx = a.send!;
      rx = b.receive!;
    });

    test('accepts reordered packets, rejects replays and tampering', () {
      final window = ReplayWindow();
      final packets = {
        for (var n = 0; n < 5; n++) n: tx.encryptAt(n, const [], [n]),
      };
      Uint8List? deliver(int n, Uint8List ct) {
        if (!window.accepts(n)) return null;
        final plain = rx.decryptAt(n, const [], ct);
        if (plain != null) window.mark(n);
        return plain;
      }

      for (final n in [0, 2, 1, 4, 3]) {
        expect(deliver(n, packets[n]!), [n]);
      }
      expect(deliver(2, packets[2]!), isNull, reason: 'replay');
      final tampered = Uint8List.fromList(tx.encryptAt(5, const [], [5]))
        ..[0] ^= 1;
      expect(deliver(5, tampered), isNull, reason: 'tampered');
      expect(
        window.accepts(5),
        isTrue,
        reason: 'forged packet must not consume the nonce',
      );
      expect(
        rx.decryptAt(6, const [], tx.encryptAt(5, const [], [5])),
        isNull,
        reason: 'wrong nonce',
      );
    });
  });

  test('X25519 rejects low-order public keys (fail closed)', () {
    final sk = randomBytes(32);
    for (final point in [Uint8List(32), Uint8List(32)..[0] = 1]) {
      expect(() => x25519(sk, point), throwsStateError);
    }
  });

  group('ReplayWindow', () {
    test(
      'rejects nonces at or above the cap without hanging (review M-04)',
      () {
        final w = ReplayWindow();
        expect(w.accepts(0x7FFFFFFFFFFFFFFF), isFalse);
        expect(w.accepts(ReplayWindow.maxNonce), isFalse);
        w.mark(ReplayWindow.maxNonce - 1);
        expect(w.accepts(ReplayWindow.maxNonce - 1), isFalse);
      },
    );

    test('window edges', () {
      final w = ReplayWindow(8)..mark(10);
      expect(w.accepts(10), isFalse);
      expect(w.accepts(3), isTrue, reason: 'inside window, unseen');
      expect(w.accepts(2), isFalse, reason: 'too old');
      w.mark(100);
      expect(w.accepts(93), isTrue);
      expect(w.accepts(92), isFalse);
      expect(w.accepts(-1), isFalse);
    });
  });
}
