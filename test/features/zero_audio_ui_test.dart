// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/core/contacts/contacts.dart';
import 'package:neartalk/core/policy/policy.dart';
import 'package:neartalk/core/session/session.dart';
import 'package:neartalk/features/home/ui/home_screen.dart';

import '../test_app.dart';

void main() {
  group('INV-002: Sin UI de reproducción diferida o persistencia', () {
    final testContact = Contact(
      publicKey: Uint8List.fromList(List.generate(32, (i) => i + 1)),
      deviceId: Uint8List(16),
      alias: 'Alice',
      pairingHash: Uint8List(32),
      status: PairingStatus.paired,
      since: DateTime.now(),
    );

    Future<void> pumpHomeWithState(
      WidgetTester tester, {
      SessionState sessionState = const SessionIdle(),
      List<Contact>? contactsList,
    }) async {
      final contacts = ValueNotifier<List<Contact>>(
        contactsList ?? [testContact],
      );
      final receiveState = ValueNotifier(ReceiveState.available);
      final sessionNotifier = ValueNotifier<SessionState>(sessionState);

      await tester.pumpWidget(
        testApp(
          HomeScreen(
            contacts: contacts,
            receiveState: receiveState,
            sessionState: sessionNotifier,
            onPair: () {},
            onRename: (_, _) async => true,
            onSetReceiveState: (_) async => true,
            onToggleFavorite: (_) async => true,
            onToggleBlocked: (_) async => true,
            onUpdatePolicy: (_, _) async => true,
            onDeleteContact: (_) async => true,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    void assertNoPlaybackControls(WidgetTester tester) {
      // 1. Prohibited Icons
      expect(find.byIcon(Icons.play_arrow), findsNothing);
      expect(find.byIcon(Icons.play_circle), findsNothing);
      expect(find.byIcon(Icons.replay), findsNothing);
      expect(find.byIcon(Icons.fast_forward), findsNothing);
      expect(find.byIcon(Icons.fast_rewind), findsNothing);
      expect(find.byIcon(Icons.download), findsNothing);

      // 2. Prohibited Sliders for playback scrubbing
      expect(find.byType(Slider), findsNothing);

      // 3. Prohibited text / semantics
      final forbiddenSubstrings = [
        'reproducir',
        'volver a escuchar',
        'escuchar de nuevo',
        'historial de voz',
        'historial de audio',
        'grabación guardada',
        'descargar audio',
        'guardar audio',
        'nota de voz',
      ];

      final allTextWidgets = tester.widgetList<Text>(find.byType(Text));
      for (final textWidget in allTextWidgets) {
        final content =
            (textWidget.data ?? textWidget.textSpan?.toPlainText() ?? '')
                .toLowerCase();
        for (final forbidden in forbiddenSubstrings) {
          expect(
            content.contains(forbidden),
            isFalse,
            reason:
                'Found forbidden audio playback text "$forbidden" in "$content"',
          );
        }
      }
    }

    testWidgets('HomeScreen in Idle state has 0 playback controls', (
      tester,
    ) async {
      await pumpHomeWithState(tester, sessionState: const SessionIdle());
      assertNoPlaybackControls(tester);
    });

    testWidgets('HomeScreen in Talking state has 0 playback controls', (
      tester,
    ) async {
      await pumpHomeWithState(
        tester,
        sessionState: SessionTalking(
          contact: testContact,
          sessionId: 1,
          rxIndex: 1,
          mediaPort: 5000,
          remoteAddress: InternetAddress.loopbackIPv4,
        ),
      );
      assertNoPlaybackControls(tester);
    });

    testWidgets('HomeScreen in Receiving state has 0 playback controls', (
      tester,
    ) async {
      await pumpHomeWithState(
        tester,
        sessionState: SessionReceiving(
          contact: testContact,
          sessionId: 1,
          notifyOnly: false,
        ),
      );
      assertNoPlaybackControls(tester);
    });

    testWidgets('HomeScreen in Asking state has 0 playback controls', (
      tester,
    ) async {
      await pumpHomeWithState(
        tester,
        sessionState: SessionAsking(contact: testContact, sessionId: 1),
      );
      assertNoPlaybackControls(tester);
    });

    testWidgets('HomeScreen with empty contacts has 0 playback controls', (
      tester,
    ) async {
      await pumpHomeWithState(tester, contactsList: []);
      assertNoPlaybackControls(tester);
    });
  });
}
