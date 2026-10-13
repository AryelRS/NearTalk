// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/core/contacts/contacts.dart';
import 'package:neartalk/core/platform/foreground_service.dart';
import 'package:neartalk/core/policy/policy.dart';
import 'package:neartalk/features/home/ui/home_screen.dart';

import '../../test_app.dart';

void main() {
  final testContact = Contact(
    publicKey: Uint8List(32),
    deviceId: Uint8List(16),
    alias: 'Alice',
    pairingHash: Uint8List(32),
    status: PairingStatus.paired,
    since: DateTime.now(),
  );

  Widget buildScreen({
    ExitInfo? exitInfo,
    VoidCallback? onDismiss,
    VoidCallback? onOpenBatterySettings,
  }) {
    return testApp(
      HomeScreen(
        contacts: ValueNotifier<List<Contact>>([testContact]),
        receiveState: ValueNotifier(ReceiveState.available),
        lastExitInfo: ValueNotifier<ExitInfo?>(exitInfo),
        onDismissExitInfo: onDismiss,
        onOpenBatterySettings: onOpenBatterySettings,
        onPair: () {},
        onRename: (_, _) async => true,
        onSetReceiveState: (_) async => true,
        onToggleFavorite: (_) async => true,
        onToggleBlocked: (_) async => true,
        onUpdatePolicy: (_, _) async => true,
        onDeleteContact: (_) async => true,
      ),
    );
  }

  testWidgets('displays safe degradation banner when killed by system', (
    tester,
  ) async {
    var batterySettingsClicked = false;
    var dismissClicked = false;

    final exit = ExitInfo(
      reason: 10,
      description: 'OneKeyClean',
      timestamp: DateTime(2026, 10, 12, 14, 30),
      wasKilledBySystem: true,
    );

    await tester.pumpWidget(
      buildScreen(
        exitInfo: exit,
        onDismiss: () => dismissClicked = true,
        onOpenBatterySettings: () => batterySettingsClicked = true,
      ),
    );
    await tester.pumpAndSettle();

    // Banner is visible with warning icon
    expect(find.byIcon(Icons.battery_alert), findsOneWidget);
    expect(find.textContaining('14:30'), findsOneWidget);
    expect(find.text('Ajustes de batería'), findsOneWidget);

    // Click battery settings
    await tester.tap(find.text('Ajustes de batería'));
    await tester.pumpAndSettle();
    expect(batterySettingsClicked, isTrue);

    // Click dismiss button
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(dismissClicked, isTrue);
  });

  testWidgets('does not display banner when exit was not caused by system', (
    tester,
  ) async {
    final exit = ExitInfo(
      reason: 1,
      description: 'USER_REQUESTED',
      timestamp: DateTime(2026, 10, 12, 14, 30),
      wasKilledBySystem: false,
    );

    await tester.pumpWidget(buildScreen(exitInfo: exit));
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.battery_alert), findsNothing);
  });

  testWidgets('does not display banner when lastExitInfo is null', (
    tester,
  ) async {
    await tester.pumpWidget(buildScreen(exitInfo: null));
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.battery_alert), findsNothing);
  });
}

