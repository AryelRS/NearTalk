// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/app/app.dart';
import 'package:neartalk/features/home/ui/home_screen.dart';
import 'package:neartalk/features/onboarding/ui/onboarding_screen.dart';

import '../test_app.dart';

void main() {
  testWidgets('onboarding continues to home', (tester) async {
    await tester.pumpWidget(const NearTalkApp());
    expect(find.text('Bienvenido a NearTalk'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Continuar'), 100);
    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();

    expect(find.text('Aún no tienes contactos'), findsOneWidget);
    expect(find.text('Bienvenido a NearTalk'), findsNothing);
  });

  final screens = <String, Widget>{
    'onboarding': OnboardingScreen(onContinue: () {}),
    'home': const HomeScreen(),
  };

  screens.forEach((name, screen) {
    for (final size in testWindowSizes) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('$name fits ${size.width.toInt()}x${size.height.toInt()} '
            'at ${scale}x text', (tester) async {
          tester.view
            ..physicalSize = size
            ..devicePixelRatio = 1;
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.view.reset);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

          await tester.pumpWidget(testApp(screen));
          expect(tester.takeException(), isNull);
        });
      }
    }

    for (final dark in [false, true]) {
      testWidgets('$name meets accessibility guidelines (dark: $dark)', (
        tester,
      ) async {
        await tester.pumpWidget(testApp(screen, dark: dark));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
      });
    }
  });
}
