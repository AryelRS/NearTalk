// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:neartalk/core/contacts/contacts.dart';
import 'package:neartalk/core/identity/identity.dart';
import 'package:neartalk/core/pairing/pairing.dart';
import 'package:neartalk/core/platform/device.dart';
import 'package:neartalk/core/protocol/qr.dart';
import 'package:neartalk/core/result.dart';
import 'package:neartalk/core/settings/settings.dart';

/// What the pairing screen shows.
sealed class PairingStep {
  const PairingStep();
}

final class ChooseRole extends PairingStep {
  const ChooseRole();
}

final class Scanning extends PairingStep {
  const Scanning();
}

final class CameraUnavailable extends PairingStep {
  const CameraUnavailable();
}

/// A scanned code that is not a NearTalk invitation, or one of another
/// protocol version (protocol v1 §4.2).
final class BadCode extends PairingStep {
  const BadCode({required this.incompatible});
  final bool incompatible;
}

/// The scanned QR belongs to a blocked contact (§4.2): no connection.
final class InviterBlocked extends PairingStep {
  const InviterBlocked();
}

final class InProgress extends PairingStep {
  const InProgress(
    this.state, {
    required this.hosting,
    required this.otherDeviceTried,
  });
  final PairingState state;
  final bool hosting;
  final bool otherDeviceTried;
}

class PairingViewModel extends ChangeNotifier {
  PairingViewModel({
    required this.identity,
    required this.contacts,
    required this.settings,
    Future<List<LocalNetwork>> Function()? networks,
    Future<void> Function(bool secure)? setSecure,
    Future<void> Function()? openSettings,
  }) : _networks = networks ?? Device.localNetworks,
       _setSecure = setSecure ?? Device.setSecure,
       _openSettings = openSettings ?? Device.openAppSettings {
    // The QR holds a one-time secret: no screenshots or recents (C3). The
    // platform channel runs calls in order, so this needs no waiting.
    unawaited(_setSecure(true));
  }

  final Identity identity;
  final ContactsRepository contacts;
  final SettingsRepository settings;
  final Future<List<LocalNetwork>> Function() _networks;
  final Future<void> Function(bool) _setSecure;
  final Future<void> Function() _openSettings;

  PairingStep _step = const ChooseRole();
  Pairing? _pairing;
  var _hosting = false;
  var _disposed = false;

  PairingStep get step => _step;
  String get displayName => settings.settings.value.displayName;

  /// Consent belongs only to the contact just paired on this screen.
  Future<bool> saveListeningPreference(
    Contact contact,
    bool alwaysListen,
  ) async {
    if (_disposed) return false;
    final currentStep = step;
    if (currentStep is! InProgress || currentStep.state is! Paired) {
      return false;
    }
    final paired = currentStep.state as Paired;
    if (!listEquals(paired.contact.publicKey, contact.publicKey)) return false;
    return await contacts.setAlwaysListen(contact.publicKey, alwaysListen)
        is Ok<void>;
  }

  Future<void> showCode(String name) async {
    if (_step is! ChooseRole) return; // a second tap while preparing
    _hosting = true;
    _set(const InProgress(Preparing(), hosting: true, otherDeviceTried: false));
    try {
      final context = await _context(name);
      if (_disposed) return;
      final host = PairingHost(context);
      _run(host, hosting: true);
      host.otherDeviceTried.addListener(_onPairing);
      await host.start();
    } on Object {
      // The networks could not be read or the socket could not be opened.
      _failed(hosting: true);
    }
  }

  Future<void> startScan(String name) async {
    if (_step is! ChooseRole) return;
    await settings.update(displayName: name);
    _set(const Scanning());
  }

  Future<void> onScanned(String text) async {
    if (_step is! Scanning) return; // the scanner reports the same code again
    switch (parseInvite(text)) {
      case Err(:final failure):
        final incompatible =
            failure is InvalidQrFailure && failure.incompatible;
        _set(BadCode(incompatible: incompatible));
      case Ok(:final value):
        // Leave Scanning before any await: only one code is acted on.
        _hosting = false;
        _set(
          const InProgress(
            Connecting(),
            hosting: false,
            otherDeviceTried: false,
          ),
        );
        try {
          final guest = PairingGuest(await _context(null), value);
          if (_disposed || guest.inviterBlocked) {
            value.psk.destroy();
            if (!_disposed) _set(const InviterBlocked());
            return;
          }
          _run(guest, hosting: false);
          await guest.start();
        } on Object {
          value.psk.destroy();
          _failed(hosting: false);
        }
    }
  }

  void onCameraError() => _set(const CameraUnavailable());

  /// The app's page in the system settings, for a camera denied for good.
  Future<void> openSettings() => _openSettings();

  void confirm() => _pairing?.confirm();

  void cancel() {
    final pairing = _pairing;
    if (pairing != null) return pairing.cancel();
    restart(); // still preparing: nothing to abort
  }

  /// Back to the start, dropping whatever was in progress.
  void restart() {
    _dropPairing();
    _set(const ChooseRole());
  }

  void rescan() => _set(const Scanning());

  /// The screen was hidden (background, locked): the QR stops working and the
  /// person sees it; a pairing past PAIR_HELLO goes on (§4.3).
  void onHidden() {
    final pairing = _pairing;
    if (pairing is PairingHost) pairing.hide();
  }

  Future<PairingContext> _context(String? name) async {
    if (name != null) await settings.update(displayName: name);
    return PairingContext(
      identity: identity,
      contacts: contacts,
      displayName: displayName,
      networks: await _networks(),
    );
  }

  void _failed({required bool hosting}) => _set(
    InProgress(
      const Failed(PairingFailure.unreachable),
      hosting: hosting,
      otherDeviceTried: false,
    ),
  );

  void _run(Pairing pairing, {required bool hosting}) {
    _dropPairing();
    _pairing = pairing;
    pairing.state.addListener(_onPairing);
    _hosting = hosting;
    _onPairing();
  }

  void _onPairing() {
    final pairing = _pairing;
    if (pairing == null) return;
    _set(
      InProgress(
        pairing.state.value,
        hosting: _hosting,
        otherDeviceTried:
            pairing is PairingHost && pairing.otherDeviceTried.value,
      ),
    );
  }

  void _dropPairing() {
    final pairing = _pairing;
    if (pairing == null) return;
    pairing.state.removeListener(_onPairing);
    if (pairing is PairingHost) {
      pairing.otherDeviceTried.removeListener(_onPairing);
    }
    pairing.abandon();
    _pairing = null;
  }

  void _set(PairingStep step) {
    if (_disposed) return;
    _step = step;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _dropPairing();
    unawaited(_setSecure(false));
    super.dispose();
  }
}
