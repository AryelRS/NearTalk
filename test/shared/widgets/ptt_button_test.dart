// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/core/contacts/contacts.dart';
import 'package:neartalk/core/session/session.dart';
import 'package:neartalk/shared/widgets/ptt_button.dart';

import '../../test_app.dart';

void main() {
  final testContact = Contact(
    publicKey: Uint8List(32),
    deviceId: Uint8List(16),
    alias: 'Bob',
    pairingHash: Uint8List(32),
    status: PairingStatus.paired,
    since: DateTime(2026),
  );

  testWidgets('PttButton meets size >= 120 dp and shows idle state', (
    tester,
  ) async {
    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: Center(
            child: PttButton(
              sessionState: const SessionIdle(),
              contactName: 'Bob',
              onStartTransmission: () {},
              onStopTransmission: () {},
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    final size = tester.getSize(find.byType(PttButton));
    expect(size.width, greaterThanOrEqualTo(120.0));
    expect(size.height, greaterThanOrEqualTo(120.0));

    expect(find.byIcon(Icons.mic_none_outlined), findsOneWidget);
    expect(find.text('Mantén pulsado para hablar'), findsOneWidget);
  });

  testWidgets('Press-and-hold mode triggers start on down and stop on up', (
    tester,
  ) async {
    var started = false;
    var stopped = false;

    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: Center(
            child: PttButton(
              sessionState: const SessionIdle(),
              contactName: 'Bob',
              onStartTransmission: () {
                started = true;
              },
              onStopTransmission: () {
                stopped = true;
              },
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(PttButton)),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(started, isTrue);

    await gesture.up();
    await tester.pump(const Duration(milliseconds: 50));
    expect(stopped, isTrue);
  });

  testWidgets('Tap-to-talk toggle mode toggles start and stop on tap', (
    tester,
  ) async {
    var started = false;
    var stopped = false;

    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: Center(
            child: PttButton(
              sessionState: const SessionIdle(),
              contactName: 'Bob',
              toggleMode: true,
              onStartTransmission: () {
                started = true;
              },
              onStopTransmission: () {
                stopped = true;
              },
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
    expect(find.text('Toca para hablar'), findsOneWidget);

    await tester.tap(find.byType(PttButton));
    await tester.pump();
    expect(started, isTrue);

    // Switch to SessionTalking state
    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: Center(
            child: PttButton(
              sessionState: SessionTalking(
                contact: testContact,
                sessionId: 42,
                rxIndex: 1,
                mediaPort: 47110,
                remoteAddress: InternetAddress.loopbackIPv4,
              ),
              contactName: 'Bob',
              toggleMode: true,
              onStartTransmission: () {},
              onStopTransmission: () {
                stopped = true;
              },
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.mic), findsOneWidget);
    expect(find.text('1:00'), findsOneWidget); // 60s max transmission duration

    await tester.tap(find.byType(PttButton));
    await tester.pump();
    expect(stopped, isTrue);
  });

  testWidgets('Shows Connecting and Unavailable states', (tester) async {
    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: Center(
            child: PttButton(
              sessionState: SessionConnecting(
                contact: testContact,
                sessionId: 42,
              ),
              contactName: 'Bob',
              onStartTransmission: () {},
              onStopTransmission: () {},
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.hourglass_top_outlined), findsOneWidget);
    expect(find.text('Conectando…'), findsOneWidget);

    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: Center(
            child: PttButton(
              sessionState: const SessionUnavailable(),
              contactName: 'Bob',
              onStartTransmission: () {},
              onStopTransmission: () {},
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.error_outline), findsOneWidget);
    expect(find.text('No disponible'), findsOneWidget);
  });

  testWidgets(
    'Accessible under 200% text scale and across multiple screen sizes',
    (tester) async {
      for (final size in testWindowSizes) {
        await tester.binding.setSurfaceSize(size);
        await tester.pumpWidget(
          testApp(
            MediaQuery(
              data: MediaQueryData(
                size: size,
                textScaler: const TextScaler.linear(2.0),
              ),
              child: Scaffold(
                body: Center(
                  child: PttButton(
                    sessionState: const SessionIdle(),
                    contactName: 'Bob',
                    onStartTransmission: () {},
                    onStopTransmission: () {},
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();
        expect(find.byType(PttButton), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
      await tester.binding.setSurfaceSize(null);
    },
  );
}
