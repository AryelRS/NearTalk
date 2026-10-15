// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter/services.dart';

/// An IPv4 network of a Wi-Fi or hotspot interface.
typedef LocalNetwork = ({
  String interface,
  InternetAddress address,
  int prefixLength,
});

/// The device facts behind `DeviceChannel.kt`.
abstract final class Device {
  static const _channel = MethodChannel('org.neartalk/device');

  /// IPv4 networks of the Wi-Fi client and hotspot interfaces.
  static Future<List<LocalNetwork>> localNetworks() async {
    final list =
        await _channel.invokeListMethod<Map<Object?, Object?>>(
          'localNetworks',
        ) ??
        [];
    return [
      for (final n in list)
        (
          interface: n['interface'] as String,
          address: InternetAddress(n['address'] as String),
          prefixLength: n['prefixLength'] as int,
        ),
    ];
  }

  /// Keeps the window out of screenshots and recents (FLAG_SECURE).
  static Future<void> setSecure(bool secure) =>
      _channel.invokeMethod('setSecure', secure);

  /// Keeps the screen on (FLAG_KEEP_SCREEN_ON); the test driver uses it.
  static Future<void> keepScreenOn(bool on) =>
      _channel.invokeMethod('keepScreenOn', on);

  /// The app's page in the system settings (permissions denied for good).
  static Future<void> openAppSettings() =>
      _channel.invokeMethod('openAppSettings');

  /// Checks if the RECORD_AUDIO permission is currently granted.
  static Future<bool> hasRecordAudioPermission() async {
    if (!Platform.isAndroid) return true;
    try {
      final res = await _channel.invokeMethod<bool>('hasRecordAudioPermission');
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Requests the RECORD_AUDIO permission at runtime.
  static Future<bool> requestRecordAudioPermission() async {
    if (!Platform.isAndroid) return true;
    try {
      final res = await _channel.invokeMethod<bool>(
        'requestRecordAudioPermission',
      );
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Checks if POST_NOTIFICATIONS permission is currently granted (API 33+).
  static Future<bool> hasNotificationPermission() async {
    if (!Platform.isAndroid) return true;
    try {
      final res = await _channel.invokeMethod<bool>(
        'hasNotificationPermission',
      );
      return res ?? true;
    } catch (_) {
      return true;
    }
  }

  /// Whether the incoming-voice channel can show a notification (TD-022).
  /// Unknown capability fails closed; this never requests a permission.
  static Future<bool> canNotifyVoice() async {
    if (!Platform.isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>('canNotifyVoice') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Requests POST_NOTIFICATIONS permission at runtime (API 33+).
  static Future<bool> requestNotificationPermission() async {
    if (!Platform.isAndroid) return true;
    try {
      final res = await _channel.invokeMethod<bool>(
        'requestNotificationPermission',
      );
      return res ?? false;
    } catch (_) {
      return false;
    }
  }
}

/// The runtime permissions the UI asks for in context (spec §12), as plain
/// functions: [Device] on Android, scripted answers in widget tests.
final class RuntimePermissions {
  const RuntimePermissions({
    this.hasMicrophone = Device.hasRecordAudioPermission,
    this.requestMicrophone = Device.requestRecordAudioPermission,
    this.hasNotifications = Device.hasNotificationPermission,
    this.requestNotifications = Device.requestNotificationPermission,
    this.openSettings = Device.openAppSettings,
  });

  final Future<bool> Function() hasMicrophone;
  final Future<bool> Function() requestMicrophone;
  final Future<bool> Function() hasNotifications;
  final Future<bool> Function() requestNotifications;
  final Future<void> Function() openSettings;
}

/// Whether [target] is a host of one of [networks]: same subnet, and not its
/// network or broadcast address (protocol v1 §4.3, §7.1, T-29).
bool inLocalSubnet(InternetAddress target, List<LocalNetwork> networks) {
  if (target.type != InternetAddressType.IPv4) return false;
  final host = _toInt(target);
  for (final n in networks) {
    if (n.prefixLength < 1 || n.prefixLength > 30) continue;
    final mask = (0xFFFFFFFF << (32 - n.prefixLength)) & 0xFFFFFFFF;
    final network = _toInt(n.address) & mask;
    final broadcast = network | (~mask & 0xFFFFFFFF);
    if (host & mask == network && host != network && host != broadcast) {
      return true;
    }
  }
  return false;
}

int _toInt(InternetAddress a) =>
    a.rawAddress.fold(0, (value, byte) => value << 8 | byte);
