// SPDX-License-Identifier: GPL-3.0-or-later
// Official Noise test vectors (cacophony, public domain) for every pattern the
// spike implements: byte-exact ciphertexts and handshake hashes.

import 'dart:convert';
import 'dart:io';

import 'package:crypto_spike/noise.dart';
import 'package:crypto_spike/primitives.dart';
import 'package:crypto_spike/vectors.dart';
import 'package:test/test.dart';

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
    test(v['protocol_name'], () => expect(checkVector(v), isNull));
  }

  test('a corrupted vector is reported', () {
    final broken = Map<String, dynamic>.of(vectors.first)
      ..['handshake_hash'] = '00';
    expect(checkVector(broken), contains('handshake hash differs'));
  });
}
