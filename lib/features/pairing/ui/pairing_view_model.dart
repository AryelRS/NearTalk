// SPDX-License-Identifier: GPL-3.0-or-later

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
  }) : _networks = networks ?? Device.localNetworks,
       _setSecure = setSecure ?? Device.setSecure {
    // The QR holds a one-time secret: no screenshots or recents (C3).
    _setSecure(true);
  }

  final Identity identity;
  final ContactsRepository contacts;
  final SettingsRepository settings;
  final Future<List<LocalNetwork>> Function() _networks;
  final Future<void> Function(bool) _setSecure;

  PairingStep _step = const ChooseRole();
  Pairing? _pairing;
  var _hosting = false;
  var _disposed = false;

  PairingStep get step => _step;
  String get displayName => settings.settings.value.displayName;

  Future<void> showCode(String name) async {
    final host = PairingHost(await _context(name));
    _run(host, hosting: true);
    host.otherDeviceTried.addListener(_onPairing);
    await host.start();
  }

  Future<void> startScan(String name) async {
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
        final guest = PairingGuest(await _context(null), value);
        if (guest.inviterBlocked) return _set(const InviterBlocked());
        _run(guest, hosting: false);
        await guest.start();
    }
  }

  void onCameraError() => _set(const CameraUnavailable());

  void confirm() => _pairing?.confirm();

  void cancel() => _pairing?.cancel();

  /// Back to the start, dropping whatever was in progress.
  void restart() {
    _dropPairing();
    _set(const ChooseRole());
  }

  void rescan() => _set(const Scanning());

  /// The screen was hidden (background, locked): the QR stops working, a
  /// pairing past PAIR_HELLO goes on (§4.3).
  void onHidden() {
    final pairing = _pairing;
    if (pairing is PairingHost) pairing.cancelQr();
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
    pairing.dispose();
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
    _setSecure(false);
    super.dispose();
  }
}
