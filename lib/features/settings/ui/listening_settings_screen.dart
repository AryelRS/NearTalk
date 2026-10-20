// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:neartalk/app/theme/tokens.dart';
import 'package:neartalk/core/contacts/contacts.dart';
import 'package:neartalk/core/policy/policy.dart';
import 'package:neartalk/l10n/gen/app_localizations.dart';
import 'package:neartalk/shared/ui_state.dart';
import 'package:neartalk/shared/widgets/listening_preference_dialog.dart';
import 'package:neartalk/shared/widgets/section_label.dart';
import 'package:neartalk/shared/widgets/state_view.dart';

/// Local listening lists; favorites and blocking remain independent (DP-018).
class ListeningSettingsScreen extends StatelessWidget {
  const ListeningSettingsScreen({
    super.key,
    required this.contacts,
    required this.onSetAlwaysListen,
  });

  final ValueListenable<List<Contact>> contacts;
  final Future<bool> Function(Contact contact, bool alwaysListen)
  onSetAlwaysListen;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.listeningSettingsTitle)),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: maxContentWidth),
            child: ValueListenableBuilder<List<Contact>>(
              valueListenable: contacts,
              builder: (context, contacts, _) {
                final groups = <List<Contact>>[[], [], []];
                for (final contact in contacts) {
                  if (contact.status != PairingStatus.paired) continue;
                  final index = switch ((
                    contact.policy.liveVoice,
                    contact.policy.lockedScreen,
                  )) {
                    (LiveVoice.allow, LockedScreenOutput.speaker) => 0,
                    (LiveVoice.askOrBlock, LockedScreenOutput.notifyOnly) => 1,
                    _ => 2,
                  };
                  groups[index].add(contact);
                }
                final UiState<List<List<Contact>>> state =
                    groups.every((group) => group.isEmpty)
                    ? const Empty()
                    : Success(groups);
                return StateView<List<List<Contact>>>(
                  state: state,
                  empty: StateMessage(
                    icon: Icons.hearing_outlined,
                    title: l10n.listeningEmpty,
                    message: l10n.listeningSettingsHint,
                  ),
                  builder: (context, groups) => CustomScrollView(
                    slivers: [
                      SliverPadding(
                        padding: const EdgeInsets.all(Spacing.lg),
                        sliver: SliverToBoxAdapter(
                          child: Text(l10n.listeningSettingsHint),
                        ),
                      ),
                      for (var index = 0; index < groups.length; index++) ...[
                        SliverPadding(
                          padding: const EdgeInsets.all(Spacing.lg),
                          sliver: SliverToBoxAdapter(
                            child: SectionLabel(
                              [
                                l10n.listeningAlways,
                                l10n.listeningAsk,
                                l10n.listeningOther,
                              ][index],
                            ),
                          ),
                        ),
                        if (groups[index].isEmpty)
                          SliverPadding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: Spacing.lg,
                            ),
                            sliver: SliverToBoxAdapter(
                              child: Text(l10n.listeningEmpty),
                            ),
                          ),
                        SliverList.builder(
                          itemCount: groups[index].length,
                          itemBuilder: (context, row) => _ListeningContactTile(
                            contact: groups[index][row],
                            onSetAlwaysListen: onSetAlwaysListen,
                          ),
                        ),
                      ],
                      const SliverToBoxAdapter(
                        child: SizedBox(height: Spacing.xl),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _ListeningContactTile extends StatelessWidget {
  const _ListeningContactTile({
    required this.contact,
    required this.onSetAlwaysListen,
  });

  final Contact contact;
  final Future<bool> Function(Contact, bool) onSetAlwaysListen;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final name = contact.alias.isEmpty ? l10n.contactUnnamed : contact.alias;
    return ListTile(
      title: Text(name),
      subtitle: contact.policy.blocked
          ? Row(
              children: [
                const Icon(Icons.block, size: IconSizes.sm),
                const SizedBox(width: Spacing.sm),
                Expanded(child: Text(l10n.contactBlockedBadge)),
              ],
            )
          : null,
      trailing: PopupMenuButton<bool>(
        tooltip: l10n.contactOptions(name),
        itemBuilder: (context) => [
          PopupMenuItem(value: true, child: Text(l10n.listeningAlways)),
          PopupMenuItem(value: false, child: Text(l10n.listeningAsk)),
        ],
        onSelected: (alwaysListen) async {
          await showDialog<bool>(
            context: context,
            builder: (context) => ListeningPreferenceDialog(
              name: name,
              initialAlwaysListen: alwaysListen,
              onSave: (value) => onSetAlwaysListen(contact, value),
            ),
          );
        },
      ),
    );
  }
}
