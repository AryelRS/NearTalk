// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/core/contacts/contacts.dart';
import 'package:neartalk/core/policy/policy.dart';
import 'package:neartalk/core/protocol/control.dart';
import 'package:neartalk/shared/widgets/contact_tile.dart';

import '../../test_app.dart';

Contact _testContact({
  String alias = 'Ana',
  bool favorite = false,
  bool blocked = false,
  PairingStatus status = PairingStatus.paired,
}) => Contact(
  publicKey: Uint8List(32),
  deviceId: Uint8List(16),
  alias: alias,
  pairingHash: Uint8List(32),
  status: status,
  since: DateTime.utc(2026, 10, 12),
  policy: ContactPolicy(favorite: favorite, blocked: blocked),
);

void main() {
  testWidgets('ContactTile shows alias and badges', (tester) async {
    final contact = _testContact(favorite: true);

    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: ContactTile(
            contact: contact,
            onToggleFavorite: () {},
            onToggleBlocked: () {},
            onRename: () {},
            onEditPolicy: () {},
            onDelete: () {},
          ),
        ),
      ),
    );

    expect(find.text('Ana'), findsOneWidget);
    expect(find.text('Favorito'), findsOneWidget);
    expect(find.byIcon(Icons.star), findsWidgets);
  });

  testWidgets('ContactTile shows blocked state with priority', (tester) async {
    final contact = _testContact(favorite: true, blocked: true);

    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: ContactTile(
            contact: contact,
            onToggleFavorite: () {},
            onToggleBlocked: () {},
            onRename: () {},
            onEditPolicy: () {},
            onDelete: () {},
          ),
        ),
      ),
    );

    expect(find.text('Bloqueado'), findsOneWidget);
    expect(find.byIcon(Icons.block), findsWidgets);
  });

  testWidgets('ContactTile popup menu triggers callbacks', (tester) async {
    final contact = _testContact();
    var favoriteToggled = false;
    var blockToggled = false;
    var renameTapped = false;
    var policyTapped = false;
    var deleteTapped = false;

    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: ContactTile(
            contact: contact,
            onToggleFavorite: () => favoriteToggled = true,
            onToggleBlocked: () => blockToggled = true,
            onRename: () => renameTapped = true,
            onEditPolicy: () => policyTapped = true,
            onDelete: () => deleteTapped = true,
          ),
        ),
      ),
    );

    // Open popup menu
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();

    expect(find.text('Favorito'), findsOneWidget);
    expect(find.text('Bloquear contacto'), findsOneWidget);
    expect(find.text('Nombre del contacto'), findsOneWidget);
    expect(find.text('Permisos de Ana'), findsOneWidget);
    expect(find.text('Eliminar contacto'), findsOneWidget);

    await tester.tap(find.text('Favorito'));
    await tester.pumpAndSettle();
    expect(favoriteToggled, isTrue);

    // Open again for block
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bloquear contacto'));
    await tester.pumpAndSettle();
    expect(blockToggled, isTrue);

    // Open again for rename
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nombre del contacto'));
    await tester.pumpAndSettle();
    expect(renameTapped, isTrue);

    // Open again for policy
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Permisos de Ana'));
    await tester.pumpAndSettle();
    expect(policyTapped, isTrue);

    // Open again for delete
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eliminar contacto'));
    await tester.pumpAndSettle();
    expect(deleteTapped, isTrue);
  });

  testWidgets('ContactTile shows online presence badge', (tester) async {
    final contact = _testContact(alias: 'Carlos');

    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: ContactTile(
            contact: contact,
            presence: StatusState.available,
            onToggleFavorite: () {},
            onToggleBlocked: () {},
            onRename: () {},
            onEditPolicy: () {},
            onDelete: () {},
          ),
        ),
      ),
    );

    expect(find.text('Carlos'), findsOneWidget);
    expect(find.text('En red local'), findsOneWidget);
    expect(find.byIcon(Icons.person), findsOneWidget);
  });

  testWidgets('ContactTile shows favorite with online presence badge', (
    tester,
  ) async {
    final contact = _testContact(alias: 'Carlos', favorite: true);

    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: ContactTile(
            contact: contact,
            presence: StatusState.available,
            onToggleFavorite: () {},
            onToggleBlocked: () {},
            onRename: () {},
            onEditPolicy: () {},
            onDelete: () {},
          ),
        ),
      ),
    );

    expect(find.text('Carlos'), findsOneWidget);
    expect(find.text('Favorito · En red local'), findsOneWidget);
    expect(find.byIcon(Icons.star), findsWidgets);
  });
}
