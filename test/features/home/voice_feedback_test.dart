// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/core/contacts/contacts.dart';
import 'package:neartalk/core/policy/policy.dart';
import 'package:neartalk/core/protocol/control.dart';
import 'package:neartalk/core/session/session.dart';
import 'package:neartalk/features/home/ui/home_screen.dart';
import 'package:neartalk/shared/widgets/contact_tile.dart';
import 'package:neartalk/shared/widgets/ptt_button.dart';
import 'package:neartalk/shared/widgets/voice_level_visualizer.dart';

import '../../test_app.dart';

void main() {
  setUpAll(() async {
    // Optional real SDK fonts for review PNGs; ordinary tests stay hermetic.
    const fontDir = String.fromEnvironment('FLUTTER_FONT_DIR');
    if (const bool.fromEnvironment('CAPTURE_UI') && fontDir.isNotEmpty) {
      for (final (family, file) in [
        ('Roboto', 'roboto-regular.ttf'),
        ('Roboto', 'roboto-medium.ttf'),
        ('Roboto', 'roboto-bold.ttf'),
        ('MaterialIcons', 'materialicons-regular.otf'),
      ]) {
        final loader = FontLoader(family);
        final bytes = await File('$fontDir/$file').readAsBytes();
        loader.addFont(Future.value(ByteData.sublistView(bytes)));
        await loader.load();
      }
    }
  });
  late ValueNotifier<List<Contact>> contacts;
  late ValueNotifier<ReceiveState> reception;
  late ValueNotifier<SessionState> session;
  late StreamController<double> levels;
  late ValueNotifier<Map<String, StatusState>> presence;
  const captureKey = ValueKey('voice-feedback-preview');

  setUp(() {
    contacts = ValueNotifier([
      for (final (i, name) in [
        (1, 'Contacto sin nombre'),
        (2, 'Oficina'),
        (3, 'Almacén'),
      ])
        Contact(
          publicKey: Uint8List(32)..[0] = i,
          deviceId: Uint8List(16),
          alias: name,
          pairingHash: Uint8List(32),
          status: PairingStatus.paired,
          since: DateTime(2026),
        ),
    ]);
    reception = ValueNotifier(ReceiveState.available);
    session = ValueNotifier(const SessionIdle());
    levels = StreamController<double>.broadcast();
    presence = ValueNotifier({
      base64.encode(contacts.value.first.publicKey): StatusState.available,
    });
  });
  tearDown(() async {
    await levels.close();
    contacts.dispose();
    reception.dispose();
    session.dispose();
    presence.dispose();
  });

  SessionTalking talking() => SessionTalking(
    contact: contacts.value.first,
    sessionId: 1,
    rxIndex: 1,
    mediaPort: 47110,
    remoteAddress: InternetAddress.loopbackIPv4,
  );

  Widget home({bool dark = false}) => testApp(
    RepaintBoundary(
      key: captureKey,
      child: HomeScreen(
        contacts: contacts,
        receiveState: reception,
        sessionState: session,
        captureLevels: levels.stream,
        presence: presence,
        onPair: () {},
        onRename: (_, _) async => true,
        onSetReceiveState: (_) async => true,
        onToggleFavorite: (_) async => true,
        onToggleBlocked: (_) async => true,
        onUpdatePolicy: (_, _) async => true,
        onDeleteContact: (_) async => true,
      ),
    ),
    dark: dark,
  );

  testWidgets(
    'real levels repaint feedback without rebuilding contacts; stop unsubscribes',
    (tester) async {
      session.value = talking();
      await tester.pumpWidget(home());
      final tile = tester.widget<ContactTile>(find.byType(ContactTile).first);
      levels.add(0.75);
      await tester.pump();
      expect(
        tester
            .widget<VoiceLevelVisualizer>(
              find.byType(VoiceLevelVisualizer).first,
            )
            .level,
        0.75,
      );
      expect(
        tester.widget<ContactTile>(find.byType(ContactTile).first),
        same(tile),
      );
      expect(levels.hasListener, isTrue);
      session.value = const SessionIdle();
      await tester.pump();
      expect(levels.hasListener, isFalse);
      expect(find.byType(VoiceLevelVisualizer), findsNothing);
      await tester.pumpAndSettle();
      expect(tester.binding.transientCallbackCount, 0);
    },
  );

  testWidgets(
    'receiving has no inherited TX amplitude; silent reception has no active visualizer',
    (tester) async {
      session.value = talking();
      await tester.pumpWidget(home());
      levels.add(1);
      await tester.pump();
      session.value = SessionReceiving(
        contact: contacts.value[1],
        sessionId: 2,
        notifyOnly: false,
      );
      await tester.pump();
      expect(
        tester
            .widget<VoiceLevelVisualizer>(
              find.byType(VoiceLevelVisualizer).first,
            )
            .level,
        0,
      );
      expect(
        find.descendant(
          of: find.byType(PttButton),
          matching: find.byIcon(Icons.volume_up),
        ),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(PttButton, 'Oficina está hablando'),
        findsOneWidget,
      );
      session.value = SessionReceiving(
        contact: contacts.value[1],
        sessionId: 2,
        notifyOnly: true,
      );
      await tester.pump();
      expect(find.byType(VoiceLevelVisualizer), findsNothing);
      expect(
        find.descendant(
          of: find.byType(PttButton),
          matching: find.byIcon(Icons.volume_up),
        ),
        findsNothing,
      );
    },
  );

  testWidgets('reduced motion clears amplitude and cancels its subscription', (
    tester,
  ) async {
    session.value = talking();
    await tester.pumpWidget(home());
    levels.add(1);
    await tester.pump();
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pump();
    expect(levels.hasListener, isFalse);
    expect(
      tester
          .widget<VoiceLevelVisualizer>(find.byType(VoiceLevelVisualizer).first)
          .level,
      0,
    );
  });

  for (final dark in [false, true]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('voice states fit small phone: dark=$dark scale=$scale', (
        tester,
      ) async {
        tester.view
          ..physicalSize = const Size(320, 640)
          ..devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final states = <String, SessionState>{
          'idle': const SessionIdle(),
          'connecting': SessionConnecting(
            contact: contacts.value.first,
            sessionId: 1,
          ),
          'transmitting': talking(),
          'receiving': SessionReceiving(
            contact: contacts.value.first,
            sessionId: 1,
            notifyOnly: false,
          ),
        };
        await tester.pumpWidget(home(dark: dark));
        for (final entry in states.entries) {
          session.value = entry.value;
          await tester.pump();
          levels.add(0.7);
          await tester.pump(const Duration(milliseconds: 300));
          expect(tester.takeException(), isNull, reason: entry.key);
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(textContrastGuideline));
          if (const bool.fromEnvironment('CAPTURE_UI')) {
            final boundary = tester.renderObject<RenderRepaintBoundary>(
              find.byKey(captureKey),
            );
            await tester.runAsync(() async {
              final image = await boundary.toImage();
              final bytes = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              image.dispose();
              final dir = Directory('build/ui-review');
              await dir.create(recursive: true);
              await File(
                '${dir.path}/${dark ? "dark" : "light"}-$scale-${entry.key}.png',
              ).writeAsBytes(bytes!.buffer.asUint8List());
            });
          }
        }
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  }
}
