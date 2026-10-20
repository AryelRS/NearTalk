// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show SemanticsAction, SemanticsActionEvent;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/core/contacts/contacts.dart';
import 'package:neartalk/core/session/session.dart';
import 'package:neartalk/shared/widgets/ptt_button.dart';

import '../../test_app.dart';

final _bob = Contact(
  publicKey: Uint8List(32),
  deviceId: Uint8List(16),
  alias: 'Bob',
  pairingHash: Uint8List(32),
  status: PairingStatus.paired,
  since: DateTime(2026),
);

final _talking = SessionTalking(
  contact: _bob,
  sessionId: 42,
  rxIndex: 1,
  mediaPort: 47110,
  remoteAddress: InternetAddress.loopbackIPv4,
);

void main() {
  late List<String> calls;

  setUp(() => calls = []);

  Widget ptt(
    SessionState state, {
    String? name = 'Bob',
    bool blocked = false,
    bool toggleMode = false,
    bool dark = false,
  }) => testApp(
    Scaffold(
      body: Center(
        child: PttButton(
          sessionState: state,
          contactName: name,
          blocked: blocked,
          toggleMode: toggleMode,
          onStartTransmission: () => calls.add('start'),
          onStopTransmission: () => calls.add('stop'),
        ),
      ),
    ),
    dark: dark,
  );

  Finder disc() => find.descendant(
    of: find.byType(PttButton),
    matching: find.byType(InkWell),
  );

  testWidgets('the disc is at least 120 dp and says how to talk', (
    tester,
  ) async {
    await tester.pumpWidget(ptt(const SessionIdle()));
    final size = tester.getSize(disc());
    expect(size.width, greaterThanOrEqualTo(PttButton.minDiameter));
    expect(size.height, greaterThanOrEqualTo(PttButton.minDiameter));
    expect(find.byIcon(Icons.mic_none), findsOneWidget);
    expect(find.text('Mantén pulsado para hablar'), findsOneWidget);
  });

  group('press and hold', () {
    testWidgets('starts at touch-down and stops at lift', (tester) async {
      await tester.pumpWidget(ptt(const SessionIdle()));
      final gesture = await tester.startGesture(tester.getCenter(disc()));
      // No tap delay: the transmission is requested in the same frame.
      expect(calls, ['start']);
      await tester.pump(const Duration(seconds: 2));
      expect(calls, ['start'], reason: 'holding keeps talking');
      await gesture.up();
      expect(calls, ['start', 'stop']);
    });

    testWidgets('a drifting thumb keeps transmitting until it lifts', (
      tester,
    ) async {
      await tester.pumpWidget(ptt(const SessionIdle()));
      final gesture = await tester.startGesture(tester.getCenter(disc()));
      // Far beyond the 18 px tap slop that used to cancel the press.
      await gesture.moveBy(const Offset(40, 60));
      await tester.pump();
      expect(calls, ['start']);
      await gesture.up();
      expect(calls, ['start', 'stop']);
    });

    testWidgets('a second finger neither starts nor stops', (tester) async {
      await tester.pumpWidget(ptt(const SessionIdle()));
      final center = tester.getCenter(disc());
      final first = await tester.startGesture(center);
      final second = await tester.startGesture(center + const Offset(10, 0));
      await second.up();
      expect(calls, ['start']);
      await first.up();
      expect(calls, ['start', 'stop']);
    });

    testWidgets('removed while held, it stops (the lift never comes)', (
      tester,
    ) async {
      await tester.pumpWidget(ptt(const SessionIdle()));
      final gesture = await tester.startGesture(tester.getCenter(disc()));
      expect(calls, ['start']);
      // A rotation rebuilds the dock elsewhere: this button goes away.
      await tester.pumpWidget(testApp(const SizedBox()));
      expect(calls, ['start', 'stop']);
      await gesture.up();
      expect(calls, ['start', 'stop'], reason: 'no second stop');
    });

    testWidgets('releasing while connecting cancels', (tester) async {
      await tester.pumpWidget(
        ptt(SessionConnecting(contact: _bob, sessionId: 1)),
      );
      expect(find.byIcon(Icons.wifi_tethering), findsOneWidget);
      expect(find.text('Conectando…'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      final gesture = await tester.startGesture(tester.getCenter(disc()));
      expect(calls, isEmpty, reason: 'already transmitting');
      await gesture.up();
      expect(calls, ['stop']);
    });

    testWidgets('after «No disponible», pressing again retries', (
      tester,
    ) async {
      await tester.pumpWidget(ptt(const SessionUnavailable()));
      expect(find.byIcon(Icons.error_outline), findsOneWidget);
      expect(find.text('No disponible'), findsOneWidget);

      final gesture = await tester.startGesture(tester.getCenter(disc()));
      await gesture.up();
      expect(calls, ['start', 'stop']);
    });
  });

  group('tap to talk (OQ-008)', () {
    for (final (initial, next, firstAction, secondAction) in [
      (const SessionIdle(), _talking, 'start', 'stop'),
      (_talking, const SessionIdle(), 'stop', 'start'),
    ]) {
      testWidgets('lifting a touch cannot repeat accessibility $firstAction', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        try {
          tester.platformDispatcher.accessibilityFeaturesTestValue =
              const FakeAccessibilityFeatures(accessibleNavigation: true);
          addTearDown(
            tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
          );
          await tester.pumpWidget(ptt(initial, toggleMode: true));
          final gesture = await tester.startGesture(tester.getCenter(disc()));
          expect(calls, isEmpty);
          void activate() => tester.binding.performSemanticsAction(
            SemanticsActionEvent(
              type: SemanticsAction.tap,
              viewId: tester.view.viewId,
              nodeId: tester.getSemantics(find.byType(PttButton)).id,
            ),
          );
          activate();
          expect(calls, [firstAction]);
          await tester.pumpWidget(ptt(next, toggleMode: true));
          await gesture.up();
          await tester.pump();
          expect(calls, [
            firstAction,
          ], reason: 'release belongs to the same activation');
          activate();
          expect(calls, [
            firstAction,
            secondAction,
          ], reason: 'a separate activation still works');
        } finally {
          semantics.dispose();
        }
      });
    }
    testWidgets('a tap starts and a tap ends', (tester) async {
      await tester.pumpWidget(ptt(const SessionIdle(), toggleMode: true));
      expect(find.text('Toca para hablar'), findsOneWidget);
      await tester.tap(disc());
      expect(calls, ['start']);

      await tester.pumpWidget(ptt(_talking, toggleMode: true));
      await tester.tap(disc());
      expect(calls, ['start', 'stop']);
    });
  });

  testWidgets('while talking, the time left counts down', (tester) async {
    await tester.pumpWidget(ptt(_talking));
    expect(find.byIcon(Icons.mic), findsOneWidget);
    expect(find.text('Hablando'), findsOneWidget);
    expect(find.text('1:00'), findsOneWidget);

    await tester.pump(const Duration(seconds: 1));
    expect(find.text('0:59'), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
    expect(find.text('0:49'), findsOneWidget);

    // A new transmission starts from the full time again.
    await tester.pumpWidget(ptt(const SessionIdle()));
    await tester.pumpWidget(ptt(_talking));
    expect(find.text('1:00'), findsOneWidget);
  });

  group('cannot talk', () {
    for (final (name, state, blocked, contact, label) in [
      ('to a blocked contact', const SessionIdle(), true, 'Bob', 'Bloqueado'),
      (
        'while receiving',
        SessionReceiving(contact: _bob, sessionId: 1, notifyOnly: false),
        false,
        'Bob',
        'Bob está hablando',
      ),
      (
        'while asked to listen',
        SessionAsking(contact: _bob, sessionId: 1),
        false,
        'Bob',
        'Ocupado',
      ),
      ('without a contact', const SessionIdle(), false, null, 'No disponible'),
    ]) {
      testWidgets(name, (tester) async {
        await tester.pumpWidget(ptt(state, name: contact, blocked: blocked));
        expect(find.text(label), findsOneWidget);
        final gesture = await tester.startGesture(tester.getCenter(disc()));
        await gesture.up();
        expect(calls, isEmpty);
        expect(
          tester.getSemantics(find.byType(PttButton)),
          isSemantics(isButton: true, hasEnabledState: true, isEnabled: false),
        );
      });
    }
  });

  testWidgets('TalkBack hears whom and how (design.md §11)', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(ptt(const SessionIdle()));
    expect(
      tester.getSemantics(find.byType(PttButton)),
      matchesSemantics(
        label: 'Hablar con Bob',
        hint: 'Mantén pulsado para hablar',
        isButton: true,
        hasEnabledState: true,
        isEnabled: true,
        isLiveRegion: false,
      ),
    );

    await tester.pumpWidget(ptt(_talking));
    expect(
      tester.getSemantics(find.byType(PttButton)),
      matchesSemantics(
        label: 'Transmitiendo voz a Bob',
        hint: 'Suelta para terminar',
        isButton: true,
        hasEnabledState: true,
        isEnabled: true,
        isLiveRegion: true,
      ),
    );
    handle.dispose();
  });

  for (final dark in [false, true]) {
    for (final (name, state) in [
      ('idle', const SessionIdle() as SessionState),
      ('talking', _talking),
      ('unavailable', const SessionUnavailable()),
    ]) {
      testWidgets('$name meets accessibility guidelines (dark: $dark)', (
        tester,
      ) async {
        await tester.pumpWidget(ptt(state, dark: dark));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
      });
    }
  }

  testWidgets('fits every window at 200 % text', (tester) async {
    for (final size in testWindowSizes) {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      await tester.pumpWidget(ptt(_talking));
      expect(tester.takeException(), isNull, reason: '$size');
    }
    tester.view.reset();
    tester.platformDispatcher.clearTextScaleFactorTestValue();
  });
}
