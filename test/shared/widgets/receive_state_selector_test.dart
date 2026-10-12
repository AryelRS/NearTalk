// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/core/policy/policy.dart';
import 'package:neartalk/shared/widgets/receive_state_selector.dart';

import '../../test_app.dart';

void main() {
  testWidgets('ReceiveStateSelector shows all states and invokes callback', (
    tester,
  ) async {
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

    expect(find.text('Disponible'), findsOneWidget);
    expect(find.text('Solo favoritos'), findsOneWidget);
    expect(find.text('No molestar'), findsOneWidget);
    expect(find.text('Desconectado'), findsOneWidget);

    await tester.tap(find.text('Solo favoritos'));
    await tester.pumpAndSettle();
    expect(changes, [ReceiveState.favoritesOnly]);

    await tester.tap(find.text('No molestar'));
    await tester.pumpAndSettle();
    expect(changes, [ReceiveState.favoritesOnly, ReceiveState.doNotDisturb]);
  });

  testWidgets(
    'shows connectivity warning when canReceive is false and state is available',
    (tester) async {
      await tester.pumpWidget(
        testApp(
          Scaffold(
            body: ReceiveStateSelector(
              current: ReceiveState.available,
              canReceive: false,
              onChanged: (_) {},
            ),
          ),
        ),
      );

      expect(find.text('Sin red local para recibir'), findsOneWidget);
      expect(find.byIcon(Icons.info_outline), findsOneWidget);
    },
  );

  testWidgets('does not show connectivity warning in offline state', (
    tester,
  ) async {
    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: ReceiveStateSelector(
            current: ReceiveState.offline,
            canReceive: false,
            onChanged: (_) {},
          ),
        ),
      ),
    );

    expect(find.text('Sin red local para recibir'), findsNothing);
  });
}
