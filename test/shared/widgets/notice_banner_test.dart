// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/app/theme/app_theme.dart';
import 'package:neartalk/shared/widgets/notice_banner.dart';

import '../../test_app.dart';

void main() {
  Widget banner({
    NoticeTone tone = NoticeTone.info,
    VoidCallback? onDismiss,
    VoidCallback? onAction,
    bool dark = false,
  }) => testApp(
    Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: NoticeBanner(
          tone: tone,
          icon: Icons.wifi_find,
          title: 'Título',
          message: 'Mensaje del aviso',
          onDismiss: onDismiss,
          dismissTooltip: 'Entendido',
          actions: [
            if (onAction != null)
              TextButton(onPressed: onAction, child: const Text('Acción')),
          ],
        ),
      ),
    ),
    dark: dark,
  );

  testWidgets('shows title, message, actions and dismiss', (tester) async {
    var dismissed = 0;
    var acted = 0;
    await tester.pumpWidget(
      banner(onDismiss: () => dismissed++, onAction: () => acted++),
    );
    expect(find.text('Título'), findsOneWidget);
    expect(find.text('Mensaje del aviso'), findsOneWidget);
    await tester.tap(find.text('Acción'));
    await tester.tap(find.byTooltip('Entendido'));
    expect((acted, dismissed), (1, 1));
  });

  testWidgets('without onDismiss there is no close button', (tester) async {
    await tester.pumpWidget(banner());
    expect(find.byIcon(Icons.close), findsNothing);
  });

  testWidgets('a warning uses the error container, info the secondary', (
    tester,
  ) async {
    Color background() => tester
        .widget<Material>(
          find
              .descendant(
                of: find.byType(NoticeBanner),
                matching: find.byType(Material),
              )
              .first,
        )
        .color!;
    final scheme = AppTheme.light.colorScheme;

    await tester.pumpWidget(banner(tone: NoticeTone.warning));
    expect(background(), scheme.errorContainer);
    await tester.pumpWidget(banner());
    expect(background(), scheme.secondaryContainer);
  });

  testWidgets('is announced when it appears', (tester) async {
    await tester.pumpWidget(banner());
    expect(
      tester.getSemantics(find.byType(NoticeBanner)),
      isSemantics(isLiveRegion: true),
    );
  });

  for (final dark in [false, true]) {
    for (final tone in NoticeTone.values) {
      testWidgets('${tone.name} meets accessibility guidelines (dark: $dark)', (
        tester,
      ) async {
        await tester.pumpWidget(
          banner(tone: tone, dark: dark, onDismiss: () {}, onAction: () {}),
        );
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      });
    }
  }
}
