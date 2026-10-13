// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:neartalk/core/audio/audio_service.dart';
import 'package:neartalk/core/audio/native_audio.dart';
import 'package:neartalk/core/crypto/channel.dart';
import 'package:neartalk/core/crypto/sodium.dart';
import 'package:neartalk/core/platform/device.dart';
import 'package:neartalk/core/protocol/opus_packet.dart';
import 'package:neartalk/core/transport/media_transport.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('libntaudio.so loads and exports symbols on ARM64 device', (
    tester,
  ) async {
    final nativeAudio = NativeAudio.open();
    expect(
      nativeAudio,
      isNotNull,
      reason: 'NativeAudio.open() must find and load libntaudio.so on Android',
    );

    // nt_now_ns returns a valid monotonic timestamp in nanoseconds
    final now = nativeAudio!.nowNs();
    expect(now, greaterThan(0));
  });

  testWidgets('Device microphone permission query works via DeviceChannel', (
    tester,
  ) async {
    final hasPerm = await Device.hasRecordAudioPermission();
    expect(hasPerm, isA<bool>());
  });

  testWidgets('Media transport over real UDP loopback with AEAD on device', (
    tester,
  ) async {
    final key = SecretKey.take(Uint8List(32)..fillRange(0, 32, 0x42));
    final sealer = FrameSealer(key);
    final opener = MediaOpener(key);

    const rxIndex = 1;
    const sessionId = 42;
    const sBytes = 60;
    const frameMs = 20;

    final sender = MediaSender(
      sealer: sealer,
      rxIndex: rxIndex,
      sessionId: sessionId,
    );

    final receiver = MediaReceiver(
      opener: opener,
      expectedRxIndex: rxIndex,
      expectedSessionId: sessionId,
      expectedS: sBytes,
      expectedFrameMs: frameMs,
    );

    // Bind real UDP sockets on the device
    final rxSocket = await RawDatagramSocket.bind(
      InternetAddress.loopbackIPv4,
      0,
    );
    final txSocket = await RawDatagramSocket.bind(
      InternetAddress.loopbackIPv4,
      0,
    );

    final rxPort = rxSocket.port;
    final completer = Completer<DecodedMediaFrame>();

    final sub = rxSocket.listen((event) {
      if (event == RawSocketEvent.read) {
        final dg = rxSocket.receive();
        if (dg != null) {
          final frame = receiver.processDatagram(dg.data);
          if (frame != null && !completer.isCompleted) {
            completer.complete(frame);
          }
        }
      }
    });

    // Synthetic 60-byte Opus frame with TOC 0x48 (SILK WB mono, 20ms)
    final opusPayload = Uint8List(60);
    opusPayload[0] = 0x48;
    for (var i = 1; i < 60; i++) {
      opusPayload[i] = i;
    }

    final datagram = sender.sealFrame(frameSeq: 0, opus: opusPayload);
    txSocket.send(datagram, InternetAddress.loopbackIPv4, rxPort);

    final received = await completer.future.timeout(const Duration(seconds: 3));
    expect(received.sessionId, sessionId);
    expect(received.frameSeq, 0);
    expect(received.opus.length, 60);
    expect(
      isValidOpusPacket(received.opus, expectedSize: 60, expectedFrameMs: 20),
      isTrue,
    );

    await sub.cancel();
    rxSocket.close();
    txSocket.close();
  });

  testWidgets('PlatformAudioService starts and stops without error', (
    tester,
  ) async {
    final nativeAudio = NativeAudio.open();
    if (nativeAudio == null) {
      return;
    }

    final service = PlatformAudioService();
    // Test receiving/playback start and stop on the real hardware
    await service.startPlayback(frameMs: 20, fec: true);
    expect(service.isPlaying, isTrue);

    // Feed a silent/synthetic 60-byte frame to test jitter buffer
    final dummyOpus = Uint8List(60);
    dummyOpus[0] = 0x48;
    service.pushPlaybackFrame(dummyOpus, 0);

    await Future<void>.delayed(const Duration(milliseconds: 100));

    // Verify stop releases cleanly
    await service.stopPlayback();
    expect(service.isPlaying, isFalse);
    await service.dispose();
  });
}
