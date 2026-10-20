// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/core/policy/policy.dart';
import 'package:neartalk/shared/widgets/receive_state_selector.dart';

import '../../test_app.dart';

void main() {
  Widget selector(
    ReceiveState current, {
    bool canReceive = true,
    ValueChanged<ReceiveState>? onChanged,
  }) => testApp(
    Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: ReceiveStateSelector(
          current: current,
          canReceive: canReceive,
          onChanged: onChanged ?? (_) {},
        ),
      ),
    ),
  );

  testWidgets('shows all states and reports a new choice', (tester) async {
    var selected = ReceiveState.available;
    final changes = <ReceiveState>[];

    await tester.pumpWidget(
      testApp(
        StatefulBuilder(
          builder: (context, setState) => Scaffold(
            body: ReceiveStateSelector(
              current: selected,
              onChanged: (s) {
                changes.add(s);
                setState(() => selected = s);
              },
            ),
          ),
        ),
      ),
    );

    for (final label in [
      'Disponible',
      'Solo favoritos',
      'No molestar',
      'Desconectado',
    ]) {
      expect(find.text(label), findsOneWidget);
    }

    await tester.tap(find.text('Solo favoritos'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('No molestar'));
    await tester.pumpAndSettle();
    expect(changes, [ReceiveState.favoritesOnly, ReceiveState.doNotDisturb]);
  });

  testWidgets('tapping the current state does nothing', (tester) async {
    final changes = <ReceiveState>[];
    await tester.pumpWidget(
      selector(ReceiveState.doNotDisturb, onChanged: changes.add),
    );
    await tester.tap(find.text('No molestar'));
    expect(changes, isEmpty);
  });

  testWidgets('selection is not color alone: icon, and TalkBack', (
    tester,
  ) async {
    await tester.pumpWidget(selector(ReceiveState.favoritesOnly));
    expect(find.byIcon(Icons.star), findsOneWidget, reason: 'filled');
    expect(find.byIcon(Icons.do_not_disturb_on_outlined), findsOneWidget);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Solo favoritos')),
      isSemantics(isSelected: true, isButton: true),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('No molestar')),
      isSemantics(isSelected: false),
    );
  });

  testWidgets('warns when it cannot receive in a receiving state', (
    tester,
  ) async {
    await tester.pumpWidget(
      selector(ReceiveState.available, canReceive: false),
    );
    expect(find.text('Sin red local para recibir'), findsOneWidget);
    expect(find.byIcon(Icons.info_outline), findsOneWidget);

    await tester.pumpWidget(selector(ReceiveState.offline, canReceive: false));
    expect(find.text('Sin red local para recibir'), findsNothing);
  });

  testWidgets('keeps a 2×2 grid when wide and at 200 % text', (tester) async {
    tester.view
      ..physicalSize = const Size(1280, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(selector(ReceiveState.available));
    double top(String label) => tester.getTopLeft(find.text(label)).dy;
    expect(top('Desconectado'), greaterThan(top('Disponible')));
    expect(top('Solo favoritos'), top('Disponible'));
    expect(top('Desconectado'), top('No molestar'));

    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(selector(ReceiveState.available));
    expect(top('No molestar'), greaterThan(top('Disponible')));
    expect(top('Solo favoritos'), top('Disponible'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('one per row on a phone at 200 %, so no word breaks', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(411, 891)
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(selector(ReceiveState.available));
    double top(String label) => tester.getTopLeft(find.text(label)).dy;
    expect(top('Solo favoritos'), greaterThan(top('Disponible')));
    expect(top('Desconectado'), greaterThan(top('No molestar')));
  });
}
