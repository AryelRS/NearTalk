// SPDX-License-Identifier: GPL-3.0-or-later
// F0.5 spike: cost of a KK handshake and of protecting one voice frame.

import 'dart:typed_data';

import 'noise.dart';

/// Average milliseconds per complete KK handshake (both sides) and per
/// 80-byte frame encrypted and decrypted with an explicit nonce.
Map<String, double> benchmark({int handshakes = 500, int frames = 50000}) {
  final a = KeyPair.generate(), b = KeyPair.generate();

  late CipherState tx, rx;
  final hs = Stopwatch()..start();
  for (var i = 0; i < handshakes; i++) {
    final init = Handshake(
      pattern: Pattern.kk,
      initiator: true,
      s: a,
      rs: b.publicKey,
    );
    final resp = Handshake(
      pattern: Pattern.kk,
      initiator: false,
      s: b,
      rs: a.publicKey,
    );
    resp.readMessage(init.writeMessage(const []));
    init.readMessage(resp.writeMessage(const []));
    tx = init.send!;
    rx = resp.receive!;
  }
  hs.stop();

  final frame = Uint8List(80); // ~20 ms of Opus at 24-32 kbit/s
  final fr = Stopwatch()..start();
  for (var n = 0; n < frames; n++) {
    rx.decryptAt(n, const [], tx.encryptAt(n, const [], frame));
  }
  fr.stop();

  return {
    'kk_handshake_ms': hs.elapsedMicroseconds / handshakes / 1000,
    'frame_encrypt_decrypt_ms': fr.elapsedMicroseconds / frames / 1000,
  };
}
