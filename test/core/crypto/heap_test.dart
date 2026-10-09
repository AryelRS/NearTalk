// SPDX-License-Identifier: GPL-3.0-or-later
// Session keys never reach the Dart heap (ADR-0006 M-06, security review
// F12-M1): after a handshake and key derivation, the process memory labelled
// as Dart heap holds no copy of any of them. Linux only (/proc/self/mem).
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/core/crypto/channel.dart';
import 'package:neartalk/core/crypto/noise.dart';
import 'package:neartalk/core/crypto/sodium.dart';

import '../fixtures.dart';

const _mask = 0x5a5a5a5a5a5a5a5a;

/// Keys are searched for by their first 8 bytes XOR a mask, applied byte by
/// byte so no unmasked value ever exists, not even as a boxed integer.
int _masked(List<int> bytes) {
  var v = 0;
  for (var i = 7; i >= 0; i--) {
    v = v << 8 | (bytes[i] ^ 0x5a);
  }
  return v;
}

int _maskedHex(Object? hexKey) {
  final s = hexKey! as String;
  return _masked([
    for (var i = 0; i < 16; i += 2) int.parse(s.substring(i, i + 2), radix: 16),
  ]);
}

/// How many times each target appears in the Dart heap mappings.
List<int> _scanDartHeap(List<int> targets) {
  final counts = List.filled(targets.length, 0);
  final mem = File('/proc/self/mem').openSync();
  var mappings = 0, scanned = 0;
  for (final line in File('/proc/self/maps').readAsLinesSync()) {
    if (!line.contains('dart-heap')) continue;
    final range = line.split(' ').first.split('-');
    var start = int.parse(range[0], radix: 16);
    final end = int.parse(range[1], radix: 16);
    mappings++;
    while (start < end) {
      final n = end - start < 1 << 20 ? end - start : 1 << 20;
      try {
        mem.setPositionSync(start);
        final view = ByteData.sublistView(mem.readSync(n));
        scanned += view.lengthInBytes;
        for (var i = 0; i + 8 <= view.lengthInBytes; i += 4) {
          final word = view.getUint64(i, Endian.little) ^ _mask;
          for (var t = 0; t < targets.length; t++) {
            if (word == targets[t]) counts[t]++;
          }
        }
      } on FileSystemException {
        // Unreadable page.
      }
      start += n;
    }
  }
  mem.closeSync();
  expect(mappings, isPositive, reason: 'no Dart heap mapping to scan');
  expect(scanned, greaterThan(1 << 20), reason: 'too little heap was readable');
  return counts;
}

void main() {
  test(
    'handshake and channel keys never reach the Dart heap',
    () {
      final v = fixture('handshake')['session_kk'] as Map<String, dynamic>;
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
      r.readMessage(i.writeMessage());
      i.readMessage(r.writeMessage());
      for (final hs in [i, r]) {
        final keys = deriveChannelKeys(hs.finish(), media: true);
        keys.controlI2R.destroy();
        keys.controlR2I.destroy();
        keys.mediaI2R!.destroy();
      }

      // Positive control: bytes that are in the Dart heap must be found.
      final control = randomBytes(32);
      final counts = _scanDartHeap([
        _masked(control),
        for (final k in [
          'k_i2r',
          'k_r2i',
          'k_control_i2r',
          'k_control_r2i',
          'k_media_i2r',
        ])
          _maskedHex(v[k]),
      ]);
      expect(counts.first, isPositive, reason: 'the scan finds heap bytes');
      expect(counts.skip(1), everyElement(0));
      expect(control, hasLength(32)); // keeps the control alive until here
    },
    skip: Platform.isLinux ? false : 'needs /proc/self/mem',
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
