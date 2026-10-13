// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/app/dependencies.dart';
import 'package:neartalk/core/platform/foreground_service.dart';
import 'package:neartalk/core/policy/policy.dart';
import 'package:neartalk/core/result.dart';
import 'package:neartalk/core/session/session.dart';
import 'package:neartalk/core/storage/secure_store.dart';
import 'package:neartalk/core/transport/discovery.dart';

import '../fake_keystore.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('MemoryForegroundPlatform', () {
    test('tracks service running state and updates', () async {
      final fg = MemoryForegroundPlatform();
      expect(await fg.isServiceRunning(), isFalse);

      await fg.startService(state: ReceiveState.available);
      expect(await fg.isServiceRunning(), isTrue);
      expect(fg.lastState, ReceiveState.available);

      await fg.updateService(state: ReceiveState.favoritesOnly);
      expect(fg.lastState, ReceiveState.favoritesOnly);

      await fg.stopService();
      expect(await fg.isServiceRunning(), isFalse);
    });

    test('emits notification actions and restart events', () async {
      final fg = MemoryForegroundPlatform();

      final actions = <ForegroundAction>[];
      final sub = fg.actions.listen(actions.add);

      fg.emitAction(ForegroundAction.dnd);
      fg.emitAction(ForegroundAction.disconnect);
      await pumpEventQueue();

      expect(actions, [ForegroundAction.dnd, ForegroundAction.disconnect]);
      await sub.cancel();
    });

    test('reports system DND and screen lock conditions', () async {
      final fg = MemoryForegroundPlatform(
        systemDndActive: true,
        screenLocked: true,
        lastExitInfo: ExitInfo(
          reason: 10,
          description: 'OneKeyClean',
          timestamp: DateTime(2026, 10, 12, 14, 30),
          wasKilledBySystem: true,
        ),
      );

      expect(await fg.isSystemDndActive(), isTrue);
      expect(await fg.isScreenLocked(), isTrue);
      final exit = await fg.getLastExitInfo();
      expect(exit?.wasKilledBySystem, isTrue);
      expect(exit?.description, 'OneKeyClean');

      await fg.openBatteryOptimizationSettings();
      expect(fg.batterySettingsOpenedCount, 1);
    });
  });

  group('Foreground service integration with AppDependencies', () {
    late Directory tempDir;
    late SecureStore store;
    late MemoryForegroundPlatform fg;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('neartalk_fg_test');
      store = SecureStore(tempDir, FakeKeystore());
      fg = MemoryForegroundPlatform();
    });

    tearDown(() async {
      try {
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      } catch (_) {}
    });

    test('synchronizes service lifecycle with receive state', () async {
      final depsResult = await AppDependencies.open(
        store,
        foregroundPlatform: fg,
        discovery: MemoryPeerDiscovery(),
        session: MemorySessionManager(),
      );
      expect(depsResult, isA<Ok<AppDependencies>>());
      final deps = (depsResult as Ok<AppDependencies>).value;

      // Initial state is available: service started
      expect(await fg.isServiceRunning(), isTrue);
      expect(fg.lastState, ReceiveState.available);

      // Transition to DND
      await deps.settings.update(receiveState: ReceiveState.doNotDisturb);
      expect(fg.lastState, ReceiveState.doNotDisturb);

      // Transition to Offline
      await deps.settings.update(receiveState: ReceiveState.offline);
      expect(await fg.isServiceRunning(), isFalse);

      deps.dispose();
    });

    test('notification action buttons update settings state', () async {
      final depsResult = await AppDependencies.open(
        store,
        foregroundPlatform: fg,
        discovery: MemoryPeerDiscovery(),
        session: MemorySessionManager(),
      );
      final deps = (depsResult as Ok<AppDependencies>).value;

      // Notification action: DND
      fg.emitAction(ForegroundAction.dnd);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(deps.settings.receiveState.value, ReceiveState.doNotDisturb);

      // Notification action: Disconnect
      fg.emitAction(ForegroundAction.disconnect);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(deps.settings.receiveState.value, ReceiveState.offline);

      deps.dispose();
    });

    test('reads system conditions through foreground platform', () async {
      fg.systemDndActive = true;
      fg.screenLocked = true;
      final depsResult = await AppDependencies.open(
        store,
        foregroundPlatform: fg,
        discovery: MemoryPeerDiscovery(),
        session: MemorySessionManager(),
      );
      final deps = (depsResult as Ok<AppDependencies>).value;

      expect(await deps.foreground.isSystemDndActive(), isTrue);
      expect(await deps.foreground.isScreenLocked(), isTrue);

      deps.dispose();
    });
  });
}
