// SPDX-License-Identifier: GPL-3.0-or-later
// F0.5 spike: checks one official Noise test vector (cacophony format).
// Shared by the host tests and the on-device runner (spikes/crypto/device).

import 'dart:typed_data';

import 'noise.dart';

Uint8List _hex(String s) => Uint8List.fromList([
  for (var i = 0; i < s.length; i += 2)
    int.parse(s.substring(i, i + 2), radix: 16),
]);

String _toHex(List<int> b) =>
    b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

/// Returns null when the vector matches byte for byte, or what differed.
String? checkVector(Map<String, dynamic> v) {
  final name = v['protocol_name'] as String;
  final pattern = Pattern.values.firstWhere((p) => protocolName(p) == name);
  KeyPair? key(String f) => v[f] == null ? null : KeyPair(_hex(v[f] as String));
  Uint8List? pub(String f) => v[f] == null ? null : _hex(v[f] as String);
  Uint8List? psk(String f) =>
      v[f] == null ? null : _hex((v[f] as List).single as String);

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
    final Uint8List ct, pt;
    if (!sender.isComplete) {
      ct = sender.writeMessage(payload);
      pt = receiver.readMessage(ct);
    } else {
      ct = sender.send!.encryptWithAd(const [], payload);
      pt = receiver.receive!.decryptWithAd(const [], ct);
    }
    if (_toHex(ct) != expected) return '$name: message $i ciphertext differs';
    if (_toHex(pt) != _toHex(payload)) {
      return '$name: message $i payload differs';
    }
  }
  final hash = v['handshake_hash'] as String;
  if (_toHex(init.handshakeHash) != hash ||
      _toHex(resp.handshakeHash) != hash) {
    return '$name: handshake hash differs';
  }
  return null;
}
