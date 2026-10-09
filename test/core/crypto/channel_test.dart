// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/core/crypto/channel.dart';
import 'package:neartalk/core/crypto/sodium.dart';

import '../fixtures.dart';

const _control = 10; // version, kind, counter (protocol v1 §6.2)
const _media = 14; // version, kind, rx_index, counter (§6.3)

void main() {
  final frames = fixture('frames');
  final media = frames['media'] as Map<String, dynamic>;
  Uint8List datagram(Object? entry) => hex((entry! as Map)['datagram']);

  test('channel keys (keys.json)', () {
    for (final d in fixture('keys')['derive'] as List) {
      final v = d as Map<String, dynamic>;
      final keys = deriveChannelKeys((
        handshakeHash: hex(v['h']),
        initiatorToResponder: secret(v['k_i2r']),
        responderToInitiator: secret(v['k_r2i']),
        remoteStatic: Uint8List(32),
      ), media: true);
      expect(secretHex(keys.controlI2R), v['k_control_i2r']);
      expect(secretHex(keys.controlR2I), v['k_control_r2i']);
      expect(secretHex(keys.mediaI2R!), v['k_media_i2r']);
    }
  });

  test('control frames: sealer counter and strict opener', () {
    final sealer = FrameSealer(secret(frames['key']));
    final opener = ControlOpener(secret(frames['key']));
    for (final c in (frames['control'] as List).take(2)) {
      final v = c as Map<String, dynamic>;
      expect(sealer.nextCounter, v['counter']);
      final frame = sealer.seal([1, 0x10], hex(v['plaintext']));
      expect(toHex(frame), v['frame']);
      expect(toHex(opener.open(frame, _control)!), v['plaintext']);
    }
  });

  test('invalid control frames are refused', () {
    for (final f in frames['invalid_tcp'] as List) {
      final v = f as Map<String, dynamic>;
      // Length-prefix and first-frame cases belong to the framing layer (F1.6).
      if (v['tcp_bytes'] == null || v['expected_counter'] == null) continue;
      final opener = ControlOpener(secret(frames['key']));
      expect(opener.open(unframe(v['tcp_bytes']), _control), isNull);
    }
  });

  test('media datagrams', () {
    final valid = media['valid'] as List;
    final opener = MediaOpener(secret(frames['key']));
    for (final v in valid.take(2)) {
      final plaintext = opener.open(datagram(v), _media)!;
      // session_id, frame_seq, opus (§6.3).
      expect(toHex(plaintext.sublist(8)), (v as Map)['opus']);
    }
    final biggest = datagram(valid[2]);
    expect(biggest, hasLength(358));
    expect(MediaOpener(secret(frames['key'])).open(biggest, _media), isNotNull);
  });

  test('only invalid datagrams that pass the AEAD count as violations', () {
    final rxIndex = (media['negotiated'] as Map)['rx_index'] as int;
    for (final i in media['invalid'] as List) {
      final v = i as Map<String, dynamic>;
      final d = datagram(v);
      // An unknown rx_index has no key to try: the protocol layer drops it
      // before the AEAD (§6.3).
      if (d.length >= 6 && d.buffer.asByteData().getUint32(2) != rxIndex) {
        expect(v['counts_as_violation'], isFalse);
        continue;
      }
      final opener = MediaOpener(secret(frames['key']));
      for (final ok in (media['valid'] as List).take(2)) {
        opener.open(datagram(ok), _media);
      }
      expect(
        opener.open(d, _media) != null,
        v['counts_as_violation'],
        reason: v['reason'] as String,
      );
    }
  });

  test('anti-replay window sequence', () {
    final key = secret(frames['key']);
    final opener = MediaOpener(key);
    final window = media['replay_window'] as Map<String, dynamic>;
    expect(window['size'], MediaOpener.window);
    for (final e in window['sequence'] as List) {
      final v = e as Map<String, dynamic>;
      final counter = v['counter'] as int;
      final header = Uint8List(_media)
        ..setAll(0, [1, 0x20, 0, 0, 0, 7])
        ..buffer.asByteData().setUint64(6, counter);
      final sealed = aeadSeal(key, counter, header, [1, 2, 3]);
      if (v['authentic'] == false) sealed.last ^= 1;
      expect(
        opener.open(Uint8List.fromList([...header, ...sealed]), _media) != null,
        v['expected'] == 'accept',
        reason: 'counter $counter',
      );
    }
  });

  test('sealer never encrypts at or past 2^48 nor after destroy', () {
    final sealer = FrameSealer(SecretKey.random())..debugSkipTo(maxCounter - 1);
    expect(sealer.seal([1, 0x10], [8, 1]), hasLength(10 + 2 + tagLength));
    expect(() => sealer.seal([1, 0x10], [8, 1]), throwsStateError);
    final other = FrameSealer(SecretKey.random())..destroy();
    expect(() => other.seal([1, 0x10], [1]), throwsStateError);
  });

  test('openers refuse short frames', () {
    final key = SecretKey.random();
    expect(ControlOpener(key).open(Uint8List(_control + 15), _control), isNull);
    expect(MediaOpener(key).open(Uint8List(3), _media), isNull);
  });

  test('control: a repeat or a forgery never moves the counter', () {
    final key = SecretKey.random();
    final sealer = FrameSealer(SecretKey.take(key.copyBytes()));
    final opener = ControlOpener(key);
    final f0 = sealer.seal([1, 0x10], [1]);
    final f1 = sealer.seal([1, 0x10], [2]);
    final forged = Uint8List.fromList(f0)..last ^= 1;
    expect(opener.open(forged, _control), isNull);
    expect(opener.open(f1, _control), isNull, reason: 'counter 1 before 0');
    expect(opener.open(f0, _control), [1]);
    expect(opener.open(f0, _control), isNull, reason: 'repeat');
    expect(opener.open(f1, _control), [2]);
  });

  test('counters at 2^48 or with the top bit set are refused', () {
    final key = SecretKey.random();
    for (final high in [0x00010000, 0x80000000, 0xFFFFFFFF]) {
      final frame = Uint8List(_media + tagLength + 1)
        ..setAll(0, [1, 0x20])
        ..buffer.asByteData().setUint32(6, high);
      expect(MediaOpener(key).open(frame, _media), isNull);
      expect(ControlOpener(key).open(frame, _media), isNull);
    }
  });

  test('destroyed openers throw instead of opening', () {
    final frame = FrameSealer(SecretKey.random()).seal([1, 0x10], [1]);
    final control = ControlOpener(SecretKey.random())..destroy();
    final media = MediaOpener(SecretKey.random())..destroy();
    expect(() => control.open(frame, _control), throwsStateError);
    expect(() => media.open(frame, _control), throwsStateError);
  });

  test('keys cannot be sent to another isolate (C1.3)', () async {
    final key = SecretKey.random();
    await expectLater(Isolate.run(() => key.length), throwsArgumentError);
  });
}
