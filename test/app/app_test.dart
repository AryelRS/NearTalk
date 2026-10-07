// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/app/app.dart';

void main() {
  testWidgets('app boots in light and dark mode', (tester) async {
    for (final brightness in Brightness.values) {
      tester.platformDispatcher.platformBrightnessTestValue = brightness;
      await tester.pumpWidget(const NearTalkApp());
      expect(find.text('NearTalk'), findsOneWidget);
    }
    tester.platformDispatcher.clearPlatformBrightnessTestValue();
  });

  testWidgets('bootstrap screen survives 200% text scale', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    await tester.pumpWidget(const NearTalkApp());
    expect(tester.takeException(), isNull);
    tester.platformDispatcher.clearTextScaleFactorTestValue();
  });
}
