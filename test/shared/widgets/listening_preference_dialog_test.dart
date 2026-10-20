// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/shared/widgets/listening_preference_dialog.dart';

import '../../review_capture.dart';

void main() {
  setUpAll(loadReviewFonts);
  Widget host(Future<bool> Function(bool) onSave, {bool dark = false}) =>
      reviewApp(
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showDialog<bool>(
                context: context,
                builder: (_) =>
                    ListeningPreferenceDialog(name: 'Ana', onSave: onSave),
              ),
              child: const Text('Abrir'),
            ),
          ),
        ),
        dark: dark,
      );

  Future<void> open(
    WidgetTester tester,
    Future<bool> Function(bool) onSave, {
    bool dark = false,
  }) async {
    await tester.pumpWidget(host(onSave, dark: dark));
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
  }

  testWidgets('preselection and cancellation never write; No is explicit', (
    tester,
  ) async {
    final choices = <bool>[];
    await open(tester, (choice) async {
      choices.add(choice);
      return true;
    });
    expect(
      tester.widget<RadioGroup<bool>>(find.byType(RadioGroup<bool>)).groupValue,
      isTrue,
    );
    expect(choices, isEmpty);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(choices, isEmpty);
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('No'));
    expect(choices, isEmpty);
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(choices, [false]);
    expect(find.byType(ListeningPreferenceDialog), findsNothing);
  });

  testWidgets('failed write stays open and can be retried', (tester) async {
    var calls = 0;
    await open(tester, (_) async => ++calls > 1);
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(
      find.text('No se pudieron guardar los cambios. Inténtalo de nuevo.'),
      findsOneWidget,
    );
    expect(find.byType(ListeningPreferenceDialog), findsOneWidget);
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(find.byType(ListeningPreferenceDialog), findsNothing);
  });

  testWidgets('pending write disables repeated save and cancellation', (
    tester,
  ) async {
    final answer = Completer<bool>();
    var calls = 0;
    await open(tester, (_) {
      calls++;
      return answer.future;
    });
    await tester.tap(find.text('Guardar'));
    await tester.pump();
    expect(calls, 1);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    final cancel = tester.widget<TextButton>(
      find.widgetWithText(TextButton, 'Cancelar'),
    );
    expect(cancel.onPressed, isNull);
    answer.complete(true);
    await tester.pumpAndSettle();
    expect(find.byType(ListeningPreferenceDialog), findsNothing);
  });

  for (final dark in [false, true]) {
    testWidgets('consent fits 320x640 at 200% and is accessible: dark=$dark', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(320, 640)
        ..devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester, (_) async => true, dark: dark);
      expect(tester.takeException(), isNull);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      await captureReview(tester, 'consent-$dark');
      await tester.scrollUntilVisible(
        find.text('No'),
        120,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('No'));
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(find.byType(ListeningPreferenceDialog), findsNothing);
    });
  }
}
