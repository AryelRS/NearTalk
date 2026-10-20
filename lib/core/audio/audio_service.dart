// SPDX-License-Identifier: GPL-3.0-or-later
/// Audio engine service abstraction and platform implementations (ADR-0008).
library;

import 'dart:async';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:neartalk/core/audio/native_audio.dart';

/// Audio service interface for real-time ephemeral voice transmission (FR-003, ADR-0008).
abstract interface class AudioService {
  /// Whether microphone capture is active.
  bool get isCapturing;

  /// Whether speaker playback is active.
  bool get isPlaying;

  /// Local normalized microphone RMS, at most 25 Hz; no audio samples.
  Stream<double> get captureLevels;

  /// Normalized speaker playback RMS, at most 25 Hz; no audio samples.
  Stream<double> get playbackLevels;

  /// Starts microphone capture and Opus encoding.
  /// [onFrame] is invoked for each Opus frame produced.
  Future<void> startCapture({
    required int bitrateKbps,
    required int frameMs,
    required bool fec,
    required void Function(Uint8List frame, int frameSeq) onFrame,
  });

  /// Stops microphone capture and cleans up encoder resources.
  Future<void> stopCapture();

  /// Starts speaker playback engine with adaptive jitter buffer.
  Future<void> startPlayback({
    required int frameMs,
    required bool fec,
    bool mediaRoute = true,
  });

  /// Pushes a received Opus frame into the playback jitter buffer.
  void pushPlaybackFrame(Uint8List frame, int frameSeq);

  /// Informs the playback engine of the final sequence number sent.
  void endPlayback(int lastFrameSeq);

  /// Stops speaker playback and cleans up decoder resources.
  Future<void> stopPlayback();

  /// Updates observed packet loss permille (0..1000) for in-band FEC tuning.
  void updatePacketLoss(int lossPermille);

  /// Releases all audio engine resources.
  Future<void> dispose();
}

/// In-memory audio service test double for hermetic, non-Android tests.
final class MemoryAudioService implements AudioService {
  MemoryAudioService({this.syntheticCapture = false});

  final bool syntheticCapture;

  final _captureLevels = StreamController<double>.broadcast();
  final _playbackLevels = StreamController<double>.broadcast();

  @override
  Stream<double> get captureLevels => _captureLevels.stream;

  @override
  Stream<double> get playbackLevels => _playbackLevels.stream;

  @visibleForTesting
  void emitCaptureLevel(double level) {
    if (!_captureLevels.isClosed) _captureLevels.add(level);
  }

  @visibleForTesting
  void emitPlaybackLevel(double level) {
    if (!_playbackLevels.isClosed) _playbackLevels.add(level);
  }

  var _capturing = false;
  var _playing = false;
  Timer? _captureTimer;
  var _nextSeq = 0;

  @visibleForTesting
  final List<({int frameSeq, Uint8List frame})> playedFrames = [];

  @override
  bool get isCapturing => _capturing;

  @override
  bool get isPlaying => _playing;

  @override
  Future<void> startCapture({
    required int bitrateKbps,
    required int frameMs,
    required bool fec,
    required void Function(Uint8List frame, int frameSeq) onFrame,
  }) async {
    _capturing = true;
    _nextSeq = 0;
    if (syntheticCapture) {
      final s = (bitrateKbps * frameMs / 8).ceil();
      _captureTimer = Timer.periodic(Duration(milliseconds: frameMs), (_) {
        if (!_capturing) return;
        // TOC 0x48 = SILK WB 20 ms, mono, 1 frame
        final frame = Uint8List(s)..setAll(0, [0x48]);
        onFrame(frame, _nextSeq++);
      });
    }
  }

  @override
  Future<void> stopCapture() async {
    _capturing = false;
    _captureTimer?.cancel();
    _captureTimer = null;
    if (!_captureLevels.isClosed) _captureLevels.add(0);
  }

  @override
  Future<void> startPlayback({
    required int frameMs,
    required bool fec,
    bool mediaRoute = true,
  }) async {
    _playing = true;
    playedFrames.clear();
  }

  @override
  void pushPlaybackFrame(Uint8List frame, int frameSeq) {
    if (!_playing) return;
    playedFrames.add((frameSeq: frameSeq, frame: frame));
  }

  @override
  void endPlayback(int lastFrameSeq) {}

  @override
  Future<void> stopPlayback() async {
    _playing = false;
    playedFrames.clear();
    if (!_playbackLevels.isClosed) _playbackLevels.add(0);
  }

  @override
  void updatePacketLoss(int lossPermille) {}

  @override
  Future<void> dispose() async {
    await stopCapture();
    await stopPlayback();
    await _captureLevels.close();
    await _playbackLevels.close();
  }
}

/// Production implementation of [AudioService] driving libntaudio.so
/// with isolate-isolated capture loop (R-002).
final class PlatformAudioService implements AudioService {
  PlatformAudioService({NativeAudio? native})
    : _native = native ?? NativeAudio.open();

  final NativeAudio? _native;
  final _levels = StreamController<double>.broadcast();
  final _playbackLevels = StreamController<double>.broadcast();

  @override
  Stream<double> get captureLevels => _levels.stream;

  @override
  Stream<double> get playbackLevels => _playbackLevels.stream;

  Timer? _playbackTimer;
  final _playbackMeter = VoiceLevelMeter();

  var _capturing = false;
  var _playing = false;
  Isolate? _captureIsolate;

  /// Bumped by every start and stop: a start that a stop (or a stop and a
  /// newer start) overtook while its isolate was spawning must not adopt it.
  var _generation = 0;
  ReceivePort? _capturePort;

  @override
  bool get isCapturing => _capturing;

  @override
  bool get isPlaying => _playing;

  @override
  Future<void> startCapture({
    required int bitrateKbps,
    required int frameMs,
    required bool fec,
    required void Function(Uint8List frame, int frameSeq) onFrame,
  }) async {
    final native = _native;
    if (native == null) return;
    if (_capturing) return;
    _capturing = true;
    final generation = ++_generation;

    final targetSize = (bitrateKbps * frameMs / 8).ceil();
    final err = native.txStart(
      bitrateKbps * 1000,
      fec ? 1 : 0,
      0, // initial loss
      3, // complexity 3 per ADR-0008
      targetSize,
      0, // tone disabled
    );
    if (err != 0) {
      _capturing = false;
      return;
    }

    _capturePort = ReceivePort();
    _capturePort!.listen((message) {
      if (message is List && message.length == 3) {
        final frame = message[0] as Uint8List;
        final seq = message[1] as int;
        if (_capturing && generation == _generation) {
          onFrame(frame, seq);
          final level = message[2] as double?;
          if (level != null &&
              _levels.hasListener &&
              _capturing &&
              generation == _generation) {
            _levels.add(level);
          }
        }
      }
    });

    final isolate = await Isolate.spawn(
      _captureLoop,
      _CaptureConfig(sendPort: _capturePort!.sendPort),
    );
    // stopCapture (or stop + a newer start) ran while the isolate was
    // starting: it found no isolate to kill, so this one would poll the
    // encoder forever and steal the newer capture's frames.
    if (!_capturing || generation != _generation) {
      isolate.kill(priority: Isolate.immediate);
      return;
    }
    _captureIsolate = isolate;
  }

  @override
  Future<void> stopCapture() async {
    if (!_capturing) return;
    _capturing = false;
    _generation++;

    _captureIsolate?.kill(priority: Isolate.immediate);
    _captureIsolate = null;

    _capturePort?.close();
    _capturePort = null;

    _native?.txStop();
    if (!_levels.isClosed) _levels.add(0);
  }

  @override
  Future<void> startPlayback({
    required int frameMs,
    required bool fec,
    bool mediaRoute = true,
  }) async {
    final native = _native;
    if (native == null) return;
    if (_playing) return;

    // Start with 2 frames (40 ms) jitter buffer target, adaptive mode enabled
    final targetFrames = max(1, 40 ~/ frameMs);
    final err = native.rxStart(
      targetFrames,
      fec ? 1 : 0,
      0, // unmute
      mediaRoute ? 1 : 0,
      1, // adaptive mode enabled
    );
    if (err == 0) {
      _playing = true;
      _playbackTimer?.cancel();
      _playbackTimer = Timer.periodic(const Duration(milliseconds: 40), (_) {
        if (!_playing || _native == null) return;
        if (_playbackLevels.hasListener) {
          final ms = native.rxMeanSquare();
          final level = _playbackMeter.updateMeanSquare(ms);
          _playbackLevels.add(level);
        }
      });
    }
  }

  @override
  void pushPlaybackFrame(Uint8List frame, int frameSeq) {
    final native = _native;
    if (native == null || !_playing) return;
    if (frame.length > maxAudioPacket) return;

    native.rxBuffer.setRange(0, frame.length, frame);
    native.rxPush(frameSeq, 0, frame.length);
  }

  @override
  void endPlayback(int lastFrameSeq) {
    _native?.rxEnd(lastFrameSeq);
  }

  @override
  Future<void> stopPlayback() async {
    if (!_playing) return;
    _playing = false;
    _playbackTimer?.cancel();
    _playbackTimer = null;
    _native?.rxStop();
    if (!_playbackLevels.isClosed) _playbackLevels.add(0);
  }

  @override
  void updatePacketLoss(int lossPermille) {
    final pct = (lossPermille / 10).clamp(0, 100).round();
    _native?.txSetLossPerc(pct);
  }

  @override
  Future<void> dispose() async {
    await stopCapture();
    await stopPlayback();
    _playbackTimer?.cancel();
    _playbackTimer = null;
    await _levels.close();
    await _playbackLevels.close();
  }
}

final class _CaptureConfig {
  const _CaptureConfig({required this.sendPort});
  final SendPort sendPort;
}

void _captureLoop(_CaptureConfig config) {
  final native = NativeAudio.open();
  if (native == null) return;

  final meter = VoiceLevelMeter();
  final clock = Stopwatch()..start();
  var lastLevelMs = -40;
  while (true) {
    final len = native.txPop(100);
    if (len > 0) {
      final meta = native.txMeta();
      final seq = meta[0];
      final data = Uint8List.fromList(native.txData.sublist(0, len));
      double? level;
      if (clock.elapsedMilliseconds - lastLevelMs >= 40) {
        lastLevelMs = clock.elapsedMilliseconds;
        level = meter.updateMeanSquare(meta[3]);
      }
      config.sendPort.send([data, seq, level]);
    }
  }
}

/// Converts signed 16-bit PCM energy to a gated, smoothed visual level.
/// No samples or history are retained. -50..-6 dBFS maps to 0..1.
final class VoiceLevelMeter {
  double _previous = 0;

  double updateMeanSquare(int meanSquare) {
    final rms = sqrt(max(0, meanSquare)) / 32768;
    final db = rms > 0 ? 20 * log(rms) / ln10 : -100.0;
    final level = ((db + 50) / 44).clamp(0.0, 1.0);
    _previous = _previous * 0.7 + level * 0.3;
    if (_previous < 0.01) _previous = 0;
    return _previous;
  }
}
