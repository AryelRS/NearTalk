// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:neartalk/app/theme/tokens.dart';
import 'package:neartalk/core/contacts/contacts.dart';
import 'package:neartalk/core/platform/device.dart';
import 'package:neartalk/core/platform/foreground_service.dart';
import 'package:neartalk/core/policy/policy.dart';
import 'package:neartalk/core/protocol/control.dart';
import 'package:neartalk/core/session/session.dart';
import 'package:neartalk/features/home/ui/contact_policy_dialog.dart';
import 'package:neartalk/l10n/gen/app_localizations.dart';
import 'package:neartalk/shared/widgets/contact_tile.dart';
import 'package:neartalk/shared/widgets/permission_rationale.dart';
import 'package:neartalk/shared/widgets/ptt_button.dart';
import 'package:neartalk/shared/widgets/receive_state_selector.dart';
import 'package:neartalk/shared/widgets/state_view.dart';

/// Main screen (spec §13). Displays the prominent reception state selector,
/// the contact list with local policy controls, the PTT button, and the pairing trigger.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.contacts,
    required this.receiveState,
    this.canReceive = true,
    this.canReceiveListenable,
    this.clientIsolationSuspected,
    this.presence,
    this.session,
    this.sessionState,
    this.lastExitInfo,
    this.onDismissExitInfo,
    this.onOpenBatterySettings,
    this.onStartTransmission,
    this.onStopTransmission,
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
  final SessionManager? session;
  final ValueListenable<SessionState>? sessionState;
  final ValueListenable<ExitInfo?>? lastExitInfo;
  final VoidCallback? onDismissExitInfo;
  final VoidCallback? onOpenBatterySettings;
  final void Function(Contact contact)? onStartTransmission;
  final VoidCallback? onStopTransmission;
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
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Contact? _selectedContact;

  ValueListenable<SessionState> get _effectiveSessionState =>
      widget.sessionState ??
      widget.session?.sessionState ??
      ValueNotifier<SessionState>(const SessionIdle());

  Future<void> _handleSetReceiveState(ReceiveState state) async {
    if (state == ReceiveState.available ||
        state == ReceiveState.favoritesOnly) {
      final hasNotificationPerm = await Device.hasNotificationPermission();
      if (!hasNotificationPerm && mounted) {
        final l10n = AppLocalizations.of(context);
        final accepted = await PermissionRationaleDialog.show(
          context,
          title: l10n.permissionNotificationRationaleTitle,
          message: l10n.permissionNotificationRationaleMessage,
        );
        if (accepted) {
          await Device.requestNotificationPermission();
        }
      }
    }
    await widget.onSetReceiveState(state);
  }

  Future<void> _handleStartTransmission(Contact contact) async {
    if (contact.policy.blocked) return;

    final hasMic = await Device.hasRecordAudioPermission();
    if (!hasMic) {
      if (!mounted) return;
      final l10n = AppLocalizations.of(context);
      final accepted = await PermissionRationaleDialog.show(
        context,
        title: l10n.permissionMicrophoneRationaleTitle,
        message: l10n.permissionMicrophoneRationaleMessage,
      );
      if (!accepted || !mounted) return;
      final granted = await Device.requestRecordAudioPermission();
      if (!granted) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(l10n.permissionMicrophoneDenied),
              action: SnackBarAction(
                label: l10n.permissionActionSettings,
                onPressed: Device.openAppSettings,
              ),
            ),
          );
        }
        return;
      }
    }

    if (widget.onStartTransmission != null) {
      widget.onStartTransmission!(contact);
    } else if (widget.session != null) {
      await widget.session!.startTransmission(contact);
    }
  }

  void _handleStopTransmission() {
    if (widget.onStopTransmission != null) {
      widget.onStopTransmission!();
    } else if (widget.session != null) {
      unawaited(widget.session!.stopTransmission());
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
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
                    widget.canReceiveListenable ??
                    ValueNotifier(widget.canReceive),
                builder: (context, canRecv, _) =>
                    ValueListenableBuilder<ReceiveState>(
                      valueListenable: widget.receiveState,
                      builder: (context, state, _) => ReceiveStateSelector(
                        current: state,
                        canReceive: canRecv,
                        onChanged: _handleSetReceiveState,
                      ),
                    ),
              ),
            ),
            if (widget.lastExitInfo != null)
              ValueListenableBuilder<ExitInfo?>(
                valueListenable: widget.lastExitInfo!,
                builder: (context, exit, _) {
                  if (exit == null || !exit.wasKilledBySystem) {
                    return const SizedBox.shrink();
                  }
                  final timeStr =
                      '${exit.timestamp.hour.toString().padLeft(2, '0')}:${exit.timestamp.minute.toString().padLeft(2, '0')}';
                  return Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: Spacing.lg,
                      vertical: Spacing.xs,
                    ),
                    child: Card(
                      color: theme.colorScheme.errorContainer,
                      child: Padding(
                        padding: const EdgeInsets.all(Spacing.md),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.battery_alert,
                                  color: theme.colorScheme.onErrorContainer,
                                ),
                                const SizedBox(width: Spacing.sm),
                                Expanded(
                                  child: Text(
                                    l10n.safeDegradationTitle,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      color: theme.colorScheme.onErrorContainer,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                if (widget.onDismissExitInfo != null)
                                  IconButton(
                                    icon: const Icon(Icons.close),
                                    color: theme.colorScheme.onErrorContainer,
                                    tooltip: l10n.safeDegradationActionDismiss,
                                    onPressed: widget.onDismissExitInfo,
                                  ),
                              ],
                            ),
                            const SizedBox(height: Spacing.xs),
                            Text(
                              l10n.safeDegradationMessage(timeStr),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onErrorContainer,
                              ),
                            ),
                            if (widget.onOpenBatterySettings != null) ...[
                              const SizedBox(height: Spacing.sm),
                              FilledButton.tonal(
                                onPressed: widget.onOpenBatterySettings,
                                child: Text(l10n.safeDegradationActionBattery),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            if (widget.clientIsolationSuspected != null)
              ValueListenableBuilder<bool>(
                valueListenable: widget.clientIsolationSuspected!,
                builder: (context, suspected, _) {
                  if (!suspected) return const SizedBox.shrink();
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
                valueListenable: widget.contacts,
                builder: (context, list, _) {
                  if (list.isEmpty) {
                    return StateMessage(
                      icon: Icons.people_outline,
                      title: l10n.homeNoContactsTitle,
                      message: l10n.homeNoContactsMessage,
                      action: FilledButton(
                        onPressed: widget.onPair,
                        child: Text(l10n.homePair),
                      ),
                    );
                  }

                  // Keep selection synchronized with current list
                  if (_selectedContact == null ||
                      !list.any(
                        (c) => listEquals(
                          c.publicKey,
                          _selectedContact!.publicKey,
                        ),
                      )) {
                    _selectedContact = list.first;
                  }

                  return ValueListenableBuilder<Map<String, StatusState>>(
                    valueListenable: widget.presence ?? ValueNotifier(const {}),
                    builder: (context, presenceMap, _) => ListView.builder(
                      padding: const EdgeInsets.only(bottom: Spacing.md),
                      itemCount: list.length,
                      itemBuilder: (context, i) {
                        final c = list[i];
                        final contactPresence =
                            presenceMap[base64.encode(c.publicKey)];
                        final isSelected =
                            _selectedContact != null &&
                            listEquals(
                              _selectedContact!.publicKey,
                              c.publicKey,
                            );
                        return ContactTile(
                          contact: c,
                          selected: isSelected,
                          presence: contactPresence,
                          onTap: () {
                            setState(() {
                              _selectedContact = c;
                            });
                            _editPolicy(context, c);
                          },
                          onToggleFavorite: () => widget.onToggleFavorite(c),
                          onToggleBlocked: () => widget.onToggleBlocked(c),
                          onRename: () => _rename(context, c),
                          onEditPolicy: () => _editPolicy(context, c),
                          onDelete: () => _confirmDelete(context, c),
                        );
                      },
                    ),
                  );
                },
              ),
            ),
            // PTT Controls Area (anchored at thumb reach zone, design.md §5)
            ValueListenableBuilder<List<Contact>>(
              valueListenable: widget.contacts,
              builder: (context, list, _) {
                if (list.isEmpty) return const SizedBox.shrink();

                final targetContact = _selectedContact ?? list.first;
                final targetName = targetContact.alias.isEmpty
                    ? l10n.contactUnnamed
                    : targetContact.alias;

                return ValueListenableBuilder<SessionState>(
                  valueListenable: _effectiveSessionState,
                  builder: (context, sessState, _) {
                    final receivingFrom = sessState is SessionReceiving
                        ? sessState.contact
                        : null;
                    final receivingName = receivingFrom != null
                        ? (receivingFrom.alias.isEmpty
                              ? l10n.contactUnnamed
                              : receivingFrom.alias)
                        : null;

                    return Container(
                      padding: const EdgeInsets.only(
                        top: Spacing.xs,
                        bottom: Spacing.md,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (sessState is SessionReceiving &&
                              receivingName != null)
                            Padding(
                              padding: const EdgeInsets.only(
                                bottom: Spacing.xs,
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.volume_up,
                                    size: 18,
                                    color: theme.colorScheme.primary,
                                  ),
                                  const SizedBox(width: Spacing.xs),
                                  Text(
                                    l10n.pttReceiving(receivingName),
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: theme.colorScheme.primary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          PttButton(
                            sessionState: sessState,
                            contactName: targetName,
                            onStartTransmission: () =>
                                _handleStartTransmission(targetContact),
                            onStopTransmission: _handleStopTransmission,
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ],
        ),
      ),
      floatingActionButton: ValueListenableBuilder<List<Contact>>(
        valueListenable: widget.contacts,
        builder: (context, list, _) => list.isEmpty
            ? const SizedBox.shrink()
            : FloatingActionButton.extended(
                onPressed: widget.onPair,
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
    final saved = await widget.onRename(contact, alias);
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
    final saved = await widget.onUpdatePolicy(contact, newPolicy);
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
      await widget.onDeleteContact(contact);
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
