// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/core/audio/audio_service.dart';

void main() {
  test('meter gates noise, smooths speech and decays back to silence', () {
    final meter = VoiceLevelMeter();
    expect(meter.updateMeanSquare(0), 0);
    expect(meter.updateMeanSquare(100), 0);
    final first = meter.updateMeanSquare(32768 * 32768);
    expect(first, closeTo(0.3, 0.001));
    final second = meter.updateMeanSquare(32768 * 32768);
    expect(second, greaterThan(first));
    expect(second, lessThanOrEqualTo(1));
    for (var i = 0; i < 30; i++) {
      meter.updateMeanSquare(0);
    }
    expect(meter.updateMeanSquare(0), 0);
    expect(VoiceLevelMeter().updateMeanSquare(1000000), greaterThan(0));
  });

  test(
    'MemoryAudioService manages capture lifecycle and produces synthetic frames',
    () async {
      final audio = MemoryAudioService(syntheticCapture: true);
      expect(audio.isCapturing, isFalse);

      final captured = <({Uint8List frame, int frameSeq})>[];
      await audio.startCapture(
        bitrateKbps: 24,
        frameMs: 20,
        fec: true,
        onFrame: (frame, frameSeq) {
          captured.add((frame: frame, frameSeq: frameSeq));
        },
      );

      expect(audio.isCapturing, isTrue);

      // Wait for a few frames to be produced
      await Future<void>.delayed(const Duration(milliseconds: 70));
      await audio.stopCapture();

      expect(audio.isCapturing, isFalse);
      expect(captured.length, greaterThanOrEqualTo(2));
      expect(captured.first.frameSeq, 0);
      expect(captured.first.frame.length, 60); // S = ceil(24 * 20 / 8) = 60
      expect(captured.first.frame[0], 0x48); // TOC 0x48 (SILK WB 20 ms, mono)
    },
  );

  test(
    'MemoryAudioService manages playback lifecycle and receives frames',
    () async {
      final audio = MemoryAudioService();
      expect(audio.isPlaying, isFalse);

      await audio.startPlayback(frameMs: 20, fec: true);
      expect(audio.isPlaying, isTrue);

      final frame1 = Uint8List.fromList([0x48, 1, 2, 3]);
      final frame2 = Uint8List.fromList([0x48, 4, 5, 6]);

      audio.pushPlaybackFrame(frame1, 0);
      audio.pushPlaybackFrame(frame2, 1);

      expect(audio.playedFrames.length, 2);
      expect(audio.playedFrames[0].frameSeq, 0);
      expect(audio.playedFrames[0].frame, frame1);
      expect(audio.playedFrames[1].frameSeq, 1);
      expect(audio.playedFrames[1].frame, frame2);

      await audio.stopPlayback();
      expect(audio.isPlaying, isFalse);
      expect(audio.playedFrames, isEmpty);
    },
  );

  test('MemoryAudioService emits levels and resets on stop', () async {
    final audio = MemoryAudioService();
    final captureValues = <double>[];
    final playbackValues = <double>[];

    final cSub = audio.captureLevels.listen(captureValues.add);
    final pSub = audio.playbackLevels.listen(playbackValues.add);

    audio.emitCaptureLevel(0.42);
    audio.emitPlaybackLevel(0.85);

    await Future<void>.delayed(Duration.zero);
    expect(captureValues, [0.42]);
    expect(playbackValues, [0.85]);

    await audio.stopCapture();
    await audio.stopPlayback();

    await Future<void>.delayed(Duration.zero);
    expect(captureValues, [0.42, 0.0]);
    expect(playbackValues, [0.85, 0.0]);

    await cSub.cancel();
    await pSub.cancel();
    await audio.dispose();
  });
}
