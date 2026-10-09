// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/core/result.dart';
import 'package:neartalk/shared/ui_state.dart';
import 'package:neartalk/shared/widgets/state_view.dart';

import '../../test_app.dart';

Widget _view(
  UiState<String> state, {
  VoidCallback? onRetry,
  VoidCallback? onPermissionAction,
}) => testApp(
  Scaffold(
    body: StateView<String>(
      state: state,
      builder: (_, data) => Text('data: $data'),
      onRetry: onRetry,
      onPermissionAction: onPermissionAction,
    ),
  ),
);

void main() {
  final expectations = <UiState<String>, List<String>>{
    const Loading(): [],
    const Success('x'): ['data: x'],
    const Empty(): ['Nada por aquí todavía'],
    const Failed(UnexpectedFailure('test')): ['Algo salió mal'],
    const Offline(): ['Sin red local'],
    const Offline(data: 'cached'): ['Sin red local', 'data: cached'],
    const PermissionDenied(AppPermission.microphone): [
      'Falta el permiso de micrófono',
    ],
    const Partial('p', [NetworkFailure()]): [
      'Parte de la información no está disponible.',
      'data: p',
    ],
  };

  expectations.forEach((state, texts) {
    testWidgets('renders ${state.runtimeType} ${texts.join(' / ')}', (
      tester,
    ) async {
      await tester.pumpWidget(_view(state));
      for (final text in texts) {
        expect(find.text(text), findsOneWidget);
      }
      if (state is Loading) {
        expect(find.bySemanticsLabel('Cargando'), findsOneWidget);
      }
      await expectLater(tester, meetsGuideline(textContrastGuideline));
    });
  });

  testWidgets('retry and permission actions call back', (tester) async {
    var retried = 0, asked = 0;
    await tester.pumpWidget(
      _view(const Failed(UnexpectedFailure('x')), onRetry: () => retried++),
    );
    await tester.tap(find.text('Reintentar'));
    expect(retried, 1);

    await tester.pumpWidget(
      _view(
        const PermissionDenied(AppPermission.camera, permanently: true),
        onPermissionAction: () => asked++,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Abrir ajustes'));
    expect(asked, 1);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  });

  testWidgets('state changes do not animate when motion is reduced', (
    tester,
  ) async {
    Duration duration() =>
        tester.widget<AnimatedSwitcher>(find.byType(AnimatedSwitcher)).duration;

    await tester.pumpWidget(_view(const Empty()));
    expect(duration(), Durations.short4);

    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(_view(const Loading()));
    expect(duration(), Duration.zero);
  });

  test('failures map to the state the user should see', () {
    expect(
      UiState<int>.fromFailure(const NetworkFailure()),
      isA<Offline<int>>(),
    );
    expect(
      UiState<int>.fromFailure(
        const PermissionFailure(AppPermission.camera, permanently: true),
      ),
      isA<PermissionDenied<int>>().having(
        (s) => s.permanently,
        'permanently',
        true,
      ),
    );
    expect(
      UiState<int>.fromFailure(const UnexpectedFailure('x')),
      isA<Failed<int>>(),
    );
    expect(
      UiState<int>.fromFailure(const StorageFailure()),
      isA<Failed<int>>(),
    );
  });
}
