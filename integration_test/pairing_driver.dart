// SPDX-License-Identifier: GPL-3.0-or-later
// Headless driver for the two-device pairing scenarios (docs/testing.md §7.4).
// Not a flutter test: tool/two_device_pairing.sh builds it as the app,
// installs it on a host and a guest phone and coordinates the scenarios
// through files in the app's private directory: the script writes `role`,
// `go_N` and `qr_N`, and reads the `NTQR`/`NTRESULT` lines of `log.txt` (logcat
// is not reliable: MagicOS drops the logs of Dart). It uses its own
// directories, never the real identity or contacts.
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:neartalk/core/contacts/contacts.dart';
import 'package:neartalk/core/identity/identity.dart';
import 'package:neartalk/core/pairing/pairing.dart';
import 'package:neartalk/core/platform/device.dart';
import 'package:neartalk/core/platform/keystore.dart';
import 'package:neartalk/core/protocol/qr.dart';
import 'package:neartalk/core/result.dart';
import 'package:neartalk/core/storage/secure_store.dart';

/// What the guest does with the QR it was given, and what the host does after
/// showing it.
enum Scenario {
  /// Both confirm the same SAS.
  happy,

  /// The guest says the codes do not match.
  mismatch,

  /// The guest scans after the QR expired.
  expired,

  /// The guest scans a QR with another secret.
  wrongSecret,

  /// The host app was hidden: its QR stops working.
  hiddenQr,
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    const MaterialApp(
      home: Scaffold(body: Center(child: Text('NearTalk driver'))),
    ),
  );
  unawaited(_run());
}

late File _logFile;

Future<void> _run() async {
  await Device.keepScreenOn(true);
  final work = Directory(
    '${(await AndroidKeystore.storageDirectory()).path}/driver',
  )..createSync(recursive: true);
  _logFile = File('${work.path}/log.txt');
  final role = (await _read(File('${work.path}/role'))).trim();
  final networks = await Device.localNetworks();
  _log('NTDRIVER $role up, networks=${networks.length}');
  for (final (i, scenario) in Scenario.values.indexed) {
    final store = SecureStore(
      Directory('${work.path}/s${i}_$role'),
      const AndroidKeystore(),
    );
    final identity =
        (await IdentityRepository(store).loadOrCreate() as Ok<Identity>).value;
    final contacts = ContactsRepository(store);
    await contacts.load();
    final qr = scenario == Scenario.expired ? 3 : 30;
    final context = PairingContext(
      identity: identity,
      contacts: contacts,
      displayName: role == 'host' ? 'Anfitrion' : 'Invitado',
      networks: networks,
      timeouts: PairingTimeouts(qr: Duration(seconds: qr)),
    );
    final outcome = role == 'host'
        ? await _host(i, scenario, context, work)
        : await _guest(i, scenario, context, work);
    final paired = contacts.contacts.value
        .where((c) => c.status == PairingStatus.paired)
        .length;
    _log('NTRESULT $i ${scenario.name} $role $outcome contacts=$paired');
  }
  _log('NTDONE $role');
}

Future<String> _host(
  int i,
  Scenario scenario,
  PairingContext context,
  Directory work,
) async {
  await _read(File('${work.path}/go_$i'));
  final host = PairingHost(context, port: 47300 + i);
  await host.start();
  final state = host.state.value;
  if (state is! Inviting) return _describe(state);
  _log('NTQR $i ${state.qrText}');
  if (scenario == Scenario.hiddenQr) host.cancelQr();
  _autoConfirm(host, confirm: true);
  final outcome = await _terminal(
    host,
    const Duration(seconds: 12),
    // The QR scenarios that never reach a pairing end by timeout: report the
    // state the QR was left in, then cancel.
    idleIsOutcome:
        scenario == Scenario.wrongSecret || scenario == Scenario.hiddenQr,
  );
  host.dispose();
  return outcome;
}

Future<String> _guest(
  int i,
  Scenario scenario,
  PairingContext context,
  Directory work,
) async {
  var text = (await _read(File('${work.path}/qr_$i'))).trim();
  if (scenario == Scenario.expired) {
    await Future<void>.delayed(const Duration(seconds: 5));
  }
  if (scenario == Scenario.wrongSecret) {
    // Flip one character inside the psk (bytes 52–83 of the payload).
    text =
        '${text.substring(0, 80)}${text[80] == 'A' ? 'B' : 'A'}${text.substring(81)}';
  }
  final invite = parseInvite(text);
  if (invite is! Ok<PairingInvite>) return 'InvalidQr';
  _log(
    'NTINFO $i addrs=${invite.value.addresses.map((a) => a.address)} '
    'port=${invite.value.port} '
    'networks=${context.networks.map((n) => '${n.address.address}/${n.prefixLength}')}',
  );
  try {
    final probe = await Socket.connect(
      invite.value.addresses.first,
      invite.value.port,
      timeout: const Duration(seconds: 3),
    );
    probe.destroy();
    _log('NTINFO $i direct connect ok');
  } on Object catch (e) {
    _log('NTINFO $i direct connect failed: $e');
  }
  final guest = PairingGuest(context, invite.value);
  _autoConfirm(guest, confirm: scenario != Scenario.mismatch);
  unawaited(guest.start());
  final outcome = await _terminal(guest, const Duration(seconds: 12));
  guest.dispose();
  return outcome;
}

/// Confirms (or rejects) the SAS as soon as it is shown.
void _autoConfirm(Pairing pairing, {required bool confirm}) {
  void check() {
    if (pairing.state.value is! Verifying) return;
    pairing.state.removeListener(check);
    Future<void>.delayed(const Duration(milliseconds: 300), () {
      confirm ? pairing.confirm() : pairing.cancel();
    });
  }

  pairing.state.addListener(check);
}

/// The pairing's final state, or, if it is still in a state that would wait
/// forever, that state when [timeout] passes.
Future<String> _terminal(
  Pairing pairing,
  Duration timeout, {
  bool idleIsOutcome = false,
}) async {
  final done = Completer<String>();
  void check() {
    final s = pairing.state.value;
    if ((s is Paired || s is Failed) && !done.isCompleted) {
      done.complete(_describe(s));
    }
  }

  pairing.state.addListener(check);
  check();
  final wait = idleIsOutcome ? const Duration(seconds: 6) : timeout;
  return done.future.timeout(
    wait,
    onTimeout: () => idleIsOutcome ? _describe(pairing.state.value) : 'Timeout',
  );
}

String _describe(PairingState s) => switch (s) {
  Failed(:final reason) => 'Failed.${reason.name}',
  _ => s.runtimeType.toString(),
};

Future<String> _read(File file) async {
  while (!file.existsSync()) {
    await Future<void>.delayed(const Duration(milliseconds: 300));
  }
  return file.readAsString();
}

void _log(String line) {
  debugPrint(line);
  _logFile.writeAsStringSync('$line\n', mode: FileMode.append, flush: true);
}
