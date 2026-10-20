// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:neartalk/core/policy/policy.dart';

/// Actions triggered from persistent notification buttons.
enum ForegroundAction { dnd, disconnect }

/// What an incoming-voice notification is about (TD-020): a request that
/// asks first (OQ-001) or a notify-only transmission (ADR-0014).
enum VoiceNoticeKind { ask, live }

/// Buttons of an incoming-voice notification.
enum VoiceAction { listen, reject, doNotDisturb, block }

/// An incoming-voice notification. Texts are already localized; the lock
/// screen only shows [publicText] (OQ-009).
@immutable
final class VoiceNotice {
  const VoiceNotice({
    required this.kind,
    required this.sessionId,
    required this.title,
    required this.text,
    required this.publicText,
    required this.actions,
  });

  final VoiceNoticeKind kind;
  final int sessionId;
  final String title;
  final String text;
  final String publicText;

  /// Button labels, in display order.
  final Map<VoiceAction, String> actions;
}

/// A button of a [VoiceNotice] pressed for [sessionId].
@immutable
final class VoiceActionEvent {
  const VoiceActionEvent(this.action, this.sessionId);

  final VoiceAction action;
  final int sessionId;

  @override
  bool operator ==(Object other) =>
      other is VoiceActionEvent &&
      other.action == action &&
      other.sessionId == sessionId;

  @override
  int get hashCode => Object.hash(action, sessionId);
}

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

  /// Whether a phone or VoIP call is ringing or ongoing (audio mode not
  /// normal; no permission needed). NearTalk is never louder than the
  /// system (OQ-011, spec §6, T-17).
  Future<bool> isInCall();

  /// Queries the system for the previous process exit reason (spec §12).
  Future<ExitInfo?> getLastExitInfo();

  /// Opens the device battery optimization settings page.
  Future<void> openBatteryOptimizationSettings();

  /// Stream of user actions triggered from notification action buttons.
  Stream<ForegroundAction> get actions;

  /// Stream of service restart events (true if restarted by system via START_STICKY).
  Stream<bool> get restarts;

  /// Shows (or replaces) the incoming-voice notification (TD-020).
  Future<void> showVoiceNotice(VoiceNotice notice);

  /// Removes it: the transmission or the request ended (ADR-0014).
  Future<void> clearVoiceNotice();

  /// Its buttons.
  Stream<VoiceActionEvent> get voiceActions;

  /// The screen was unlocked while the service runs (ADR-0014).
  Stream<void> get unlocks;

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

  final _voiceActionsController =
      StreamController<VoiceActionEvent>.broadcast();
  final _unlocksController = StreamController<void>.broadcast();

  @override
  Stream<VoiceActionEvent> get voiceActions => _voiceActionsController.stream;

  @override
  Stream<void> get unlocks => _unlocksController.stream;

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
      case 'onVoiceAction':
        // From Kotlin, so validated like any external input.
        final map = call.arguments as Map<Object?, Object?>?;
        final name = map?['action'];
        final sessionId = map?['sessionId'];
        final action = VoiceAction.values.where((a) => a.name == name);
        if (action.length == 1 && sessionId is int) {
          _voiceActionsController.add(
            VoiceActionEvent(action.single, sessionId),
          );
        }
      case 'onScreenUnlocked':
        _unlocksController.add(null);
    }
  }

  @override
  Future<void> showVoiceNotice(VoiceNotice notice) async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod('showVoiceNotice', {
        'kind': notice.kind.name,
        'sessionId': notice.sessionId,
        'title': notice.title,
        'text': notice.text,
        'publicText': notice.publicText,
        'actions': [
          for (final MapEntry(:key, :value) in notice.actions.entries)
            {'action': key.name, 'label': value},
        ],
      });
    } catch (_) {
      // No notification: the request is still visible inside the app.
    }
  }

  @override
  Future<void> clearVoiceNotice() async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod('clearVoiceNotice');
    } catch (_) {}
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
  Future<bool> isInCall() async {
    if (!_isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>('isInCall') ?? true;
    } catch (_) {
      return true; // unknown: assume a call, never sound over one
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
    _voiceActionsController.close();
    _unlocksController.close();
  }
}

/// In-memory fake implementation of [ForegroundPlatform] for unit tests.
class MemoryForegroundPlatform implements ForegroundPlatform {
  MemoryForegroundPlatform({
    bool initialRunning = false,
    this.systemDndActive = false,
    this.screenLocked = false,
    this.inCall = false,
    this.lastExitInfo,
  }) : _running = initialRunning;

  bool _running;
  bool systemDndActive;
  bool screenLocked;
  bool inCall;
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

  /// The notification on screen, if any.
  VoiceNotice? voiceNotice;

  final _voiceActionsController =
      StreamController<VoiceActionEvent>.broadcast();
  final _unlocksController = StreamController<void>.broadcast();

  @override
  Stream<VoiceActionEvent> get voiceActions => _voiceActionsController.stream;

  @override
  Stream<void> get unlocks => _unlocksController.stream;

  void emitVoiceAction(VoiceAction action, int sessionId) =>
      _voiceActionsController.add(VoiceActionEvent(action, sessionId));

  void emitUnlock() => _unlocksController.add(null);

  @override
  Future<void> showVoiceNotice(VoiceNotice notice) async =>
      voiceNotice = notice;

  @override
  Future<void> clearVoiceNotice() async => voiceNotice = null;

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
  Future<bool> isInCall() async => inCall;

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
    _voiceActionsController.close();
    _unlocksController.close();
  }
}
