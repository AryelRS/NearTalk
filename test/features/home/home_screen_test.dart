// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:io';
import 'dart:ui' show SemanticsAction, SemanticsActionEvent;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/core/contacts/contacts.dart';
import 'package:neartalk/core/platform/device.dart';
import 'package:neartalk/core/policy/policy.dart';
import 'package:neartalk/core/session/session.dart';
import 'package:neartalk/features/home/ui/home_screen.dart';
import 'package:neartalk/features/home/ui/widgets/incoming_request_card.dart';
import 'package:neartalk/features/home/ui/widgets/ptt_dock.dart';
import 'package:neartalk/shared/widgets/contact_tile.dart';
import 'package:neartalk/shared/widgets/ptt_button.dart';

import '../../test_app.dart';

Contact _contact(int key, String alias, {bool blocked = false}) => Contact(
  publicKey: Uint8List(32)..[0] = key,
  deviceId: Uint8List(16),
  alias: alias,
  pairingHash: Uint8List(32),
  status: PairingStatus.paired,
  since: DateTime(2026),
  policy: ContactPolicy(blocked: blocked),
);

/// Scripted answers for the system permissions, recording every request.
final class _Permissions {
  bool microphone = true;

  /// When set, the permission check waits for it (a slow platform call).
  Completer<bool>? microphoneAnswer;
  bool grantMicrophone = true;
  bool notifications = true;
  final requests = <String>[];

  RuntimePermissions get value => RuntimePermissions(
    hasMicrophone: () => microphoneAnswer?.future ?? Future.value(microphone),
    requestMicrophone: () async {
      requests.add('microphone');
      return microphone = grantMicrophone;
    },
    hasNotifications: () async => notifications,
    requestNotifications: () async {
      requests.add('notifications');
      return notifications = true;
    },
    openSettings: () async => requests.add('settings'),
  );
}

void main() {
  late ValueNotifier<List<Contact>> contacts;
  late ValueNotifier<ReceiveState> receiveState;
  late MemorySessionManager session;
  late _Permissions permissions;
  late List<Contact> started;
  late List<ReceiveState> stateChanges;
  var stops = 0;

  setUp(() {
    contacts = ValueNotifier([_contact(1, 'Ana'), _contact(2, 'Bruno')]);
    receiveState = ValueNotifier(ReceiveState.doNotDisturb);
    session = MemorySessionManager();
    permissions = _Permissions();
    started = [];
    stateChanges = [];
    stops = 0;
  });

  tearDown(() => session.dispose());

  Widget home() => testApp(
    HomeScreen(
      contacts: contacts,
      receiveState: receiveState,
      session: session,
      permissions: permissions.value,
      onStartTransmission: started.add,
      onStopTransmission: () => stops++,
      onPair: () {},
      onRename: (_, _) async => true,
      onSetReceiveState: (state) async {
        stateChanges.add(state);
        receiveState.value = state;
        return true;
      },
      onToggleFavorite: (_) async => true,
      onToggleBlocked: (_) async => true,
      onUpdatePolicy: (_, _) async => true,
      onDeleteContact: (_) async => true,
    ),
  );

  Finder ptt() => find.byType(PttButton);
  Finder dockName(String name) => find.widgetWithText(PttDock, name);

  Future<void> pressAndRelease(WidgetTester tester) async {
    final gesture = await tester.startGesture(tester.getCenter(ptt()));
    await tester.pumpAndSettle();
    await gesture.up();
    await tester.pumpAndSettle();
  }

  group('recipient', () {
    testWidgets('TalkBack uses tap-to-start and tap-to-stop in production', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      try {
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(accessibleNavigation: true);
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
        await tester.pumpWidget(home());
        expect(tester.widget<PttButton>(ptt()).toggleMode, isTrue);
        expect(find.text('Toca para hablar'), findsOneWidget);
        void activate() => tester.binding.performSemanticsAction(
          SemanticsActionEvent(
            type: SemanticsAction.tap,
            nodeId: tester.getSemantics(ptt()).id,
            viewId: tester.view.viewId,
          ),
        );
        activate();
        await tester.pumpAndSettle();
        expect(started, hasLength(1));
        session.setSessionState(
          SessionTalking(
            contact: contacts.value.first,
            sessionId: 1,
            rxIndex: 1,
            mediaPort: 47110,
            remoteAddress: InternetAddress.loopbackIPv4,
          ),
        );
        await tester.pump();
        activate();
        await tester.pumpAndSettle();
        expect(stops, 1);
      } finally {
        semantics.dispose();
      }
    });
    testWidgets('unpaired or pending contacts cannot start PTT', (
      tester,
    ) async {
      for (final status in [PairingStatus.unpaired, PairingStatus.pending]) {
        contacts.value = [contacts.value.first.copyWith(status: status)];
        await tester.pumpWidget(home());
        await tester.pumpAndSettle();
        expect(tester.widget<PttButton>(ptt()).enabled, isFalse);
        await pressAndRelease(tester);
        expect(started, isEmpty);
      }
    });
    testWidgets('is the first contact until another is tapped', (tester) async {
      await tester.pumpWidget(home());
      expect(dockName('Ana'), findsOneWidget);
      await pressAndRelease(tester);
      expect(started.single.alias, 'Ana');

      await tester.tap(find.widgetWithText(ContactTile, 'Bruno'));
      await tester.pumpAndSettle();
      expect(dockName('Bruno'), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing, reason: 'tap selects');
      await pressAndRelease(tester);
      expect(started.last.alias, 'Bruno');
      expect(stops, 2);
    });

    testWidgets('follows a rename at once', (tester) async {
      await tester.pumpWidget(home());
      await tester.tap(find.widgetWithText(ContactTile, 'Bruno'));
      await tester.pumpAndSettle();

      contacts.value = [
        contacts.value[0],
        contacts.value[1].copyWith(alias: 'Bruno R.'),
      ];
      await tester.pumpAndSettle();
      expect(dockName('Bruno R.'), findsOneWidget);
      await pressAndRelease(tester);
      expect(started.single.alias, 'Bruno R.', reason: 'never a stale copy');
    });

    testWidgets('blocked: the PTT says so and does nothing', (tester) async {
      await tester.pumpWidget(home());
      contacts.value = [
        contacts.value[0].copyWith(policy: const ContactPolicy(blocked: true)),
        contacts.value[1],
      ];
      await tester.pumpAndSettle();
      expect(find.widgetWithText(PttButton, 'Bloqueado'), findsOneWidget);
      await pressAndRelease(tester);
      expect(started, isEmpty);
    });

    testWidgets('falls back to the first when it is deleted', (tester) async {
      await tester.pumpWidget(home());
      await tester.tap(find.widgetWithText(ContactTile, 'Bruno'));
      await tester.pumpAndSettle();
      contacts.value = [contacts.value[0]];
      await tester.pumpAndSettle();
      expect(dockName('Ana'), findsOneWidget);
    });

    testWidgets('no dock and an empty state without contacts', (tester) async {
      contacts.value = [];
      await tester.pumpWidget(home());
      expect(find.byType(PttDock), findsNothing);
      expect(find.text('Aún no tienes contactos'), findsOneWidget);
    });
  });

  group('incoming', () {
    testWidgets('an asking contact can be heard (OQ-001)', (tester) async {
      await tester.pumpWidget(home());
      session.setSessionState(
        SessionAsking(contact: contacts.value[1], sessionId: 7),
      );
      await tester.pumpAndSettle();
      expect(find.byType(IncomingRequestCard), findsOneWidget);
      expect(find.text('Bruno quiere hablarte'), findsOneWidget);
      expect(find.widgetWithText(PttButton, 'Ocupado'), findsOneWidget);

      await tester.tap(find.text('Escuchar'));
      await tester.pumpAndSettle();
      expect(session.sessionState.value, isA<SessionReceiving>());
      expect(find.text('Bruno está hablando'), findsOneWidget);
    });

    testWidgets('an asking contact can be refused', (tester) async {
      await tester.pumpWidget(home());
      session.setSessionState(
        SessionAsking(contact: contacts.value[1], sessionId: 7),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rechazar'));
      await tester.pumpAndSettle();
      expect(session.sessionState.value, isA<SessionIdle>());
      expect(find.byType(IncomingRequestCard), findsNothing);
    });

    testWidgets('notify-only says the voice is not playing (ADR-0014)', (
      tester,
    ) async {
      await tester.pumpWidget(home());
      session.setSessionState(
        SessionReceiving(
          contact: contacts.value[0],
          sessionId: 7,
          notifyOnly: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Ana está hablando · sin sonido'), findsOneWidget);
      expect(find.byIcon(Icons.volume_off_outlined), findsOneWidget);
      expect(find.textContaining('Escuchando'), findsNothing);
    });
  });

  group('microphone permission (spec §12)', () {
    testWidgets('granted: talks without asking', (tester) async {
      await tester.pumpWidget(home());
      await pressAndRelease(tester);
      expect(find.byType(AlertDialog), findsNothing);
      expect(started, hasLength(1));
      expect(permissions.requests, isEmpty);
    });

    testWidgets('the rationale comes first; "Ahora no" asks nothing', (
      tester,
    ) async {
      permissions.microphone = false;
      await tester.pumpWidget(home());
      await pressAndRelease(tester);
      expect(find.text('NearTalk necesita el micrófono'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byIcon(Icons.mic_none),
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Ahora no'));
      await tester.pumpAndSettle();
      expect(permissions.requests, isEmpty);
      expect(started, isEmpty);
    });

    testWidgets('"Continuar" asks the system; the next press talks', (
      tester,
    ) async {
      permissions.microphone = false;
      await tester.pumpWidget(home());
      await pressAndRelease(tester);
      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();
      expect(permissions.requests, ['microphone']);
      expect(started, isEmpty, reason: 'the finger was lifted long ago');

      await pressAndRelease(tester);
      expect(started, hasLength(1));
    });

    testWidgets(
      'releasing before the permission check answers starts nothing',
      (tester) async {
        final answer = Completer<bool>();
        permissions.microphoneAnswer = answer;
        await tester.pumpWidget(home());
        final gesture = await tester.startGesture(tester.getCenter(ptt()));
        await tester.pump();
        await gesture.up();
        await tester.pump();

        answer.complete(true);
        await tester.pumpAndSettle();
        expect(started, isEmpty, reason: 'no microphone without a finger');
      },
    );

    testWidgets('a refusal points to the settings', (tester) async {
      permissions
        ..microphone = false
        ..grantMicrophone = false;
      await tester.pumpWidget(home());
      await pressAndRelease(tester);
      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();
      expect(started, isEmpty);
      expect(
        find.text('Se necesita permiso de micrófono para transmitir voz.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Abrir ajustes'));
      expect(permissions.requests, ['microphone', 'settings']);
    });
  });

  group('notification permission', () {
    testWidgets('asked in context before receiving', (tester) async {
      permissions.notifications = false;
      await tester.pumpWidget(home());
      await tester.tap(find.text('Disponible'));
      await tester.pumpAndSettle();
      expect(
        find.text('NearTalk necesita mostrar notificaciones'),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byIcon(Icons.notifications_active_outlined),
        ),
        findsOneWidget,
        reason: 'not the microphone icon',
      );
      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();
      expect(permissions.requests, ['notifications']);
      expect(stateChanges, [ReceiveState.available]);
    });

    testWidgets('a refusal still changes the state', (tester) async {
      permissions.notifications = false;
      await tester.pumpWidget(home());
      await tester.tap(find.text('Solo favoritos'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ahora no'));
      await tester.pumpAndSettle();
      expect(permissions.requests, isEmpty);
      expect(stateChanges, [ReceiveState.favoritesOnly]);
    });

    testWidgets('not asked for states that never receive', (tester) async {
      permissions.notifications = false;
      receiveState.value = ReceiveState.available;
      await tester.pumpWidget(home());
      await tester.tap(find.text('Desconectado'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(stateChanges, [ReceiveState.offline]);
    });
  });

  testWidgets('landscape puts the PTT beside the list (design.md §10)', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(891, 411)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(home());
    final list = tester.getRect(find.widgetWithText(ContactTile, 'Ana'));
    final dock = tester.getRect(find.byType(PttDock));
    expect(dock.left, greaterThanOrEqualTo(list.right));
    expect(tester.getRect(ptt()).bottom, lessThanOrEqualTo(411));
  });
}
