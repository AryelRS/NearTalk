// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter/services.dart';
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
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  group('MethodChannelForegroundPlatform (the Kotlin contract)', () {
    const channel = MethodChannel('org.neartalk/foreground_service');
    late List<MethodCall> calls;
    late Object? Function(MethodCall call) answer;
    late MethodChannelForegroundPlatform platform;

    setUp(() {
      calls = [];
      answer = (_) => null;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return answer(call);
      });
      platform = MethodChannelForegroundPlatform(isAndroid: true);
    });

    tearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      platform.dispose();
    });

    test('sends the receive state by name', () async {
      await platform.startService(state: ReceiveState.favoritesOnly);
      await platform.updateService(state: ReceiveState.doNotDisturb);
      await platform.stopService();

      expect(
        [for (final c in calls) c.method],
        ['startService', 'updateService', 'stopService'],
      );
      expect(calls[0].arguments, {'state': 'favoritesOnly'});
      expect(calls[1].arguments, {'state': 'doNotDisturb'});
    });

    test('reads device conditions', () async {
      answer = (call) => switch (call.method) {
        'isSystemDndActive' => true,
        'isScreenLocked' => false,
        'isServiceRunning' => true,
        'isInCall' => true,
        _ => null,
      };
      expect(await platform.isSystemDndActive(), isTrue);
      expect(await platform.isScreenLocked(), isFalse);
      expect(await platform.isServiceRunning(), isTrue);
      expect(await platform.isInCall(), isTrue);
    });

    test('parses the previous exit (spec §12)', () async {
      answer = (_) => {
        'reason': 10,
        'description': 'OneKeyClean',
        'timestamp': DateTime.utc(2026, 10, 12, 14, 30).millisecondsSinceEpoch,
        'wasKilledBySystem': true,
      };
      final exit = await platform.getLastExitInfo();
      expect(exit, isNotNull);
      expect(exit!.reason, 10);
      expect(exit.description, 'OneKeyClean');
      expect(exit.wasKilledBySystem, isTrue);
      expect(exit.timestamp.toUtc(), DateTime.utc(2026, 10, 12, 14, 30));
    });

    test('a missing exit or missing fields never throw', () async {
      expect(await platform.getLastExitInfo(), isNull);

      answer = (_) => <String, Object?>{};
      final exit = await platform.getLastExitInfo();
      expect(exit!.wasKilledBySystem, isFalse, reason: 'safe default');
      expect(exit.description, isEmpty);
    });

    test('platform errors degrade to safe answers', () async {
      answer = (_) => throw PlatformException(code: 'unavailable');
      await platform.startService(state: ReceiveState.available);
      expect(await platform.isServiceRunning(), isFalse);
      expect(
        await platform.isSystemDndActive(),
        isFalse,
        reason: 'the receiver policy still applies its own state',
      );
      expect(await platform.isScreenLocked(), isFalse);
      expect(
        await platform.isInCall(),
        isTrue,
        reason: 'unknown counts as a call: never sound over one (TD-025)',
      );
      expect(await platform.getLastExitInfo(), isNull);
    });

    test(
      'notification buttons arrive as actions; unknown ones are ignored',
      () async {
        final actions = <ForegroundAction>[];
        final restarts = <bool>[];
        final subscriptions = [
          platform.actions.listen(actions.add),
          platform.restarts.listen(restarts.add),
        ];
        addTearDown(() async {
          for (final s in subscriptions) {
            await s.cancel();
          }
        });

        Future<void> fromKotlin(String method, Object? arguments) =>
            messenger.handlePlatformMessage(
              channel.name,
              channel.codec.encodeMethodCall(MethodCall(method, arguments)),
              (_) {},
            );

        await fromKotlin('onNotificationAction', 'dnd');
        await fromKotlin('onNotificationAction', 'disconnect');
        await fromKotlin('onNotificationAction', 'unexpected');
        await fromKotlin('onServiceStarted', {'restarted': true});
        await pumpEventQueue();

        expect(actions, [ForegroundAction.dnd, ForegroundAction.disconnect]);
        expect(restarts, [true]);
      },
    );

    test('a voice notice goes out with its texts and buttons', () async {
      await platform.showVoiceNotice(
        const VoiceNotice(
          kind: VoiceNoticeKind.live,
          sessionId: 42,
          title: 'Ana está hablando',
          text: 'Pulsa Escuchar',
          publicText: 'Un contacto quiere hablar',
          actions: {
            VoiceAction.listen: 'Escuchar',
            VoiceAction.block: 'Bloquear',
          },
        ),
      );
      await platform.clearVoiceNotice();

      expect(
        [for (final c in calls) c.method],
        ['showVoiceNotice', 'clearVoiceNotice'],
      );
      expect(calls[0].arguments, {
        'kind': 'live',
        'sessionId': 42,
        'title': 'Ana está hablando',
        'text': 'Pulsa Escuchar',
        'publicText': 'Un contacto quiere hablar',
        'actions': [
          {'action': 'listen', 'label': 'Escuchar'},
          {'action': 'block', 'label': 'Bloquear'},
        ],
      });
    });

    test('voice buttons and unlocks arrive; malformed ones do not', () async {
      final actions = <VoiceActionEvent>[];
      var unlocks = 0;
      final subscriptions = [
        platform.voiceActions.listen(actions.add),
        platform.unlocks.listen((_) => unlocks++),
      ];
      addTearDown(() async {
        for (final s in subscriptions) {
          await s.cancel();
        }
      });

      Future<void> fromKotlin(String method, Object? arguments) =>
          messenger.handlePlatformMessage(
            channel.name,
            channel.codec.encodeMethodCall(MethodCall(method, arguments)),
            (_) {},
          );

      await fromKotlin('onVoiceAction', {'action': 'listen', 'sessionId': 7});
      await fromKotlin('onVoiceAction', {'action': 'block', 'sessionId': 8});
      await fromKotlin('onVoiceAction', {'action': 'explode', 'sessionId': 9});
      await fromKotlin('onVoiceAction', {'action': 'reject'});
      await fromKotlin('onVoiceAction', 'listen');
      await fromKotlin('onScreenUnlocked', null);
      await pumpEventQueue();

      expect(actions, const [
        VoiceActionEvent(VoiceAction.listen, 7),
        VoiceActionEvent(VoiceAction.block, 8),
      ]);
      expect(unlocks, 1);
    });

    test('off Android nothing reaches the channel', () async {
      final desktop = MethodChannelForegroundPlatform(isAndroid: false);
      addTearDown(desktop.dispose);
      await desktop.startService(state: ReceiveState.available);
      expect(await desktop.isSystemDndActive(), isFalse);
      expect(await desktop.isInCall(), isFalse);
      expect(calls, isEmpty);
    });
  });

  group('AppDependencies and the foreground service', () {
    late Directory dir;
    late FakeKeystore keystore;
    late MemoryForegroundPlatform fg;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('neartalk_fg_test');
      keystore = FakeKeystore();
      fg = MemoryForegroundPlatform();
    });

    tearDown(() => dir.delete(recursive: true));

    Future<AppDependencies> open() async {
      final opened = await AppDependencies.open(
        SecureStore(dir, keystore),
        foregroundPlatform: fg,
        discovery: MemoryPeerDiscovery(),
        session: MemorySessionManager(),
      );
      final deps = (opened as Ok<AppDependencies>).value;
      addTearDown(deps.dispose);
      return deps;
    }

    test('the service follows the receive state', () async {
      final deps = await open();
      expect(await fg.isServiceRunning(), isTrue, reason: 'available at boot');
      expect(fg.lastState, ReceiveState.available);

      await deps.settings.update(receiveState: ReceiveState.doNotDisturb);
      expect(fg.lastState, ReceiveState.doNotDisturb);

      await deps.settings.update(receiveState: ReceiveState.offline);
      expect(await fg.isServiceRunning(), isFalse);

      await deps.settings.update(receiveState: ReceiveState.favoritesOnly);
      expect(await fg.isServiceRunning(), isTrue);
      expect(fg.lastState, ReceiveState.favoritesOnly);
    });

    test('no service at boot when the saved state is offline', () async {
      final first = await open();
      await first.settings.update(receiveState: ReceiveState.offline);
      fg = MemoryForegroundPlatform();

      await open();
      expect(await fg.isServiceRunning(), isFalse);
    });

    test('notification buttons change the saved receive state', () async {
      final deps = await open();

      fg.emitAction(ForegroundAction.dnd);
      await pumpEventQueue();
      await deps.settings.update(); // waits for the queued write
      expect(deps.settings.receiveState.value, ReceiveState.doNotDisturb);

      fg.emitAction(ForegroundAction.disconnect);
      await pumpEventQueue();
      await deps.settings.update();
      expect(deps.settings.receiveState.value, ReceiveState.offline);
      expect(await fg.isServiceRunning(), isFalse);
    });

    test('the previous system kill is offered once, then dismissed', () async {
      fg.lastExitInfo = ExitInfo(
        reason: 10,
        description: 'OneKeyClean',
        timestamp: DateTime(2026, 10, 12, 14, 30),
        wasKilledBySystem: true,
      );
      final deps = await open();
      expect(deps.lastExitInfo.value?.wasKilledBySystem, isTrue);
      deps.dismissLastExitInfo();
      expect(deps.lastExitInfo.value, isNull);
    });
  });

  test(
    'receiver policy reads lock screen, system DND and calls (OQ-011)',
    () async {
      final fg = MemoryForegroundPlatform(
        systemDndActive: true,
        screenLocked: true,
      );
      var canNotify = false;
      final conditions = await readDeviceConditions(
        fg,
        canNotifyVoice: () async => canNotify,
      );
      expect(conditions.systemDoNotDisturb, isTrue);
      expect(conditions.screenLocked, isTrue);
      expect(conditions.inPhoneCall, isFalse);
      expect(conditions.canNotifyVoice, isFalse);

      fg
        ..systemDndActive = false
        ..screenLocked = false
        ..inCall = true;
      canNotify = true;
      final later = await readDeviceConditions(
        fg,
        canNotifyVoice: () async => canNotify,
      );
      expect(
        later.systemDoNotDisturb,
        isFalse,
        reason: 'read on every request',
      );
      expect(later.screenLocked, isFalse);
      expect(
        later.inPhoneCall,
        isTrue,
        reason: 'calls reach the policy (TD-025)',
      );
      expect(
        later.canNotifyVoice,
        isTrue,
        reason: 'read afresh after settings change',
      );
    },
  );
}
