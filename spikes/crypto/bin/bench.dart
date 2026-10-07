// SPDX-License-Identifier: GPL-3.0-or-later
// F0.5 spike: cost of a KK handshake and of protecting one voice frame.
//   TMPDIR=<same filesystem, no spaces> dart run bin/bench.dart

import 'dart:typed_data';

import 'package:crypto_spike/noise.dart';
import 'package:crypto_spike/primitives.dart';

void main() {
  sodiumInit();
  final a = KeyPair.generate(), b = KeyPair.generate();

  const handshakes = 500;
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

  const frames = 50000;
  final frame = Uint8List(80); // ~20 ms of Opus at 24-32 kbit/s
  final fr = Stopwatch()..start();
  for (var n = 0; n < frames; n++) {
    rx.decryptAt(n, const [], tx.encryptAt(n, const [], frame));
  }
  fr.stop();

  print(
    'KK handshake (both sides): ${(hs.elapsedMicroseconds / handshakes / 1000).toStringAsFixed(3)} ms',
  );
  print(
    '80-byte frame encrypt+decrypt: ${(fr.elapsedMicroseconds / frames / 1000).toStringAsFixed(4)} ms',
  );
}
