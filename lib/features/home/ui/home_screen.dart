// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:neartalk/app/theme/tokens.dart';
import 'package:neartalk/core/contacts/contacts.dart';
import 'package:neartalk/core/policy/policy.dart';
import 'package:neartalk/core/protocol/control.dart';
import 'package:neartalk/features/home/ui/contact_policy_dialog.dart';
import 'package:neartalk/l10n/gen/app_localizations.dart';
import 'package:neartalk/shared/widgets/contact_tile.dart';
import 'package:neartalk/shared/widgets/receive_state_selector.dart';
import 'package:neartalk/shared/widgets/state_view.dart';

/// Main screen (spec §13). Displays the prominent reception state selector,
/// the contact list with local policy controls, and the pairing trigger.
class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.contacts,
    required this.receiveState,
    this.canReceive = true,
    this.canReceiveListenable,
    this.clientIsolationSuspected,
    this.presence,
    required this.onPair,
    required this.onRename,
    required this.onSetReceiveState,
    required this.onToggleFavorite,
    required this.onToggleBlocked,
    required this.onUpdatePolicy,
    required this.onDeleteContact,
  });

  final ValueListenable<List<Contact>> contacts;
  final ValueListenable<ReceiveState> receiveState;
  final bool canReceive;
  final ValueListenable<bool>? canReceiveListenable;
  final ValueListenable<bool>? clientIsolationSuspected;
  final ValueListenable<Map<String, StatusState>>? presence;
  final VoidCallback onPair;

  /// Saves a new local name for [contact]; the peer never sees it.
  final Future<bool> Function(Contact contact, String alias) onRename;

  /// Updates the receiver availability state.
  final Future<bool> Function(ReceiveState state) onSetReceiveState;

  /// Toggles favorite status for [contact].
  final Future<bool> Function(Contact contact) onToggleFavorite;

  /// Toggles blocked status for [contact] (immediate local precedence, spec §5).
  final Future<bool> Function(Contact contact) onToggleBlocked;

  /// Updates the full [ContactPolicy] for [contact].
  final Future<bool> Function(Contact contact, ContactPolicy policy)
  onUpdatePolicy;

  /// Deletes [contact] from disk (revocation, OQ-013).
  final Future<bool> Function(Contact contact) onDeleteContact;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.appTitle)),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: Spacing.lg,
                vertical: Spacing.sm,
              ),
              child: ValueListenableBuilder<bool>(
                valueListenable:
                    canReceiveListenable ?? ValueNotifier(canReceive),
                builder: (context, canRecv, _) =>
                    ValueListenableBuilder<ReceiveState>(
                      valueListenable: receiveState,
                      builder: (context, state, _) => ReceiveStateSelector(
                        current: state,
                        canReceive: canRecv,
                        onChanged: onSetReceiveState,
                      ),
                    ),
              ),
            ),
            if (clientIsolationSuspected != null)
              ValueListenableBuilder<bool>(
                valueListenable: clientIsolationSuspected!,
                builder: (context, suspected, _) {
                  if (!suspected) return const SizedBox.shrink();
                  final theme = Theme.of(context);
                  return Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: Spacing.lg,
                      vertical: Spacing.xs,
                    ),
                    child: Card(
                      color: theme.colorScheme.surfaceContainerHighest,
                      child: Padding(
                        padding: const EdgeInsets.all(Spacing.md),
                        child: Row(
                          children: [
                            Icon(
                              Icons.wifi_find,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: Spacing.md),
                            Expanded(
                              child: Text(
                                l10n.clientIsolationMessage,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            const Divider(height: 1),
            Expanded(
              child: ValueListenableBuilder<List<Contact>>(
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
                    : ValueListenableBuilder<Map<String, StatusState>>(
                        valueListenable: presence ?? ValueNotifier(const {}),
                        builder: (context, presenceMap, _) => ListView.builder(
                          padding: const EdgeInsets.only(
                            bottom: Spacing.xxxl * 2,
                          ),
                          itemCount: list.length,
                          itemBuilder: (context, i) {
                            final c = list[i];
                            final contactPresence =
                                presenceMap[base64.encode(c.publicKey)];
                            return ContactTile(
                              contact: c,
                              presence: contactPresence,
                              onTap: () => _editPolicy(context, c),
                              onToggleFavorite: () => onToggleFavorite(c),
                              onToggleBlocked: () => onToggleBlocked(c),
                              onRename: () => _rename(context, c),
                              onEditPolicy: () => _editPolicy(context, c),
                              onDelete: () => _confirmDelete(context, c),
                            );
                          },
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: ValueListenableBuilder<List<Contact>>(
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

  Future<void> _rename(BuildContext context, Contact contact) async {
    final alias = await showDialog<String>(
      context: context,
      builder: (_) => _RenameDialog(initial: contact.alias),
    );
    if (alias == null) return;
    final saved = await onRename(contact, alias);
    if (!saved && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context).contactRenameFailed),
        ),
      );
    }
  }

  Future<void> _editPolicy(BuildContext context, Contact contact) async {
    final newPolicy = await showDialog<ContactPolicy>(
      context: context,
      builder: (_) => ContactPolicyDialog(contact: contact),
    );
    if (newPolicy == null) return;
    final saved = await onUpdatePolicy(contact, newPolicy);
    if (!saved && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context).contactPolicyFailed),
        ),
      );
    }
  }

  Future<void> _confirmDelete(BuildContext context, Contact contact) async {
    final l10n = AppLocalizations.of(context);
    final title = contact.alias.isEmpty ? l10n.contactUnnamed : contact.alias;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(l10n.contactDeleteTitle(title)),
        content: Text(l10n.contactDeleteMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.contactDeleteConfirm),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await onDeleteContact(contact);
    }
  }
}

class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.initial});

  final String initial;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.contactRenameTitle),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: 32,
        decoration: InputDecoration(labelText: l10n.contactRenameLabel),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, _controller.text),
          child: Text(l10n.contactRenameSave),
        ),
      ],
    );
  }
}
