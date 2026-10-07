// SPDX-License-Identifier: GPL-3.0-or-later
// F0.3 spike (ADR-0008, ADR-0009): live Opus voice between two devices.
// Throwaway code, not product code: see README.md and run.sh.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:audio_spike/native.dart';
import 'package:audio_spike/session.dart';
import 'package:audio_spike/stats.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const _audio = MethodChannel('spike/audio');
const _bench = BasicMessageChannel<ByteData?>('spike/bench', BinaryCodec());

void main() => runApp(const SpikeApp());

class SpikeApp extends StatefulWidget {
  const SpikeApp({super.key});

  @override
  State<SpikeApp> createState() => _SpikeAppState();
}

class _SpikeAppState extends State<SpikeApp> {
  final _lines = <String>[];

  void _log(String line) {
    debugPrint('ntaudio: $line');
    if (mounted) setState(() => _lines.add(line));
  }

  @override
  void initState() {
    super.initState();
    unawaited(_run());
  }

  Future<void> _run() async {
    final args = (await _audio.invokeMapMethod<String, Object?>('args'))!;
    final c = Config.fromArgs(args);
    final device = {
      for (final k in ['manufacturer', 'model', 'release', 'sdk']) k: args[k],
    };
    if (c.role.isEmpty) {
      _log('No role given: start it with spikes/audio/run.sh.');
      return;
    }
    _log('${device['manufacturer']} ${device['model']}: ${c.role} ${c.peer}');
    if (await _audio.invokeMethod<bool>('ensureMic') != true) {
      _emit({'spike': 'F0.3', 'device': device, 'error': 'microphone denied'});
      return;
    }
    final Map<String, Object?> result;
    switch (c.role) {
      case 'rx':
        result = await _receive(c);
      case 'tx':
        result = await _inWorker(c);
      case 'loop':
        result = await _loopbackWithFileCheck(c, '${args['dataDir']}');
      case 'bench':
        result = await _boundaryBench(c);
      default:
        result = {'error': 'unknown role ${c.role}'};
    }
    _emit({'spike': 'F0.3', 'device': device, 'config': c.toJson(), ...result});
  }

  /// ADR-0009: take transient audio focus and refuse during another call.
  Future<Map<String, Object?>> _receive(Config c) async {
    final focus = (await _audio.invokeMapMethod<String, Object?>(
      'requestFocus',
    ))!;
    final mode = focus['mode']! as int;
    if (focus['granted'] != true || mode == 2 || mode == 3) {
      await _audio.invokeMethod<void>('abandonFocus');
      return {'rejected': 'focus or call', 'focus': focus};
    }
    final result = await _inWorker(c);
    final changes = await _audio.invokeListMethod<int>('abandonFocus');
    return {...result, 'focus': focus, 'focus_changes': changes};
  }

  /// ADR-0005: no file may appear or change because of audio sessions.
  Future<Map<String, Object?>> _loopbackWithFileCheck(
    Config c,
    String dataDir,
  ) async {
    final before = _files(dataDir);
    final result = await _inWorker(c);
    final after = _files(dataDir);
    return {
      ...result,
      'files_before': before.length,
      'files_new': [
        for (final f in after.keys)
          if (!before.containsKey(f)) f,
      ],
      'files_changed': [
        for (final f in after.keys)
          if (before.containsKey(f) && before[f] != after[f]) f,
      ],
    };
  }

  /// Per-frame handoff to Dart: platform channel through the main thread vs
  /// dart:ffi in a worker isolate, idle and with a janky main isolate.
  Future<Map<String, Object?>> _boundaryBench(Config c) async {
    final native = Native.open();
    final result = <String, Object?>{};
    for (final jank in [false, true]) {
      final channel = <double>[];
      _bench.setMessageHandler((m) async {
        channel.add((native.nowNs() - m!.getInt64(0, Endian.host)) / 1e6);
        return null;
      });
      // 30 ms of busy main isolate every 100 ms: a badly janky UI.
      final jankTimer = jank
          ? Timer.periodic(const Duration(milliseconds: 100), (_) {
              final sw = Stopwatch()..start();
              while (sw.elapsedMilliseconds < 30) {}
            })
          : null;
      await _audio.invokeMethod<void>('startChannelBench');
      final ffi = await _inWorker(c); // loopback, muted
      await _audio.invokeMethod<void>('stopChannelBench');
      jankTimer?.cancel();
      _bench.setMessageHandler(null);
      result[jank ? 'jank' : 'idle'] = {
        'platform_channel_ms': summarize(channel),
        'ffi_isolate_ms': ffi['handoff_ms'],
      };
    }
    return result;
  }

  void _emit(Map<String, Object?> summary) {
    // Machine-readable summary collected by run.sh. Logcat splits long lines,
    // so it is printed in numbered chunks.
    final json = jsonEncode(summary);
    const size = 700;
    final parts = (json.length / size).ceil();
    for (var i = 0; i < parts; i++) {
      debugPrint(
        'NTAUDIO ${i + 1}/$parts '
        '${json.substring(i * size, min((i + 1) * size, json.length))}',
      );
    }
    _log(const JsonEncoder.withIndent(' ').convert(summary));
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    home: Scaffold(
      appBar: AppBar(title: const Text('NearTalk F0.3 audio spike')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [for (final l in _lines) SelectableText(l)],
      ),
    ),
  );
}

/// Runs the role's audio loop in a worker isolate (top level, so the closure
/// captures nothing but [c]).
Future<Map<String, Object?>> _inWorker(Config c) => Isolate.run(
  () => switch (c.role) {
    'tx' => runSender(c),
    'rx' => runReceiver(c),
    _ => runLoopback(c),
  },
);

/// Relative path -> size and modification time of every file under [dir].
Map<String, String> _files(String dir) {
  final out = <String, String>{};
  try {
    for (final e in Directory(
      dir,
    ).listSync(recursive: true, followLinks: false)) {
      if (e is! File) continue;
      final s = e.statSync();
      out[e.path.substring(dir.length)] =
          '${s.size}@${s.modified.microsecondsSinceEpoch}';
    }
  } on FileSystemException catch (e) {
    out['<error>'] = e.message;
  }
  return out;
}
