// SPDX-License-Identifier: GPL-3.0-or-later
// libsodium on the device's CPU gives the same bytes as on the host: the
// session handshake of test/fixtures/protocol/v1/handshake.json, embedded
// here because a device cannot read the host's fixtures.
// Run: flutter test integration_test/crypto_test.dart
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:neartalk/core/crypto/channel.dart';
import 'package:neartalk/core/crypto/noise.dart';
import 'package:neartalk/core/crypto/sodium.dart';

SecretKey _filled(int byte) =>
    SecretKey.take(Uint8List(32)..fillRange(0, 32, byte));

Uint8List _hex(String s) => Uint8List.fromList([
  for (var i = 0; i < s.length; i += 2)
    int.parse(s.substring(i, i + 2), radix: 16),
]);

String _toHex(List<int> b) =>
    b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('session vector (handshake.json session_kk)', (tester) async {
    final prologue = _hex('4e65617254616c6b0102');
    final a = _filled(0x31), b = _filled(0x32);
    final i = Handshake.kk(
      initiator: true,
      prologue: prologue,
      localStatic: a,
      remoteStatic: x25519PublicKey(b),
    )..debugUseEphemeral(_filled(0x41));
    final r = Handshake.kk(
      initiator: false,
      prologue: prologue,
      localStatic: b,
      remoteStatic: x25519PublicKey(a),
    )..debugUseEphemeral(_filled(0x42));

    final m1 = i.writeMessage();
    expect(
      _toHex([1, 0x03, ...m1]),
      '01037a1a4e709bf085ac494aba0469b9b1eda0ab1f78b16aabb79ffeda90623e8522'
      'c76162a3cefd773af4dd4e672b478c41',
    );
    r.readMessage(m1);
    i.readMessage(r.writeMessage());
    final result = r.finish();
    expect(
      _toHex(result.handshakeHash),
      'c2e795944452172a8004cfcd77515ec0e4eb1b10ca967022e497f1e88e638ca6',
    );
    final keys = deriveChannelKeys(result, media: true);
    expect(
      _toHex(keys.mediaI2R!.copyBytes()),
      '6ca68b39b114a29ab6026b7e46a95e255d15693c662ebe997d1e25c5b89baaff',
    );
    expect(
      _toHex(FrameSealer(keys.controlR2I).seal([1, 0x10], [0x01, 0])),
      '01100000000000000000f22edf2fb24021aca48491da3234d4272b14',
    );
    expect(
      safetyNumber(
        _hex(
          'ec29686cf41dd7f1d4f691c4d8a353e7ae8f0baae3bd90c9ada8212179af9937',
        ),
      ),
      '778865027482537',
    );
  });

  testWidgets('cost of a KK handshake with key derivation', (tester) async {
    final a = SecretKey.random(), b = SecretKey.random();
    final pa = x25519PublicKey(a), pb = x25519PublicKey(b);
    const rounds = 50;
    final watch = Stopwatch()..start();
    for (var n = 0; n < rounds; n++) {
      final i = Handshake.kk(
        initiator: true,
        prologue: const [],
        localStatic: a,
        remoteStatic: pb,
      );
      final r = Handshake.kk(
        initiator: false,
        prologue: const [],
        localStatic: b,
        remoteStatic: pa,
      );
      r.readMessage(i.writeMessage());
      i.readMessage(r.writeMessage());
      for (final hs in [i, r]) {
        final keys = deriveChannelKeys(hs.finish(), media: true);
        keys.controlI2R.destroy();
        keys.controlR2I.destroy();
        keys.mediaI2R!.destroy();
      }
    }
    final ms = watch.elapsedMicroseconds / rounds / 1000;
    debugPrint('NTCRYPTO kk_both_sides_ms=${ms.toStringAsFixed(2)}');
    expect(ms, lessThan(50), reason: 'ADR-0006 budget');
  });
}
