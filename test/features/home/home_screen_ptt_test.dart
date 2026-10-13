// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/core/contacts/contacts.dart';
import 'package:neartalk/core/policy/policy.dart';
import 'package:neartalk/core/session/session.dart';
import 'package:neartalk/features/home/ui/home_screen.dart';
import 'package:neartalk/shared/widgets/ptt_button.dart';

import '../../test_app.dart';

void main() {
  final testContactAlice = Contact(
    publicKey: Uint8List.fromList(List.generate(32, (i) => i + 1)),
    deviceId: Uint8List(16),
    alias: 'Alice',
    pairingHash: Uint8List(32),
    status: PairingStatus.paired,
    since: DateTime.now(),
  );

  final testContactBob = Contact(
    publicKey: Uint8List.fromList(List.generate(32, (i) => i + 33)),
    deviceId: Uint8List(16),
    alias: 'Bob',
    pairingHash: Uint8List(32),
    status: PairingStatus.paired,
    since: DateTime.now(),
  );

  testWidgets('HomeScreen renders PttButton when contacts exist', (
    tester,
  ) async {
    final contacts = ValueNotifier<List<Contact>>([testContactAlice]);
    final receiveState = ValueNotifier(ReceiveState.available);

    await tester.pumpWidget(
      testApp(
        HomeScreen(
          contacts: contacts,
          receiveState: receiveState,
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
    expect(find.byType(PttButton), findsOneWidget);
    expect(find.text('Mantén pulsado para hablar'), findsOneWidget);
  });

  testWidgets('HomeScreen triggers onStartTransmission with selected contact', (
    tester,
  ) async {
    final contacts = ValueNotifier<List<Contact>>([
      testContactAlice,
      testContactBob,
    ]);
    final receiveState = ValueNotifier(ReceiveState.available);
    Contact? transmittedContact;
    var stopped = false;

    await tester.pumpWidget(
      testApp(
        HomeScreen(
          contacts: contacts,
          receiveState: receiveState,
          onStartTransmission: (c) {
            transmittedContact = c;
          },
          onStopTransmission: () {
            stopped = true;
          },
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

    // Default selection is first contact: Alice
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(PttButton)),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(transmittedContact?.alias, 'Alice');

    await gesture.up();
    await tester.pump(const Duration(milliseconds: 50));
    expect(stopped, isTrue);
  });

  testWidgets('HomeScreen shows incoming audio indicator in SessionReceiving', (
    tester,
  ) async {
    final contacts = ValueNotifier<List<Contact>>([testContactAlice]);
    final receiveState = ValueNotifier(ReceiveState.available);
    final sessionState = ValueNotifier<SessionState>(
      SessionReceiving(
        contact: testContactAlice,
        sessionId: 1234,
        notifyOnly: false,
      ),
    );

    await tester.pumpWidget(
      testApp(
        HomeScreen(
          contacts: contacts,
          receiveState: receiveState,
          sessionState: sessionState,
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
    expect(find.text('Escuchando a Alice…'), findsOneWidget);
    expect(find.byIcon(Icons.volume_up), findsOneWidget);
  });
}
