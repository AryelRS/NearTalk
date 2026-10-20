// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/core/contacts/contacts.dart';
import 'package:neartalk/core/policy/policy.dart';
import 'package:neartalk/features/settings/ui/listening_settings_screen.dart';
import 'package:neartalk/shared/widgets/listening_preference_dialog.dart';

import '../../review_capture.dart';

Contact contact(
  String name, {
  ContactPolicy policy = const ContactPolicy(),
  PairingStatus status = PairingStatus.paired,
}) => Contact(
  publicKey: Uint8List(32),
  deviceId: Uint8List(16),
  alias: name,
  pairingHash: Uint8List(32),
  status: status,
  since: DateTime(2026),
  policy: policy,
);

void main() {
  setUpAll(loadReviewFonts);
  testWidgets(
    'lists exact pairs and retains mixed permissions and blocked peers',
    (tester) async {
      final contacts = ValueNotifier([
        contact(
          'Always',
          policy: const ContactPolicy(
            liveVoice: LiveVoice.allow,
            lockedScreen: LockedScreenOutput.speaker,
            blocked: true,
            favorite: true,
          ),
        ),
        contact('Ask'),
        contact(
          'Mixed',
          policy: const ContactPolicy(liveVoice: LiveVoice.allow),
        ),
        contact('Pending', status: PairingStatus.pending),
        contact('Removed', status: PairingStatus.unpaired),
      ]);
      addTearDown(contacts.dispose);
      await tester.pumpWidget(
        reviewApp(
          ListeningSettingsScreen(
            contacts: contacts,
            onSetAlwaysListen: (_, _) async => true,
          ),
        ),
      );
      expect(find.text('Always'), findsOneWidget);
      expect(find.byIcon(Icons.block), findsOneWidget);
      expect(find.text('Pending'), findsNothing);
      expect(find.text('Removed'), findsNothing);
      await tester.scrollUntilVisible(find.text('Mixed'), 200);
      expect(find.text('Ask'), findsOneWidget);
      expect(find.text('Mixed'), findsOneWidget);
      contacts.value = [];
      await tester.pumpAndSettle();
      expect(find.byType(ListTile), findsNothing);
    },
  );

  testWidgets(
    'menu requests explicit confirmation before changing either pair',
    (tester) async {
      final contacts = ValueNotifier([contact('Ana')]);
      addTearDown(contacts.dispose);
      final saved = <bool>[];
      await tester.pumpWidget(
        reviewApp(
          ListeningSettingsScreen(
            contacts: contacts,
            onSetAlwaysListen: (_, value) async {
              saved.add(value);
              return true;
            },
          ),
        ),
      );
      for (final value in [true, false]) {
        await tester.tap(find.byType(PopupMenuButton<bool>));
        await tester.pumpAndSettle();
        await tester.tap(find.byType(PopupMenuItem<bool>).at(value ? 0 : 1));
        await tester.pumpAndSettle();
        final dialog = tester.widget<ListeningPreferenceDialog>(
          find.byType(ListeningPreferenceDialog),
        );
        expect(dialog.initialAlwaysListen, value);
        expect(saved, isEmpty);
        Navigator.of(
          tester.element(find.byType(ListeningPreferenceDialog)),
        ).pop();
        await tester.pumpAndSettle();
      }
    },
  );

  for (final dark in [false, true]) {
    testWidgets('accessible ${dark ? 'dark' : 'light'} at 200 percent', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final semantics = tester.ensureSemantics();

      final contacts = ValueNotifier([
        contact(
          'A long contact name that wraps',
          policy: const ContactPolicy(blocked: true),
        ),
      ]);
      addTearDown(contacts.dispose);
      await tester.pumpWidget(
        reviewApp(
          Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(2)),
              child: ListeningSettingsScreen(
                contacts: contacts,
                onSetAlwaysListen: (_, _) async => true,
              ),
            ),
          ),
          dark: dark,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(find.byType(PopupMenuButton<bool>), 200);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      await captureReview(tester, 'settings-$dark');
      semantics.dispose();
    });
  }
}
