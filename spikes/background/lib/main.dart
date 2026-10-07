// SPDX-License-Identifier: GPL-3.0-or-later
// F0.4 spike (ADR-0002): this Dart code runs in the app-scoped engine created
// by the Application, so it keeps working with no Activity (screen locked, app
// swiped away) as long as the foreground service holds the process.
// Throwaway code, not product code: see README.md and run.sh.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:background_spike/protocol.dart';
import 'package:background_spike/receiver.dart';
import 'package:background_spike/sender.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const _bg = MethodChannel('spike/bg');
const _events = EventChannel('spike/bg/events');

final _log = ValueNotifier<List<String>>([]);
final _uptime = Stopwatch();

void main() {
  _uptime.start();
  runApp(const SpikeApp());
  unawaited(_Spike().start());
}

/// One machine-readable line per event, collected by run.sh from logcat.
void emit(Map<String, Object?> event) {
  final line = jsonEncode({
    't': DateTime.now().toIso8601String(),
    'pid': pid,
    ...event,
  });
  debugPrint('NTBG $line');
  _log.value = [..._log.value.take(200), line];
}

class _Spike {
  late final _receiver = Receiver(_bg, emit);
  late final _sender = Sender(_bg, emit);
  Config? _config;

  Future<void> start() async {
    final device = await _bg.invokeMapMethod<String, Object?>('device');
    emit({'event': 'engine_started', 'device': device});
    _events.receiveBroadcastStream().listen((raw) => _onEvent(raw! as Map));
    // Liveness: gaps between heartbeats show when the process was suspended.
    Timer.periodic(const Duration(seconds: 60), (_) async {
      emit({
        'event': 'heartbeat',
        'uptime_s': _uptime.elapsed.inSeconds,
        'receiver': _receiver.running,
        'power': await _bg.invokeMapMethod<String, Object?>('power'),
      });
    });
  }

  Future<void> _onEvent(Map<Object?, Object?> e) async {
    switch (e['type']) {
      case 'launch':
        await _onLaunch(Config.fromArgs((e['args']! as Map).cast()));
      case 'service':
        emit({'event': 'service', 'state': e['state']});
        if (e['state'] != 'stopped') {
          // After a restart by the system there is no launch config: start in
          // the conservative state (available, muted, nothing resumed).
          final c = _config;
          await _receiver.start(
            restarted: e['state'] == 'restarted',
            listen: c?.listen ?? false,
          );
        }
      case 'nsd':
        _sender.onNsd(e);
        if (e['event'] != 'resolved') emit({'event': 'nsd', ...e.cast()});
    }
  }

  Future<void> _onLaunch(Config c) async {
    _config = c;
    emit({'event': 'launch', 'role': c.role, 'peer': c.peer});
    switch (c.role) {
      case 'rx':
        // The service works without it; only its notification stays hidden.
        unawaited(
          _bg.invokeMethod<bool>(
            'ensurePermission',
            'android.permission.POST_NOTIFICATIONS',
          ),
        );
        if (c.multicastLock) {
          await _bg.invokeMethod<void>('multicastLock', true);
        }
        await _bg.invokeMethod<void>('startService');
      case 'tx':
        await _bg.invokeMethod<bool>('keepScreenOn');
        if (await _bg.invokeMethod<bool>(
              'ensurePermission',
              'android.permission.RECORD_AUDIO',
            ) !=
            true) {
          emit({'event': 'error', 'where': 'microphone denied'});
          return;
        }
        await _sender.run(c);
      case 'swipe':
        await _bg.invokeMethod<void>('removeTask');
      case 'stop':
        await _bg.invokeMethod<void>('stopService');
    }
  }
}

class SpikeApp extends StatelessWidget {
  const SpikeApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    home: Scaffold(
      appBar: AppBar(title: const Text('NearTalk F0.4 background spike')),
      body: ValueListenableBuilder(
        valueListenable: _log,
        builder: (context, lines, _) => ListView(
          padding: const EdgeInsets.all(16),
          children: [for (final l in lines.reversed) SelectableText(l)],
        ),
      ),
    ),
  );
}
