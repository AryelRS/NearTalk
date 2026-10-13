// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:neartalk/core/platform/device.dart';
import 'package:neartalk/core/platform/foreground_service.dart';
import 'package:neartalk/core/policy/policy.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'ForegroundService starts, updates notification, and stops on physical device',
    (tester) async {
      final fg = MethodChannelForegroundPlatform();

      // Check notification permission query on device (API 33+ or below)
      final hasNotifPerm = await Device.hasNotificationPermission();
      expect(hasNotifPerm, isA<bool>());

      // Start foreground service with available state
      await fg.startService(state: ReceiveState.available);
      await Future<void>.delayed(const Duration(milliseconds: 500));

      final running = await fg.isServiceRunning();
      expect(
        running,
        isTrue,
        reason: 'ForegroundService must be running after startService',
      );

      // Update to favoritesOnly
      await fg.updateService(state: ReceiveState.favoritesOnly);
      await Future<void>.delayed(const Duration(milliseconds: 200));

      // Stop service
      await fg.stopService();
      await Future<void>.delayed(const Duration(milliseconds: 500));

      final stoppedRunning = await fg.isServiceRunning();
      expect(
        stoppedRunning,
        isFalse,
        reason: 'ForegroundService must not be running after stopService',
      );

      fg.dispose();
    },
  );

  testWidgets(
    'Device conditions (DND, screen lock, exit reasons) query correctly',
    (tester) async {
      final fg = MethodChannelForegroundPlatform();

      final dnd = await fg.isSystemDndActive();
      expect(dnd, isA<bool>());

      final screenLocked = await fg.isScreenLocked();
      expect(screenLocked, isA<bool>());

      final exitInfo = await fg.getLastExitInfo();
      // exitInfo may be null if no abnormal exits occurred, or ExitInfo if killed
      if (exitInfo != null) {
        expect(exitInfo.timestamp, isNotNull);
        expect(exitInfo.wasKilledBySystem, isA<bool>());
      }

      fg.dispose();
    },
  );
}
