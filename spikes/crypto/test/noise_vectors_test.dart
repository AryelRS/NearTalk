// SPDX-License-Identifier: GPL-3.0-or-later
// Official Noise test vectors (cacophony, public domain) for every pattern the
// spike implements: byte-exact ciphertexts and handshake hashes.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto_spike/noise.dart';
import 'package:crypto_spike/primitives.dart';
import 'package:test/test.dart';

Uint8List _hex(String s) => Uint8List.fromList([
  for (var i = 0; i < s.length; i += 2)
    int.parse(s.substring(i, i + 2), radix: 16),
]);
String _toHex(List<int> b) =>
    b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

void main() {
  sodiumInit();
  final data =
      jsonDecode(File('test/fixtures/noise_vectors.json').readAsStringSync())
          as Map;
  final vectors = (data['vectors'] as List).cast<Map<String, dynamic>>();

  test('fixture covers all implemented patterns', () {
    expect(
      vectors.map((v) => v['protocol_name']),
      unorderedEquals(Pattern.values.map(protocolName)),
    );
  });

  for (final v in vectors) {
    test(v['protocol_name'], () {
      final pattern = Pattern.values.firstWhere(
        (p) => protocolName(p) == v['protocol_name'],
      );
      KeyPair? key(String field) =>
          v[field] == null ? null : KeyPair(_hex(v[field] as String));
      Uint8List? pub(String field) =>
          v[field] == null ? null : _hex(v[field] as String);
      Uint8List? psk(String field) =>
          v[field] == null ? null : _hex((v[field] as List).single as String);

      final init = Handshake(
        pattern: pattern,
        initiator: true,
        prologue: _hex(v['init_prologue'] as String),
        s: key('init_static'),
        rs: pub('init_remote_static'),
        psk: psk('init_psks'),
        ephemeral: key('init_ephemeral'),
      );
      final resp = Handshake(
        pattern: pattern,
        initiator: false,
        prologue: _hex(v['resp_prologue'] as String),
        s: key('resp_static'),
        rs: pub('resp_remote_static'),
        psk: psk('resp_psks'),
        ephemeral: key('resp_ephemeral'),
      );

      final messages = (v['messages'] as List).cast<Map<String, dynamic>>();
      for (var i = 0; i < messages.length; i++) {
        final payload = _hex(messages[i]['payload'] as String);
        final expected = messages[i]['ciphertext'] as String;
        final (sender, receiver) = i.isEven ? (init, resp) : (resp, init);
        if (!sender.isComplete) {
          final ct = sender.writeMessage(payload);
          expect(_toHex(ct), expected, reason: 'handshake message $i');
          expect(receiver.readMessage(ct), payload);
        } else {
          final ct = sender.send!.encryptWithAd(const [], payload);
          expect(_toHex(ct), expected, reason: 'transport message $i');
          expect(receiver.receive!.decryptWithAd(const [], ct), payload);
        }
      }
      expect(_toHex(init.handshakeHash), v['handshake_hash']);
      expect(_toHex(resp.handshakeHash), v['handshake_hash']);
    });
  }
}
