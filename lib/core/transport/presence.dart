// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/foundation.dart';
import 'package:neartalk/core/contacts/contacts.dart';
import 'package:neartalk/core/policy/policy.dart';
import 'package:neartalk/core/protocol/control.dart';

/// Maps local receive state and contact permissions to protocol STATUS state
/// (protocol v1 §9.1, DP-015).
StatusState statusStateForContact(Contact contact, ReceiveState receiveState) {
  if (contact.policy.blocked) return StatusState.unavailable; // DP-015
  if (contact.status == PairingStatus.pending) return StatusState.unavailable;
  switch (receiveState) {
    case ReceiveState.available:
      return StatusState.available;
    case ReceiveState.favoritesOnly:
      return contact.policy.favorite
          ? StatusState.available
          : StatusState.unavailable;
    case ReceiveState.doNotDisturb:
      return StatusState.doNotDisturb;
    case ReceiveState.offline:
      return StatusState.unavailable;
  }
}

/// Private presence of contacts (OQ-004, FR-002, protocol v1 §10): what each
/// contact's own STATUS said over a session channel, and nothing else.
abstract interface class PresenceManager {
  /// STATUS by contact public key (base64). Missing means not reachable.
  ValueListenable<Map<String, StatusState>> get presence;

  /// Probes [contact] over a session channel, kept open for a PTT press
  /// (protocol v1 §10); at most once per contact every 30 s.
  Future<StatusState?> probe(Contact contact);

  /// While [visible] (the contact list is on screen), probes paired contacts
  /// spaced out and repeatedly; never in the background (protocol v1 §10).
  void watchPresence(bool visible);

  Future<void> start();

  Future<void> stop();

  void dispose();
}
