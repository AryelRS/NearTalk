// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/app/app.dart';
import 'package:neartalk/app/dependencies.dart';
import 'package:neartalk/core/contacts/contacts.dart';
import 'package:neartalk/core/pairing/pairing.dart';
import 'package:neartalk/core/platform/foreground_service.dart';
import 'package:neartalk/core/policy/policy.dart';
import 'package:neartalk/core/protocol/control.dart';
import 'package:neartalk/core/result.dart';
import 'package:neartalk/core/session/session.dart';
import 'package:neartalk/core/transport/discovery.dart';
import 'package:neartalk/features/home/ui/contact_policy_dialog.dart';
import 'package:neartalk/features/home/ui/home_screen.dart';
import 'package:neartalk/features/home/ui/widgets/ptt_dock.dart';
import 'package:neartalk/features/onboarding/ui/onboarding_screen.dart';
import 'package:neartalk/features/pairing/ui/pairing_screen.dart';
import 'package:neartalk/features/pairing/ui/pairing_view_model.dart';
import 'package:neartalk/features/recovery/ui/recovery_screen.dart';
import 'package:neartalk/shared/widgets/contact_tile.dart';

import '../test_app.dart';
import '../test_deps.dart';

void main() {
  testWidgets('onboarding continues to home, once', (tester) async {
    final deps = await testDependencies(tester);
    Widget app() =>
        NearTalkApp(open: () async => Ok(deps), startOver: () async {});
    await tester.pumpWidget(app());
    await tester.pump();
    expect(find.text('Bienvenido a NearTalk'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Continuar'), 100);
    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();
    expect(find.text('Aún no tienes contactos'), findsOneWidget);
    expect(find.text('Bienvenido a NearTalk'), findsNothing);
    // The "seen" flag is published once it is on disk: let that write finish.
    // Each step of the write needs a real event, then a pump for the
    // continuations that live in the fake zone.
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump();
    }

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(app());
    await tester.pump();
    expect(
      find.text('Aún no tienes contactos'),
      findsOneWidget,
      reason: 'seen',
    );
  });

  testWidgets('returning to the app looks at the network again', (
    tester,
  ) async {
    final deps = await testDependencies(tester);
    await tester.runAsync(() => deps.settings.update(onboardingSeen: true));
    await tester.pumpWidget(
      NearTalkApp(open: () async => Ok(deps), startOver: () async {}),
    );
    await tester.pump();
    final discovery = deps.discovery as MemoryPeerDiscovery;
    expect(discovery.refreshCount, 0);

    // Away and back, one valid step at a time.
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
    expect(discovery.refreshCount, 1);
  });

  Widget buildHome(
    AppDependencies deps, {
    VoidCallback? onPair,
    Future<bool> Function(Contact, String)? onRename,
    Future<bool> Function(ReceiveState)? onSetReceiveState,
    Future<bool> Function(Contact)? onToggleFavorite,
    Future<bool> Function(Contact)? onToggleBlocked,
    Future<bool> Function(Contact, ContactPolicy)? onUpdatePolicy,
    Future<bool> Function(Contact)? onDeleteContact,
  }) => HomeScreen(
    contacts: deps.contacts.contacts,
    receiveState: deps.settings.receiveState,
    onPair: onPair ?? () {},
    onRename: onRename ?? ((_, _) async => true),
    onSetReceiveState: onSetReceiveState ?? ((_) async => true),
    onToggleFavorite: onToggleFavorite ?? ((_) async => true),
    onToggleBlocked: onToggleBlocked ?? ((_) async => true),
    onUpdatePolicy: onUpdatePolicy ?? ((_, _) async => true),
    onDeleteContact: onDeleteContact ?? ((_) async => true),
  );

  testWidgets('home lists contacts and opens pairing', (tester) async {
    final deps = await testDependencies(tester);
    await tester.runAsync(
      () => deps.contacts.save(_contact('Ana', PairingStatus.paired)),
    );
    await tester.runAsync(
      () => deps.contacts.save(_contact('', PairingStatus.pending)),
    );
    var pairs = 0;
    await tester.pumpWidget(testApp(buildHome(deps, onPair: () => pairs++)));
    expect(find.widgetWithText(ContactTile, 'Ana'), findsOneWidget);
    // The first contact is the PTT recipient until another is chosen.
    expect(find.widgetWithText(PttDock, 'Ana'), findsOneWidget);
    expect(find.text('Contacto sin nombre'), findsOneWidget);
    expect(find.text('Emparejamiento sin completar'), findsOneWidget);
    expect(find.text('Disponible'), findsOneWidget);
    expect(find.text('No molestar'), findsOneWidget);
    await tester.tap(find.byTooltip('Emparejar contacto'));
    expect(pairs, 1);
  });

  testWidgets('contact policy dialog edits permissions', (tester) async {
    final deps = await testDependencies(tester);
    final contact = _contact('Bob', PairingStatus.paired);
    await tester.runAsync(() => deps.contacts.save(contact));
    final updated = <ContactPolicy>[];
    await tester.pumpWidget(
      testApp(
        buildHome(
          deps,
          onUpdatePolicy: (c, policy) async {
            updated.add(policy);
            return true;
          },
        ),
      ),
    );
    await tester.tap(find.byTooltip('Opciones de Bob'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Permisos de Bob'));
    await tester.pumpAndSettle();
    expect(find.text('Permisos de Bob'), findsOneWidget);
    // Favorite on, and live voice from "ask" to "allow".
    await tester.tap(find.text('Favorito'));
    await tester.tap(find.text('Permitir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(updated.length, 1);
    expect(updated.first.favorite, isTrue);
    expect(updated.first.liveVoice, LiveVoice.allow);
    expect(updated.first.blocked, isFalse, reason: 'untouched');
  });

  testWidgets('cancelling the permissions dialog changes nothing', (
    tester,
  ) async {
    final deps = await testDependencies(tester);
    await tester.runAsync(
      () => deps.contacts.save(_contact('Bob', PairingStatus.paired)),
    );
    var updates = 0;
    await tester.pumpWidget(
      testApp(
        buildHome(
          deps,
          onUpdatePolicy: (_, _) async {
            updates++;
            return true;
          },
        ),
      ),
    );
    await tester.tap(find.byTooltip('Opciones de Bob'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Permisos de Bob'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bloquear contacto'));
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(updates, 0);
  });

  testWidgets('receive state selector changes state', (tester) async {
    final deps = await testDependencies(tester);
    final states = <ReceiveState>[];
    await tester.pumpWidget(
      testApp(
        buildHome(
          deps,
          onSetReceiveState: (state) async {
            states.add(state);
            return true;
          },
        ),
      ),
    );
    await tester.tap(find.text('No molestar'));
    await tester.pumpAndSettle();
    expect(states, [ReceiveState.doNotDisturb]);
  });

  final screens = <String, Widget Function(AppDependencies)>{
    'onboarding': (_) => OnboardingScreen(onContinue: () {}),
    'home (empty)': buildHome,
    'home (contacts)': (_) => _populatedHome(),
    'home (talking)': (_) => _populatedHome(
      session: SessionTalking(
        contact: _ana,
        sessionId: 1,
        rxIndex: 1,
        mediaPort: 47110,
        remoteAddress: InternetAddress.loopbackIPv4,
      ),
    ),
    'home (asked to listen)': (_) =>
        _populatedHome(session: SessionAsking(contact: _ana, sessionId: 1)),
    'home (receiving, silent)': (_) => _populatedHome(
      session: SessionReceiving(contact: _ana, sessionId: 1, notifyOnly: true),
    ),
    'home (notices)': (_) => _populatedHome(notices: true),
    'contact permissions': (_) =>
        Scaffold(body: ContactPolicyDialog(contact: _ana)),
    'recovery (busy)': (_) => RecoveryScreen(
      failure: const StorageFailure(),
      onRetry: () {},
      onStartOver: () {},
    ),
    'recovery (lost)': (_) => RecoveryScreen(
      failure: const StorageFailure(permanent: true),
      onRetry: () {},
      onStartOver: () {},
    ),
    for (final (name, step) in _pairingSteps)
      'pairing $name': (d) => PairingScreen(
        createViewModel: () => _StaticViewModel(d, step),
        onDone: () {},
      ),
  };

  screens.forEach((name, screen) {
    for (final size in testWindowSizes) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('$name fits ${size.width.toInt()}x${size.height.toInt()} '
            'at ${scale}x text', (tester) async {
          tester.view
            ..physicalSize = size
            ..devicePixelRatio = 1;
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.view.reset);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

          await tester.pumpWidget(
            testApp(screen(await testDependencies(tester))),
          );
          final error = tester.takeException();
          // The layout diagnostics name the overflowing widget.
          expect(
            error,
            isNull,
            reason: error is FlutterError ? error.toStringDeep() : null,
          );
        });
      }
    }

    for (final dark in [false, true]) {
      testWidgets('$name meets accessibility guidelines (dark: $dark)', (
        tester,
      ) async {
        await tester.pumpWidget(
          testApp(screen(await testDependencies(tester)), dark: dark),
        );
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
      });
    }
  });
}

/// The longest name a contact can have (32 code points, protocol v1 §2).
final _ana = _contact(
  'Ana María de los Ángeles Fdez.',
  PairingStatus.paired,
).copyWith(policy: const ContactPolicy(favorite: true));

/// A home with every kind of contact, in the given session state.
Widget _populatedHome({
  SessionState session = const SessionIdle(),
  bool notices = false,
}) => HomeScreen(
  contacts: ValueNotifier([
    _ana,
    _contact(
      'Bruno',
      PairingStatus.paired,
    ).copyWith(policy: const ContactPolicy(blocked: true)),
    _contact('', PairingStatus.pending),
  ]),
  receiveState: ValueNotifier(ReceiveState.favoritesOnly),
  presence: ValueNotifier({
    base64.encode(_ana.publicKey): StatusState.available,
  }),
  sessionState: ValueNotifier(session),
  clientIsolationSuspected: ValueNotifier(notices),
  lastExitInfo: ValueNotifier(
    notices
        ? ExitInfo(
            reason: 10,
            description: 'OneKeyClean',
            timestamp: DateTime(2026, 10, 12, 14, 30),
            wasKilledBySystem: true,
          )
        : null,
  ),
  onDismissExitInfo: () {},
  onOpenBatterySettings: () {},
  onPair: () {},
  onRename: (_, _) async => true,
  onSetReceiveState: (_) async => true,
  onToggleFavorite: (_) async => true,
  onToggleBlocked: (_) async => true,
  onUpdatePolicy: (_, _) async => true,
  onDeleteContact: (_) async => true,
);

Contact _contact(String alias, PairingStatus status) => Contact(
  publicKey: Uint8List(32)..[0] = alias.length + status.index,
  deviceId: Uint8List(16),
  alias: alias,
  pairingHash: Uint8List(32),
  status: status,
  since: DateTime.now(),
);

/// Every pairing state that renders without a camera or a live pairing (the
/// QR and the scanner need native code: device tests cover them).
final _pairingSteps = <(String, PairingStep)>[
  ('choose', const ChooseRole()),
  ('camera error', const CameraUnavailable()),
  ('bad code', const BadCode(incompatible: false)),
  ('incompatible', const BadCode(incompatible: true)),
  ('blocked inviter', const InviterBlocked()),
  (
    'connecting',
    const InProgress(Connecting(), hosting: false, otherDeviceTried: false),
  ),
  (
    'verifying',
    const InProgress(
      Verifying(sas: '778865027482537', peerName: 'Ana María', repairing: true),
      hosting: true,
      otherDeviceTried: false,
    ),
  ),
  (
    'waiting',
    const InProgress(AwaitingPeer(), hosting: true, otherDeviceTried: false),
  ),
  (
    'blocked peer',
    const InProgress(PeerBlocked(), hosting: true, otherDeviceTried: false),
  ),
  (
    'paired',
    InProgress(
      Paired(_contact('Ana', PairingStatus.paired)),
      hosting: false,
      otherDeviceTried: false,
    ),
  ),
  for (final reason in PairingFailure.values)
    (
      'failed ${reason.name}',
      InProgress(Failed(reason), hosting: true, otherDeviceTried: false),
    ),
];

/// Shows one fixed step; FLAG_SECURE and networks are no-ops here.
class _StaticViewModel extends PairingViewModel {
  _StaticViewModel(AppDependencies d, this.fixed)
    : super(
        identity: d.identity,
        contacts: d.contacts,
        settings: d.settings,
        networks: () async => [],
        setSecure: (_) async {},
      );

  final PairingStep fixed;

  @override
  PairingStep get step => fixed;
}
