// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/app/app.dart';
import 'package:neartalk/core/result.dart';
import 'package:neartalk/features/settings/ui/listening_settings_screen.dart';

import '../test_deps.dart';

void main() {
  testWidgets('home opens voice settings and restores visibility on return', (
    tester,
  ) async {
    final deps = await testDependencies(tester);
    await tester.runAsync(() => deps.settings.update(onboardingSeen: true));
    await tester.pumpWidget(
      NearTalkApp(open: () async => Ok(deps), startOver: () async {}),
    );
    await tester.pumpAndSettle();
    expect(deps.appVisible.value, isTrue);
    await tester.tap(find.byTooltip('Ajustes de voz'));
    await tester.pumpAndSettle();
    expect(find.byType(ListeningSettingsScreen), findsOneWidget);
    expect(deps.appVisible.value, isFalse);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.byType(ListeningSettingsScreen), findsNothing);
    expect(deps.appVisible.value, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
