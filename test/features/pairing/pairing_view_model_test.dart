// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/app/dependencies.dart';
import 'package:neartalk/core/contacts/contacts.dart';
import 'package:neartalk/core/pairing/pairing.dart';
import 'package:neartalk/core/platform/device.dart';
import 'package:neartalk/core/policy/policy.dart';
import 'package:neartalk/core/result.dart';
import 'package:neartalk/core/storage/secure_store.dart';
import 'package:neartalk/core/transport/discovery.dart';
import 'package:neartalk/core/transport/presence.dart';
import 'package:neartalk/features/pairing/ui/pairing_view_model.dart';

import '../../core/fake_keystore.dart';
import '../../core/fixtures.dart';

void main() {
  late Directory dir;
  late AppDependencies deps;
  late List<bool> secure;
  var settingsOpened = 0;
  var networksCalls = 0;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('neartalk_vm');
    deps =
        (await AppDependencies.open(
                  SecureStore(dir, FakeKeystore()),
                  discovery: MemoryPeerDiscovery(),
                  presence: MemoryPresenceManager(),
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
}
