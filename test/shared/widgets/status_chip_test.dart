// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/core/policy/policy.dart';
import 'package:neartalk/shared/widgets/status_chip.dart';

import '../../test_app.dart';

void main() {
  testWidgets('StatusChip renders for each ReceiveState with icon and text', (
    tester,
  ) async {
    for (final state in ReceiveState.values) {
      await tester.pumpWidget(
        testApp(
          Builder(
            builder: (context) => StatusChip.forReceiveState(context, state),
          ),
        ),
      );
      expect(find.byType(Icon), findsOneWidget);
      expect(find.byType(Text), findsOneWidget);
    }
  });
}
