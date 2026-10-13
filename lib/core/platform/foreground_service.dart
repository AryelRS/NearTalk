// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:neartalk/core/policy/policy.dart';

/// Actions triggered from persistent notification buttons.
enum ForegroundAction { dnd, disconnect }

/// Information about the previous process termination (API 30+, spec §12).
@immutable
class ExitInfo {
  const ExitInfo({
    required this.reason,
    required this.description,
    required this.timestamp,
    required this.wasKilledBySystem,
  });

  /// ApplicationExitInfo reason code or -1 on legacy fallback.
  final int reason;

  /// System description or message (e.g. "OneKeyClean", "iAware LowMem").
  final String description;

  /// When the process termination occurred.
  final DateTime timestamp;

  /// Whether the process was killed forcibly by the operating system/OEM.
  final bool wasKilledBySystem;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ExitInfo &&
          runtimeType == other.runtimeType &&
          reason == other.reason &&
          description == other.description &&
          timestamp == other.timestamp &&
          wasKilledBySystem == other.wasKilledBySystem;

  @override
  int get hashCode =>
      Object.hash(reason, description, timestamp, wasKilledBySystem);
}

/// Abstract contract for the Android foreground service and system conditions.
abstract class ForegroundPlatform {
  /// Starts the foreground service with the given [state].
  Future<void> startService({required ReceiveState state});

  /// Updates the notification content with the given [state].
  Future<void> updateService({required ReceiveState state});

  /// Stops the foreground service.
  Future<void> stopService();

  /// Whether the foreground service is currently running.
  Future<bool> isServiceRunning();

  /// Checks if Android's system Do Not Disturb mode is active (OQ-011).
  Future<bool> isSystemDndActive();

  /// Checks if the device screen/keyguard is currently locked (OQ-009, ADR-0014).
  Future<bool> isScreenLocked();

  /// Queries the system for the previous process exit reason (spec §12).
  Future<ExitInfo?> getLastExitInfo();

  /// Opens the device battery optimization settings page.
  Future<void> openBatteryOptimizationSettings();

  /// Stream of user actions triggered from notification action buttons.
  Stream<ForegroundAction> get actions;

  /// Stream of service restart events (true if restarted by system via START_STICKY).
  Stream<bool> get restarts;

  /// Disposes resources.
  void dispose();
}

/// Production implementation of [ForegroundPlatform] using MethodChannel.
class MethodChannelForegroundPlatform implements ForegroundPlatform {
  MethodChannelForegroundPlatform({MethodChannel? channel, bool? isAndroid})
    : _channel =
          channel ?? const MethodChannel('org.neartalk/foreground_service'),
      _isAndroid = isAndroid ?? Platform.isAndroid {
    try {
      _channel.setMethodCallHandler(_handleMethodCall);
    } catch (_) {}
  }

  final MethodChannel _channel;

  /// Off Android every call is a no-op; tests pretend to be Android.
  final bool _isAndroid;

  final _actionsController = StreamController<ForegroundAction>.broadcast();
  final _restartsController = StreamController<bool>.broadcast();

  @override
  Stream<ForegroundAction> get actions => _actionsController.stream;

  @override
  Stream<bool> get restarts => _restartsController.stream;

  Future<dynamic> _handleMethodCall(MethodCall call) async {
    switch (call.method) {
      case 'onNotificationAction':
        final actionStr = call.arguments as String?;
        if (actionStr == 'dnd') {
          _actionsController.add(ForegroundAction.dnd);
        } else if (actionStr == 'disconnect') {
          _actionsController.add(ForegroundAction.disconnect);
        }
      case 'onServiceStarted':
        final map = call.arguments as Map<Object?, Object?>?;
        final restarted = map?['restarted'] as bool? ?? false;
        _restartsController.add(restarted);
      case 'onServiceStopped':
        break;
    }
  }

  @override
  Future<void> startService({required ReceiveState state}) async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod('startService', {'state': state.name});
    } catch (_) {}
  }

  @override
  Future<void> updateService({required ReceiveState state}) async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod('updateService', {'state': state.name});
    } catch (_) {}
  }

  @override
  Future<void> stopService() async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod('stopService');
    } catch (_) {}
  }

  @override
  Future<bool> isServiceRunning() async {
    if (!_isAndroid) return false;
    try {
      final res = await _channel.invokeMethod<bool>('isServiceRunning');
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> isSystemDndActive() async {
    if (!_isAndroid) return false;
    try {
      final res = await _channel.invokeMethod<bool>('isSystemDndActive');
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> isScreenLocked() async {
    if (!_isAndroid) return false;
    try {
      final res = await _channel.invokeMethod<bool>('isScreenLocked');
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<ExitInfo?> getLastExitInfo() async {
    if (!_isAndroid) return null;
    try {
      final map = await _channel.invokeMapMethod<String, dynamic>(
        'getLastExitInfo',
      );
      if (map == null) return null;
      final timestampMs = map['timestamp'] as int? ?? 0;
      return ExitInfo(
        reason: map['reason'] as int? ?? 0,
        description: map['description'] as String? ?? '',
        timestamp: DateTime.fromMillisecondsSinceEpoch(timestampMs),
        wasKilledBySystem: map['wasKilledBySystem'] as bool? ?? false,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> openBatteryOptimizationSettings() async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod('openBatteryOptimizationSettings');
    } catch (_) {}
  }

  @override
  void dispose() {
    _actionsController.close();
    _restartsController.close();
  }
}

/// In-memory fake implementation of [ForegroundPlatform] for unit tests.
class MemoryForegroundPlatform implements ForegroundPlatform {
  MemoryForegroundPlatform({
    bool initialRunning = false,
    this.systemDndActive = false,
    this.screenLocked = false,
    this.lastExitInfo,
  }) : _running = initialRunning;

  bool _running;
  bool systemDndActive;
  bool screenLocked;
  ExitInfo? lastExitInfo;
  ReceiveState? lastState;
  int batterySettingsOpenedCount = 0;

  final _actionsController = StreamController<ForegroundAction>.broadcast();
  final _restartsController = StreamController<bool>.broadcast();

  @override
  Stream<ForegroundAction> get actions => _actionsController.stream;

  @override
  Stream<bool> get restarts => _restartsController.stream;

  void emitAction(ForegroundAction action) {
    _actionsController.add(action);
  }

  void emitRestart(bool restarted) {
    _restartsController.add(restarted);
  }

  @override
  Future<void> startService({required ReceiveState state}) async {
    _running = true;
    lastState = state;
  }

  @override
  Future<void> updateService({required ReceiveState state}) async {
    lastState = state;
  }

  @override
  Future<void> stopService() async {
    _running = false;
  }

  @override
  Future<bool> isServiceRunning() async => _running;

  @override
  Future<bool> isSystemDndActive() async => systemDndActive;

  @override
  Future<bool> isScreenLocked() async => screenLocked;

  @override
  Future<ExitInfo?> getLastExitInfo() async => lastExitInfo;

  @override
  Future<void> openBatteryOptimizationSettings() async {
    batterySettingsOpenedCount++;
  }

  @override
  void dispose() {
    _actionsController.close();
    _restartsController.close();
  }
}
