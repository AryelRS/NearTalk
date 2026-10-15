// SPDX-License-Identifier: GPL-3.0-or-later
// Probing itself lives in LanSessionManager: session_presence_test.dart.

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/core/contacts/contacts.dart';
import 'package:neartalk/core/policy/policy.dart';
import 'package:neartalk/core/protocol/control.dart';
import 'package:neartalk/core/transport/presence.dart';

void main() {
  group('statusStateForContact', () {
    final normalContact = Contact(
      publicKey: Uint8List(32),
      deviceId: Uint8List(16),
      alias: 'Alice',
      pairingHash: Uint8List(32),
      status: PairingStatus.paired,
      since: DateTime.now(),
    );

    final favoriteContact = normalContact.copyWith(
      policy: const ContactPolicy(favorite: true),
    );

    final blockedContact = normalContact.copyWith(
      policy: const ContactPolicy(blocked: true),
    );

    final pendingContact = normalContact.copyWith(
      status: PairingStatus.pending,
    );

    test('blocked contacts always receive unavailable (DP-015)', () {
      expect(
        statusStateForContact(blockedContact, ReceiveState.available),
        StatusState.unavailable,
      );
      expect(
        statusStateForContact(blockedContact, ReceiveState.doNotDisturb),
        StatusState.unavailable,
      );
    });

    test('pending contacts always receive unavailable', () {
      expect(
        statusStateForContact(pendingContact, ReceiveState.available),
        StatusState.unavailable,
      );
    });

    test('maps available, favoritesOnly, doNotDisturb correctly', () {
      expect(
        statusStateForContact(normalContact, ReceiveState.available),
        StatusState.available,
      );
      expect(
        statusStateForContact(normalContact, ReceiveState.favoritesOnly),
        StatusState.unavailable,
      );
      expect(
        statusStateForContact(favoriteContact, ReceiveState.favoritesOnly),
        StatusState.available,
      );
      expect(
        statusStateForContact(normalContact, ReceiveState.doNotDisturb),
        StatusState.doNotDisturb,
      );
      expect(
        statusStateForContact(normalContact, ReceiveState.offline),
        StatusState.unavailable,
      );
    });
  });
}
