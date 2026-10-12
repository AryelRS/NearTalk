// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:neartalk/app/theme/tokens.dart';
import 'package:neartalk/core/contacts/contacts.dart';
import 'package:neartalk/l10n/gen/app_localizations.dart';
import 'package:neartalk/shared/widgets/state_view.dart';

/// Main screen. Until F1.4/F1.6 bring the reception state and push-to-talk,
/// it lists the contacts and opens pairing.
class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.contacts,
    required this.onPair,
    required this.onRename,
  });

  final ValueListenable<List<Contact>> contacts;
  final VoidCallback onPair;

  /// Saves a new local name for [contact]; the peer never sees it. False if
  /// it could not be saved.
  final Future<bool> Function(Contact contact, String alias) onRename;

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
              : ListView.builder(
                  // Room for the button over the last row.
                  padding: const EdgeInsets.only(bottom: Spacing.xxxl * 2),
                  itemCount: list.length,
                  itemBuilder: (context, i) {
                    final c = list[i];
                    return ListTile(
                      leading: const Icon(Icons.person_outline),
                      title: Text(
                        c.alias.isEmpty ? l10n.contactUnnamed : c.alias,
                      ),
                      subtitle: c.status == PairingStatus.pending
                          ? Text(l10n.contactPending)
                          : null,
                      trailing: Icon(
                        Icons.edit_outlined,
                        semanticLabel: l10n.contactRenameTitle,
                      ),
                      onTap: () => _rename(context, c),
                    );
                  },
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
