// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/foundation.dart';

enum LogLevel { debug, info, warning, error }

/// The only logger in NearTalk (architecture.md §12). Callers pass static,
/// non-sensitive messages: never audio, keys, nonces, payloads, QR contents,
/// public keys, contact names or IP addresses.
abstract final class Log {
  /// Lowest level that is emitted. Release builds keep warnings and errors only.
  static LogLevel threshold = kReleaseMode ? LogLevel.warning : LogLevel.debug;

  /// Destination, replaceable in tests.
  static void Function(String line) sink = debugPrint;

  static void debug(String tag, String message) =>
      _emit(LogLevel.debug, tag, message);
  static void info(String tag, String message) =>
      _emit(LogLevel.info, tag, message);
  static void warning(String tag, String message) =>
      _emit(LogLevel.warning, tag, message);

  /// Logs only the error's runtime type: exception messages may embed data.
  static void error(String tag, String message, [Object? error]) => _emit(
    LogLevel.error,
    tag,
    error == null ? message : '$message (${error.runtimeType})',
  );

  static void _emit(LogLevel level, String tag, String message) {
    if (level.index < threshold.index) return;
    sink('[${level.name}] $tag: $message');
  }
}
