// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/app/dependencies.dart';
import 'package:neartalk/core/contacts/contacts.dart';
import 'package:neartalk/core/pairing/pairing.dart';
import 'package:neartalk/core/platform/device.dart';
import 'package:neartalk/core/policy/policy.dart';
import 'package:neartalk/core/result.dart';
import 'package:neartalk/core/session/session.dart';
import 'package:neartalk/core/storage/secure_store.dart';
import 'package:neartalk/core/transport/discovery.dart';
import 'package:neartalk/features/pairing/ui/pairing_screen.dart';
import 'package:neartalk/features/pairing/ui/pairing_view_model.dart';
import 'package:neartalk/l10n/gen/app_localizations.dart';
import 'package:neartalk/shared/widgets/listening_preference_dialog.dart';

import '../../core/fake_keystore.dart';
import '../../core/fixtures.dart';

void main() {
  late Directory dir;
  late AppDependencies deps;
  late List<bool> secure;
  late FakeKeystore keystore;
  var settingsOpened = 0;
  var networksCalls = 0;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('neartalk_vm');
    keystore = FakeKeystore();
    deps =
        (await AppDependencies.open(
                  SecureStore(dir, keystore),
                  discovery: MemoryPeerDiscovery(),
                  session: MemorySessionManager(),
                )
                as Ok<AppDependencies>)
            .value;
    secure = [];
    settingsOpened = 0;
    networksCalls = 0;
  });
  tearDown(() {
    deps.dispose();
    return dir.delete(recursive: true);
  });

  PairingViewModel viewModel({
    List<LocalNetwork> networks = const [],
    bool failNetworks = false,
  }) => PairingViewModel(
    identity: deps.identity,
    contacts: deps.contacts,
    settings: deps.settings,
    networks: () async {
      networksCalls++;
      if (failNetworks) throw StateError('no channel');
      return networks;
    },
    setSecure: (on) async => secure.add(on),
    openSettings: () async => settingsOpened++,
  );

  String qrText(String note) =>
      [
            for (final e in fixture('qr')['valid'] as List) e as Map,
          ].firstWhere((e) => e['note'] == note)['text']
          as String;

  test('FLAG_SECURE covers the whole flow (C3)', () {
    final vm = viewModel();
    expect(secure, [true]);
    vm.dispose();
    expect(secure, [true, false]);
  });

  test('a scanned code of another version is incompatible', () async {
    final vm = viewModel();
    await vm.startScan('');
    final invalid = [
      for (final e in fixture('qr')['invalid'] as List) e as Map,
    ];
    final other = invalid.firstWhere(
      (e) => (e['reason'] as String).startsWith('version'),
    );
    await vm.onScanned(other['text'] as String);
    expect(vm.step, isA<BadCode>().having((s) => s.incompatible, 'inc', true));
    vm.rescan();
    await vm.onScanned('not a code');
    expect(vm.step, isA<BadCode>().having((s) => s.incompatible, 'inc', false));
    vm.dispose();
  });

  test('scanning the code of a blocked contact does not connect', () async {
    final text = qrText('typical');
    final fields =
        ([
              for (final e in fixture('qr')['valid'] as List) e as Map,
            ].first)['fields']
            as Map;
    await deps.contacts.save(
      Contact(
        publicKey: hex(fields['s_pub']),
        deviceId: Uint8List(16),
        alias: 'Bloqueado',
        pairingHash: Uint8List(32),
        status: PairingStatus.paired,
        since: DateTime.now(),
        policy: const ContactPolicy(blocked: true),
      ),
    );
    final vm = viewModel();
    await vm.startScan('');
    await vm.onScanned(text);
    expect(vm.step, isA<InviterBlocked>());
    vm.dispose();
  });

  test('the scanner reporting a code twice acts once', () async {
    final vm = viewModel();
    await vm.startScan('');
    final text = qrText('typical');
    await Future.wait([vm.onScanned(text), vm.onScanned(text)]);
    expect(networksCalls, 1);
    vm.dispose();
  });

  test('a second tap on "show my code" is ignored', () async {
    final vm = viewModel();
    await Future.wait([vm.showCode('A'), vm.showCode('B')]);
    expect(networksCalls, 1);
    vm.dispose();
  });

  test('unreadable networks end in a failure, not a stuck spinner', () async {
    final vm = viewModel(failNetworks: true);
    await vm.showCode('');
    expect(
      vm.step,
      isA<InProgress>().having(
        (s) => s.state,
        'state',
        isA<Failed>().having(
          (f) => f.reason,
          'reason',
          PairingFailure.unreachable,
        ),
      ),
    );
    vm.restart();
    expect(vm.step, isA<ChooseRole>());
    vm.dispose();
  });

  test('disposing while preparing starts nothing', () async {
    final vm = viewModel();
    final shown = vm.showCode('');
    vm.dispose();
    await shown;
    expect(
      vm.step,
      isA<InProgress>().having((s) => s.state, 'state', isA<Preparing>()),
    );
  });

  test('the camera error offers the system settings', () async {
    final vm = viewModel()..onCameraError();
    expect(vm.step, isA<CameraUnavailable>());
    await vm.openSettings();
    expect(settingsOpened, 1);
    vm.dispose();
  });

  Contact contact({int key = 1}) => Contact(
    publicKey: Uint8List(32)..[0] = key,
    deviceId: Uint8List(16),
    alias: 'Peer',
    pairingHash: Uint8List(32),
    status: PairingStatus.paired,
    since: DateTime(2026),
  );

  _PairedViewModel pairedViewModel(Contact paired) =>
      _PairedViewModel(deps: deps, paired: paired);

  for (final alwaysListen in [true, false]) {
    test(
      'post-pairing consent saves $alwaysListen and survives reload',
      () async {
        final paired = contact();
        await deps.contacts.save(paired);
        final vm = pairedViewModel(paired);
        expect(await vm.saveListeningPreference(paired, alwaysListen), isTrue);
        await deps.contacts.load();
        final policy = deps.contacts.find(paired.publicKey)!.policy;
        expect(
          policy.liveVoice,
          alwaysListen ? LiveVoice.allow : LiveVoice.askOrBlock,
        );
        expect(
          policy.lockedScreen,
          alwaysListen
              ? LockedScreenOutput.speaker
              : LockedScreenOutput.notifyOnly,
        );
        vm.dispose();
      },
    );
  }

  test(
    'consent preserves a later block, favorite and unrelated policy',
    () async {
      final paired = contact();
      await deps.contacts.save(paired);
      final vm = pairedViewModel(paired);
      await deps.contacts.save(
        paired.copyWith(
          policy: const ContactPolicy(
            blocked: true,
            favorite: true,
            buzz: BuzzPermission.mute,
            outputRoute: OutputRoute.earpiece,
          ),
        ),
      );
      expect(await vm.saveListeningPreference(paired, true), isTrue);
      final policy = deps.contacts.find(paired.publicKey)!.policy;
      expect(policy.blocked, isTrue);
      expect(policy.favorite, isTrue);
      expect(policy.buzz, BuzzPermission.mute);
      expect(policy.outputRoute, OutputRoute.earpiece);
      vm.dispose();
    },
  );

  test('failed consent leaves the conservative policy unchanged', () async {
    final paired = contact();
    await deps.contacts.save(paired);
    final vm = pairedViewModel(paired);
    keystore.broken = true;
    expect(await vm.saveListeningPreference(paired, true), isFalse);
    final policy = deps.contacts.find(paired.publicKey)!.policy;
    expect(policy.liveVoice, LiveVoice.askOrBlock);
    expect(policy.lockedScreen, LockedScreenOutput.notifyOnly);
    vm.dispose();
  });

  test('consent rejects foreign, removed and revoked contacts', () async {
    final paired = contact();
    final foreign = contact(key: 2);
    await deps.contacts.save(foreign);
    final vm = pairedViewModel(paired);
    expect(await vm.saveListeningPreference(foreign, true), isFalse);
    expect(await vm.saveListeningPreference(paired, true), isFalse);
    await deps.contacts.save(paired.copyWith(status: PairingStatus.unpaired));
    expect(await vm.saveListeningPreference(paired, true), isFalse);
    expect(
      deps.contacts.find(foreign.publicKey)!.policy.liveVoice,
      LiveVoice.askOrBlock,
    );
    expect(
      deps.contacts.find(paired.publicKey)!.status,
      PairingStatus.unpaired,
    );
    vm.dispose();
  });

  test('consent is unavailable before pairing succeeds', () async {
    final paired = contact();
    await deps.contacts.save(paired);
    final vm = viewModel();
    expect(await vm.saveListeningPreference(paired, true), isFalse);
    expect(
      deps.contacts.find(paired.publicKey)!.policy.liveVoice,
      LiveVoice.askOrBlock,
    );
    vm.dispose();
  });

  testWidgets(
    'paired success asks before saving and cancellation preserves defaults',
    (tester) async {
      final paired = contact();
      await tester.runAsync(() => deps.contacts.save(paired));
      var done = 0;
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('es'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: PairingScreen(
            createViewModel: () => pairedViewModel(paired),
            onDone: () => done++,
          ),
        ),
      );
      final l10n = AppLocalizations.of(
        tester.element(find.byType(PairingScreen)),
      );
      expect(
        deps.contacts.find(paired.publicKey)!.policy.liveVoice,
        LiveVoice.askOrBlock,
      );
      await tester.tap(find.text(l10n.pairingDone));
      await tester.pumpAndSettle();
      expect(find.byType(ListeningPreferenceDialog), findsOneWidget);
      expect(done, 0);
      expect(
        deps.contacts.find(paired.publicKey)!.policy.lockedScreen,
        LockedScreenOutput.notifyOnly,
      );
      await tester.tap(find.text(l10n.cancel));
      await tester.pumpAndSettle();
      expect(find.byType(ListeningPreferenceDialog), findsNothing);
      expect(done, 0);
      expect(
        deps.contacts.find(paired.publicKey)!.policy.liveVoice,
        LiveVoice.askOrBlock,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('consent failure stays open; retry saves before navigating', (
    tester,
  ) async {
    final paired = contact();
    await tester.runAsync(() => deps.contacts.save(paired));
    final vm = pairedViewModel(paired);
    var done = 0;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('es'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: PairingScreen(createViewModel: () => vm, onDone: () => done++),
      ),
    );
    final l10n = AppLocalizations.of(
      tester.element(find.byType(PairingScreen)),
    );
    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, l10n.pairingDone),
    );
    button.onPressed!();
    button.onPressed!();
    await tester.pumpAndSettle();
    expect(find.byType(ListeningPreferenceDialog), findsOneWidget);
    keystore.broken = true;
    await tester.runAsync(() async {
      await tester.tap(find.text(l10n.contactRenameSave));
      expect(done, 0);
      await vm.lastSave!;
    });
    await tester.pumpAndSettle();
    expect(find.text(l10n.contactPolicyFailed), findsOneWidget);
    expect(done, 0);
    expect(
      deps.contacts.find(paired.publicKey)!.policy.liveVoice,
      LiveVoice.askOrBlock,
    );
    keystore.broken = false;
    await tester.runAsync(() async {
      await tester.tap(find.text(l10n.contactRenameSave));
      expect(done, 0);
      await vm.lastSave!;
    });
    await tester.pumpAndSettle();
    expect(done, 1);
    expect(find.byType(ListeningPreferenceDialog), findsNothing);
    expect(
      deps.contacts.find(paired.publicKey)!.policy.liveVoice,
      LiveVoice.allow,
    );
    expect(
      deps.contacts.find(paired.publicKey)!.policy.lockedScreen,
      LockedScreenOutput.speaker,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

class _PairedViewModel extends PairingViewModel {
  _PairedViewModel({required AppDependencies deps, required this.paired})
    : super(
        identity: deps.identity,
        contacts: deps.contacts,
        settings: deps.settings,
        setSecure: (_) async {},
      );

  final Contact paired;
  Future<bool>? lastSave;

  @override
  Future<bool> saveListeningPreference(Contact contact, bool alwaysListen) =>
      lastSave = super.saveListeningPreference(contact, alwaysListen);

  @override
  PairingStep get step =>
      InProgress(Paired(paired), hosting: true, otherDeviceTried: false);
}
