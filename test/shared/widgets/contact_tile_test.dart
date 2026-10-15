// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/core/contacts/contacts.dart';
import 'package:neartalk/core/policy/policy.dart';
import 'package:neartalk/core/protocol/control.dart';
import 'package:neartalk/shared/widgets/contact_avatar.dart';
import 'package:neartalk/shared/widgets/contact_tile.dart';

import '../../test_app.dart';

Contact _contact({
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
  Widget tile(
    Contact contact, {
    StatusState? presence,
    bool selected = false,
    VoidCallback? onTap,
    void Function(String action)? onAction,
  }) => testApp(
    Scaffold(
      body: ContactTile(
        contact: contact,
        presence: presence,
        selected: selected,
        onTap: onTap,
        onToggleFavorite: () => onAction?.call('favorite'),
        onToggleBlocked: () => onAction?.call('block'),
        onRename: () => onAction?.call('rename'),
        onEditPolicy: () => onAction?.call('policy'),
        onDelete: () => onAction?.call('delete'),
      ),
    ),
  );

  testWidgets('shows the name, its initial and nothing else when idle', (
    tester,
  ) async {
    await tester.pumpWidget(tile(_contact()));
    expect(find.text('Ana'), findsOneWidget);
    expect(find.text('A'), findsOneWidget, reason: 'avatar initial');
    expect(find.text('En red local'), findsNothing);
    expect(find.text('Favorito'), findsNothing);
  });

  testWidgets('an unnamed contact says so', (tester) async {
    await tester.pumpWidget(tile(_contact(alias: '')));
    expect(find.text('Contacto sin nombre'), findsOneWidget);
  });

  testWidgets('favorite and presence each show icon and text', (tester) async {
    await tester.pumpWidget(
      tile(_contact(favorite: true), presence: StatusState.available),
    );
    expect(find.text('Favorito'), findsOneWidget);
    expect(find.byIcon(Icons.star), findsOneWidget);
    expect(find.text('En red local'), findsOneWidget);
    expect(find.byIcon(Icons.sensors), findsOneWidget);
  });

  testWidgets('presence other than available is not shown (no last seen)', (
    tester,
  ) async {
    for (final state in [StatusState.doNotDisturb, StatusState.unavailable]) {
      await tester.pumpWidget(tile(_contact(), presence: state));
      expect(find.text('En red local'), findsNothing);
    }
  });

  testWidgets('blocked takes precedence over favorite and presence', (
    tester,
  ) async {
    await tester.pumpWidget(
      tile(
        _contact(favorite: true, blocked: true),
        presence: StatusState.available,
      ),
    );
    expect(find.text('Bloqueado'), findsOneWidget);
    expect(find.text('Favorito'), findsNothing);
    expect(find.text('En red local'), findsNothing);
    final avatar = tester.widget<ContactAvatar>(find.byType(ContactAvatar));
    expect(avatar.icon, Icons.block);
  });

  testWidgets('a pending pairing says it is incomplete', (tester) async {
    await tester.pumpWidget(tile(_contact(status: PairingStatus.pending)));
    expect(find.text('Emparejamiento sin completar'), findsOneWidget);
  });

  testWidgets('a remote unpair hides stale presence and explains re-pairing', (
    tester,
  ) async {
    await tester.pumpWidget(
      tile(
        _contact(status: PairingStatus.unpaired),
        presence: StatusState.available,
      ),
    );
    expect(
      find.text('Desemparejado por la otra persona · vuelve a emparejar'),
      findsOneWidget,
    );
    expect(find.text('En red local'), findsNothing);
  });

  testWidgets('tapping selects; selection reaches TalkBack', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      tile(_contact(), selected: true, onTap: () => taps++),
    );
    await tester.tap(find.text('Ana'));
    expect(taps, 1);
    expect(
      tester.getSemantics(find.byType(ListTile)),
      isSemantics(isSelected: true),
    );
  });

  testWidgets('every action is in the options menu', (tester) async {
    final actions = <String>[];
    await tester.pumpWidget(tile(_contact(), onAction: actions.add));

    for (final (label, action) in [
      ('Favorito', 'favorite'),
      ('Permisos de Ana', 'policy'),
      ('Nombre del contacto', 'rename'),
      ('Bloquear contacto', 'block'),
      ('Eliminar contacto', 'delete'),
    ]) {
      await tester.tap(find.byTooltip('Opciones de Ana'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(actions.last, action);
    }
    expect(actions, hasLength(5));
  });

  testWidgets('the menu offers the opposite of the current state', (
    tester,
  ) async {
    await tester.pumpWidget(tile(_contact(favorite: true, blocked: true)));
    await tester.tap(find.byTooltip('Opciones de Ana'));
    await tester.pumpAndSettle();
    expect(find.text('Quitar de favoritos'), findsOneWidget);
    expect(find.text('Desbloquear contacto'), findsOneWidget);
  });

  testWidgets('avatar tone depends on the key, not on the name', (
    tester,
  ) async {
    Color tone(List<int> key, String name) {
      final box = tester.widget<DecoratedBox>(
        find.descendant(
          of: find.byType(ContactAvatar),
          matching: find.byType(DecoratedBox),
        ),
      );
      return (box.decoration as ShapeDecoration).color!;
    }

    Future<Color> pumpAvatar(List<int> key, String name) async {
      await tester.pumpWidget(
        testApp(ContactAvatar(name: name, publicKey: key)),
      );
      return tone(key, name);
    }

    final a = await pumpAvatar([1], 'Ana');
    final renamed = await pumpAvatar([1], 'Ana María');
    final other = await pumpAvatar([2], 'Ana');
    expect(renamed, a);
    expect(other, isNot(a));
  });
}
