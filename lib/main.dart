// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:neartalk/app/app.dart';
import 'package:neartalk/core/logging/log.dart';

/// Composition root (ADR-0004): services and repositories are created here
/// and passed down explicitly. Nothing else constructs app-wide dependencies.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Unhandled errors are logged by type only and never leave the device
  // (architecture.md §11–12).
  FlutterError.onError = (details) {
    if (!kReleaseMode) FlutterError.presentError(details);
    Log.error('flutter', 'unhandled framework error', details.exception);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    Log.error('platform', 'unhandled async error', error);
    return true;
  };
  runApp(const NearTalkApp());
}
