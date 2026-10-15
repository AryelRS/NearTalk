// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/app/app.dart';
import 'package:neartalk/core/result.dart';
import 'package:neartalk/core/session/session.dart';

import '../test_deps.dart';

void main() {
  testWidgets('app boots in light and dark mode', (tester) async {
    final deps = await testDependencies(tester);
    for (final brightness in Brightness.values) {
      tester.platformDispatcher.platformBrightnessTestValue = brightness;
      await tester.pumpWidget(
        NearTalkApp(open: () async => Ok(deps), startOver: () async {}),
      );
      await tester.pump();
      expect(find.text('Bienvenido a NearTalk'), findsOneWidget);
    }
    tester.platformDispatcher.clearPlatformBrightnessTestValue();
  });

  testWidgets('presence is probed only while the list is on screen', (
    tester,
  ) async {
    final deps = await testDependencies(tester);
    await tester.runAsync(() => deps.settings.update(onboardingSeen: true));
    final session = deps.session as MemorySessionManager;
    await tester.pumpWidget(
      NearTalkApp(open: () async => Ok(deps), startOver: () async {}),
    );
    await tester.pump();
    expect(session.watchingPresence, isTrue);
    expect(deps.appVisible.value, isTrue);

    // Protocol v1 §10: never in the background; TD-020: notify instead.
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    expect(session.watchingPresence, isFalse);
    expect(deps.appVisible.value, isFalse);

    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(session.watchingPresence, isTrue);
    expect(deps.appVisible.value, isTrue);
  });

  testWidgets(
    'a busy store offers retry; only a lost one offers starting over',
    (tester) async {
      var opens = 0;
      var startedOver = false;
      Result<Never> failure = const Err(StorageFailure());
      await tester.pumpWidget(
        NearTalkApp(
          open: () async {
            opens++;
            return failure;
          },
          startOver: () async => startedOver = true,
        ),
      );
      await tester.pump();
      expect(find.text('Empezar de cero'), findsNothing);
      failure = const Err(StorageFailure(permanent: true));
      await tester.tap(find.text('Reintentar'));
      await tester.pump();
      await tester.pump();
      expect(opens, 2);

      await tester.tap(find.text('Empezar de cero'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(startedOver, isFalse, reason: 'needs confirmation');
      await tester.tap(find.text('Empezar de cero'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Borrar y empezar'));
      await tester.pumpAndSettle();
      expect(startedOver, isTrue);
      expect(opens, 3);
    },
  );
}
