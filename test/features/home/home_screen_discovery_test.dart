// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/core/contacts/contacts.dart';
import 'package:neartalk/core/policy/policy.dart';
import 'package:neartalk/core/protocol/control.dart';
import 'package:neartalk/features/home/ui/home_screen.dart';

import '../../test_app.dart';

void main() {
  testWidgets(
    'HomeScreen shows client isolation warning banner when suspected (R-005)',
    (tester) async {
      final contacts = ValueNotifier<List<Contact>>([
        Contact(
          publicKey: Uint8List(32),
          deviceId: Uint8List(16),
          alias: 'Alice',
          pairingHash: Uint8List(32),
          status: PairingStatus.paired,
          since: DateTime.now(),
        ),
      ]);
      final receiveState = ValueNotifier(ReceiveState.available);
      final isNetworkAvailable = ValueNotifier(true);
      final clientIsolationSuspected = ValueNotifier(false);

      await tester.pumpWidget(
        testApp(
          HomeScreen(
            contacts: contacts,
            receiveState: receiveState,
            canReceiveListenable: isNetworkAvailable,
            clientIsolationSuspected: clientIsolationSuspected,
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

      // Initially not suspected
      expect(find.byIcon(Icons.wifi_find), findsNothing);

      // Suspected triggers
      clientIsolationSuspected.value = true;
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.wifi_find), findsOneWidget);
      expect(
        find.textContaining('prueba con una zona Wi-Fi portátil'),
        findsOneWidget,
      );

      // Cleared
      clientIsolationSuspected.value = false;
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.wifi_find), findsNothing);
    },
  );

  testWidgets(
    'HomeScreen reflects offline network status in receive state selector',
    (tester) async {
      final contacts = ValueNotifier<List<Contact>>([]);
      final receiveState = ValueNotifier(ReceiveState.available);
      final isNetworkAvailable = ValueNotifier(true);

      await tester.pumpWidget(
        testApp(
          HomeScreen(
            contacts: contacts,
            receiveState: receiveState,
            canReceiveListenable: isNetworkAvailable,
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

      expect(find.text('Sin red local para recibir'), findsNothing);

      isNetworkAvailable.value = false;
      await tester.pumpAndSettle();

      expect(find.text('Sin red local para recibir'), findsOneWidget);
    },
  );

  testWidgets('HomeScreen updates contact presence reactively', (tester) async {
    final key = Uint8List(32);
    final contacts = ValueNotifier<List<Contact>>([
      Contact(
        publicKey: key,
        deviceId: Uint8List(16),
        alias: 'Bob',
        pairingHash: Uint8List(32),
        status: PairingStatus.paired,
        since: DateTime.now(),
      ),
    ]);
    final receiveState = ValueNotifier(ReceiveState.available);
    final presence = ValueNotifier<Map<String, StatusState>>({});

    await tester.pumpWidget(
      testApp(
        HomeScreen(
          contacts: contacts,
          receiveState: receiveState,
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
    );

    expect(find.text('En red local'), findsNothing);

    presence.value = {base64.encode(key): StatusState.available};
    await tester.pumpAndSettle();

    expect(find.text('En red local'), findsOneWidget);
  });
}
