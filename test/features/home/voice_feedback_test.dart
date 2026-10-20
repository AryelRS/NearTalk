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
import 'package:neartalk/app/theme/status_colors.dart';
import 'package:neartalk/core/contacts/contacts.dart';
import 'package:neartalk/core/policy/policy.dart';
import 'package:neartalk/core/protocol/control.dart';
import 'package:neartalk/core/session/session.dart';
import 'package:neartalk/features/home/ui/home_screen.dart';
import 'package:neartalk/shared/widgets/contact_tile.dart';
import 'package:neartalk/shared/widgets/ptt_button.dart';
import 'package:neartalk/shared/widgets/signal_rings.dart';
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
  late StreamController<double> rxLevels;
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
    rxLevels = StreamController<double>.broadcast();
    presence = ValueNotifier({
      base64.encode(contacts.value.first.publicKey): StatusState.available,
    });
  });
  tearDown(() async {
    await levels.close();
    await rxLevels.close();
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
        receivedLevels: rxLevels.stream,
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
    'transmitter (emisor) responds to captureLevels in bars and circular halo; timer ring stays stationary',
    (tester) async {
      session.value = talking();
      await tester.pumpWidget(home());
      final tile = tester.widget<ContactTile>(find.byType(ContactTile).first);

      // Initially silent: bars level is 0, halo is not shown
      expect(find.byType(VoiceHalo), findsNothing);
      expect(find.byType(SignalRings), findsOneWidget);

      // Sound amplitude emitted from mic
      levels.add(0.75);
      await tester.pump();

      // Bars respond to level
      final visualizers = tester
          .widgetList<VoiceLevelVisualizer>(find.byType(VoiceLevelVisualizer))
          .toList();
      expect(visualizers.length, 2, reason: 'left and right mirrored bars');
      expect(visualizers[0].level, 0.75);
      expect(visualizers[1].level, 0.75);
      expect(visualizers[1].mirrored, isTrue);

      // Circular shadow/halo pulses behind the disc with sound level
      expect(find.byType(VoiceHalo), findsOneWidget);
      final halo = tester.widget<VoiceHalo>(find.byType(VoiceHalo));
      expect(halo.level, 0.75);

      // Timer ring SignalRings remains present and completely stationary
      expect(find.byType(SignalRings), findsOneWidget);

      // Visualizer and halo use onAir container color in transmission
      final BuildContext context = tester.element(find.byType(PttButton));
      final expectedColor = StatusColors.of(context).onAir.container;
      expect(visualizers[0].color, expectedColor);
      expect(halo.color, expectedColor);

      // Contact list is not rebuilt on level updates
      expect(
        tester.widget<ContactTile>(find.byType(ContactTile).first),
        same(tile),
      );
      expect(levels.hasListener, isTrue);

      // Ending session clears feedback and unsubscribes
      session.value = const SessionIdle();
      await tester.pump();
      expect(levels.hasListener, isFalse);
      expect(find.byType(VoiceLevelVisualizer), findsNothing);
      expect(find.byType(VoiceHalo), findsNothing);
      await tester.pumpAndSettle();
      expect(tester.binding.transientCallbackCount, 0);
    },
  );

  testWidgets(
    'receiver (receptor) responds to receivedLevels in bars and circular halo',
    (tester) async {
      session.value = SessionReceiving(
        contact: contacts.value[1],
        sessionId: 2,
        notifyOnly: false,
      );
      await tester.pumpWidget(home());

      // Initial silence: visualizer is present with level 0, halo not shown
      expect(find.byType(VoiceLevelVisualizer), findsNWidgets(2));
      expect(
        tester
            .widget<VoiceLevelVisualizer>(
              find.byType(VoiceLevelVisualizer).first,
            )
            .level,
        0.0,
      );
      expect(find.byType(VoiceHalo), findsNothing);

      // Sound arrives on speaker / RX
      rxLevels.add(0.8);
      await tester.pump();

      // Bars respond to sound
      final visualizers = tester
          .widgetList<VoiceLevelVisualizer>(find.byType(VoiceLevelVisualizer))
          .toList();
      expect(visualizers[0].level, 0.8);
      expect(visualizers[1].level, 0.8);

      // Circular shadow/halo pulses behind the disc with sound level
      expect(find.byType(VoiceHalo), findsOneWidget);
      final halo = tester.widget<VoiceHalo>(find.byType(VoiceHalo));
      expect(halo.level, 0.8);

      // Visualizer and halo use tertiary (receiving) color
      final BuildContext context = tester.element(find.byType(PttButton));
      final expectedColor = Theme.of(context).colorScheme.tertiary;
      expect(visualizers[0].color, expectedColor);
      expect(halo.color, expectedColor);

      // Receiver button icon and label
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

      // Ending reception resets
      session.value = const SessionIdle();
      await tester.pump();
      expect(rxLevels.hasListener, isFalse);
      expect(find.byType(VoiceLevelVisualizer), findsNothing);
      expect(find.byType(VoiceHalo), findsNothing);
    },
  );

  testWidgets(
    'receiving has no inherited TX amplitude; silent reception has no active visualizer or halo',
    (tester) async {
      session.value = talking();
      await tester.pumpWidget(home());
      levels.add(1);
      await tester.pump();

      // Switch to active voice reception without incoming amplitude yet
      session.value = SessionReceiving(
        contact: contacts.value[1],
        sessionId: 2,
        notifyOnly: false,
      );
      await tester.pump();

      // Does not inherit the 1.0 TX level
      expect(
        tester
            .widget<VoiceLevelVisualizer>(
              find.byType(VoiceLevelVisualizer).first,
            )
            .level,
        0,
      );
      expect(find.byType(VoiceHalo), findsNothing);

      // Silent reception (notifyOnly: true) disables the visualizer completely
      session.value = SessionReceiving(
        contact: contacts.value[1],
        sessionId: 2,
        notifyOnly: true,
      );
      await tester.pump();
      expect(find.byType(VoiceLevelVisualizer), findsNothing);
      expect(find.byType(VoiceHalo), findsNothing);
      expect(
        find.descendant(
          of: find.byType(PttButton),
          matching: find.byIcon(Icons.volume_up),
        ),
        findsNothing,
      );
    },
  );

  testWidgets(
    'reduced motion clears amplitude and cancels subscriptions in both directions',
    (tester) async {
      // 1. Transmitter with reduced motion
      session.value = talking();
      await tester.pumpWidget(home());
      levels.add(1);
      await tester.pump();

      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await tester.pump();

      expect(levels.hasListener, isFalse);
      expect(
        tester
            .widget<VoiceLevelVisualizer>(
              find.byType(VoiceLevelVisualizer).first,
            )
            .level,
        0,
      );
      expect(find.byType(VoiceHalo), findsNothing);

      // 2. Receiver with reduced motion
      session.value = SessionReceiving(
        contact: contacts.value.first,
        sessionId: 1,
        notifyOnly: false,
      );
      await tester.pump();
      expect(rxLevels.hasListener, isFalse);
      expect(
        tester
            .widget<VoiceLevelVisualizer>(
              find.byType(VoiceLevelVisualizer).first,
            )
            .level,
        0,
      );
      expect(find.byType(VoiceHalo), findsNothing);
    },
  );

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
          rxLevels.add(0.7);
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
