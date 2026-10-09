// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:neartalk/core/contacts/contacts.dart';
import 'package:neartalk/l10n/gen/app_localizations.dart';
import 'package:neartalk/shared/widgets/state_view.dart';

/// Main screen. Until F1.4/F1.6 bring the reception state and push-to-talk,
/// it lists the contacts and opens pairing.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.contacts, required this.onPair});

  final ValueListenable<List<Contact>> contacts;
  final VoidCallback onPair;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.appTitle)),
      body: SafeArea(
        child: ValueListenableBuilder(
          valueListenable: contacts,
          builder: (context, list, _) => list.isEmpty
              ? StateMessage(
                  icon: Icons.people_outline,
                  title: l10n.homeNoContactsTitle,
                  message: l10n.homeNoContactsMessage,
                  action: FilledButton(
                    onPressed: onPair,
                    child: Text(l10n.homePair),
                  ),
                )
              : ListView(
                  children: [
                    for (final c in list)
                      ListTile(
                        leading: const Icon(Icons.person_outline),
                        title: Text(
                          c.alias.isEmpty ? l10n.contactUnnamed : c.alias,
                        ),
                        subtitle: c.status == PairingStatus.pending
                            ? Text(l10n.contactPending)
                            : null,
                      ),
                  ],
                ),
        ),
      ),
      floatingActionButton: ValueListenableBuilder(
        valueListenable: contacts,
        builder: (context, list, _) => list.isEmpty
            ? const SizedBox.shrink()
            : FloatingActionButton.extended(
                onPressed: onPair,
                icon: const Icon(Icons.qr_code),
                label: Text(l10n.homePair),
              ),
      ),
    );
  }
}
