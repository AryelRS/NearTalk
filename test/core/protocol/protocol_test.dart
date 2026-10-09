// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/core/protocol/control.dart';
import 'package:neartalk/core/protocol/qr.dart';
import 'package:neartalk/core/protocol/wire.dart';
import 'package:neartalk/core/result.dart';

import '../fixtures.dart';

void main() {
  group('QR (qr.json)', () {
    final vectors = fixture('qr');

    test('valid invitations parse to their fields', () {
      for (final v in vectors['valid'] as List) {
        final entry = v as Map<String, dynamic>;
        final result = parseInvite(entry['text'] as String);
        expect(
          result,
          isA<Ok<PairingInvite>>(),
          reason: entry['note'] as String,
        );
        final invite = (result as Ok<PairingInvite>).value;
        final fields = entry['fields'] as Map<String, dynamic>?;
        if (fields == null) continue; // edge cases carry only the text
        expect(invite.prologue, pairingPrologue(hex(entry['payload'])));
        expect(toHex(invite.deviceId), fields['device_id']);
        expect(toHex(invite.inviterKey), fields['s_pub']);
        expect(secretHex(invite.psk), fields['psk']);
        expect(invite.expiresIn, fields['expires_in']);
        expect(invite.port, fields['port']);
        expect(invite.addresses.map((a) => a.address), fields['addrs']);
      }
    });

    test('invalid invitations fail; another version is incompatible', () {
      for (final v in vectors['invalid'] as List) {
        final entry = v as Map<String, dynamic>;
        final reason = entry['reason'] as String;
        final result = parseInvite(entry['text'] as String);
        expect(result, isA<Err<PairingInvite>>(), reason: reason);
        final failure = (result as Err).failure as InvalidQrFailure;
        expect(
          failure.incompatible,
          reason.startsWith('version'),
          reason: reason,
        );
      }
    });

    test('encoding reproduces the typical vector', () {
      final entry = (vectors['valid'] as List).first as Map<String, dynamic>;
      final fields = entry['fields'] as Map<String, dynamic>;
      final encoded = encodeInvite(
        deviceId: hex(fields['device_id']),
        inviterKey: hex(fields['s_pub']),
        psk: secret(fields['psk']),
        expiresIn: fields['expires_in'] as int,
        port: fields['port'] as int,
        addresses: [
          for (final a in fields['addrs'] as List) InternetAddress(a as String),
        ],
      );
      expect(encoded.text, entry['text']);
      expect(encoded.prologue, pairingPrologue(hex(entry['payload'])));
    });
  });

  test('prologues (prologue.json)', () {
    final v = fixture('prologue');
    final pairing = v['pairing'] as Map<String, dynamic>;
    expect(toHex(sessionPrologue), (v['session'] as Map)['prologue']);
    expect(
      toHex(pairingPrologue(hex(pairing['qr_payload']))),
      pairing['prologue'],
    );
  });

  group('control messages (control.json)', () {
    final vectors = fixture('control');

    test('valid messages decode and encode back byte for byte', () {
      for (final v in vectors['valid'] as List) {
        final entry = v as Map<String, dynamic>;
        final plaintext = hex(entry['plaintext']);
        final decoded = decodeControl(plaintext);
        expect(decoded, isA<Valid>(), reason: entry['note'] as String);
        final message = (decoded as Valid).message;
        // Reserved flag bits are ignored, so that vector encodes canonically.
        final expected = entry['note'].toString().contains('reserved')
            ? (Uint8List.fromList(plaintext)..[8] = 1)
            : plaintext;
        expect(
          toHex(message.encode()),
          toHex(expected),
          reason: entry['note'] as String,
        );
      }
    });

    test('ignorable messages are dropped', () {
      for (final v in vectors['ignorable'] as List) {
        expect(decodeControl(hex((v as Map)['plaintext'])), isA<Ignored>());
      }
    });

    test('invalid messages name their error', () {
      for (final v in vectors['invalid'] as List) {
        final entry = v as Map<String, dynamic>;
        final decoded = decodeControl(hex(entry['plaintext']));
        expect(decoded, isA<Invalid>(), reason: entry['note'] as String);
        final error = switch (entry['error']) {
          'malformed' => ProtocolError.malformed,
          _ => ProtocolError.unsupportedMessage,
        };
        expect(
          (decoded as Invalid).error,
          error,
          reason: entry['note'] as String,
        );
      }
    });

    test('sanitizeName yields valid names (OQ-010)', () {
      expect(sanitizeName('  Ana\u202E María\u0007 '), 'Ana María');
      expect(sanitizeName('ñ' * 40), 'ñ' * 32);
      expect(sanitizeName('😀' * 20), '😀' * 16); // 64 bytes
      for (final name in ['', 'x' * 100, 'a\u200Bb\u2028c\uFEFF']) {
        expect(isValidName(sanitizeName(name)), isTrue);
      }
    });
  });

  group('framing (frames.json)', () {
    final frames = fixture('frames');

    test('length prefixes out of range close the connection', () {
      for (final v in frames['invalid_tcp'] as List) {
        final prefix = (v as Map)['tcp_prefix'];
        if (prefix == null) continue;
        expect(
          FrameReader().add(hex(prefix)),
          isNull,
          reason: v['reason'] as String,
        );
      }
      final max = hex(
        ((frames['valid_tcp'] as List).single as Map)['tcp_prefix'],
      );
      final reader = FrameReader();
      expect(reader.add(max), isEmpty);
      expect(reader.hasPartialFrame, isTrue);
    });

    test('two frames in one read, and one frame across reads', () {
      final both = hex(((frames['control'] as List)[2] as Map)['tcp_bytes']);
      expect(FrameReader().add(both), hasLength(2));
      final reader = FrameReader();
      expect(reader.add(both.sublist(0, 5)), isEmpty);
      final rest = reader.add(both.sublist(5));
      expect(rest!.map((f) => f.length), [28, 36]);
      expect(reader.hasPartialFrame, isFalse);
      expect(lengthPrefixed(rest.first), both.sublist(0, 30));
    });
  });
}
