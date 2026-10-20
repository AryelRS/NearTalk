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
import 'package:neartalk/features/home/ui/widgets/ptt_dock.dart';
import 'package:neartalk/l10n/gen/app_localizations.dart';
import 'package:neartalk/shared/widgets/brand_mark.dart';
import 'package:neartalk/shared/widgets/contact_tile.dart';
import 'package:neartalk/shared/widgets/notice_banner.dart';
import 'package:neartalk/shared/widgets/permission_rationale.dart';
import 'package:neartalk/shared/widgets/ptt_button.dart';
import 'package:neartalk/shared/widgets/receive_state_selector.dart';
import 'package:neartalk/shared/widgets/section_label.dart';
import 'package:neartalk/shared/widgets/signal_rings.dart';
import 'package:neartalk/shared/widgets/state_view.dart';

/// Main screen (spec §13): reception state, the short list of contacts and
/// the PTT for the selected one. Tapping a contact selects it; its options
/// menu holds favorite, permissions, rename, block and delete.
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
    this.captureLevels,
    this.receivedLevels,
    this.lastExitInfo,
    this.onDismissExitInfo,
    this.onOpenBatterySettings,
    this.onStartTransmission,
    this.onStopTransmission,
    this.permissions = const RuntimePermissions(),
    required this.onPair,
    this.onSettings,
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

  /// Overrides [session]'s state (tests and previews).
  final ValueListenable<SessionState>? sessionState;
  final Stream<double>? captureLevels;
  final Stream<double>? receivedLevels;
  final ValueListenable<ExitInfo?>? lastExitInfo;
  final VoidCallback? onDismissExitInfo;
  final VoidCallback? onOpenBatterySettings;

  /// Override [session]'s transmission (tests).
  final void Function(Contact contact)? onStartTransmission;
  final VoidCallback? onStopTransmission;
  final RuntimePermissions permissions;
  final VoidCallback onPair;
  final VoidCallback? onSettings;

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
  /// The PTT recipient, by public key: the contact itself is always read
  /// from the current list, so a rename or a block shows at once.
  Uint8List? _selectedKey;

  // Stand-ins when no live source is given (tests, previews).
  final _idleSession = ValueNotifier<SessionState>(const SessionIdle());
  final _noPresence = ValueNotifier<Map<String, StatusState>>(const {});
  late final _fixedCanReceive = ValueNotifier<bool>(widget.canReceive);

  @override
  void dispose() {
    _idleSession.dispose();
    _noPresence.dispose();
    _fixedCanReceive.dispose();
    super.dispose();
  }

  ValueListenable<SessionState> get _sessionState =>
      widget.sessionState ?? widget.session?.sessionState ?? _idleSession;

  Contact? _target(List<Contact> contacts) {
    if (contacts.isEmpty) return null;
    final key = _selectedKey;
    if (key != null) {
      for (final c in contacts) {
        if (listEquals(c.publicKey, key)) return c;
      }
    }
    return contacts.first;
  }

  Future<void> _setReceiveState(ReceiveState state) async {
    final receives =
        state == ReceiveState.available || state == ReceiveState.favoritesOnly;
    if (receives && !await widget.permissions.hasNotifications()) {
      if (!mounted) return;
      final l10n = AppLocalizations.of(context);
      final accepted = await PermissionRationaleDialog.show(
        context,
        icon: Icons.notifications_active_outlined,
        title: l10n.permissionNotificationRationaleTitle,
        message: l10n.permissionNotificationRationaleMessage,
      );
      if (accepted) await widget.permissions.requestNotifications();
    }
    await widget.onSetReceiveState(state);
  }

  /// Bumped by every press and every release. A start that resolves after
  /// its release (a platform call, the permission dialog) must not open the
  /// microphone: nobody is holding the button any more.
  var _press = 0;

  Future<void> _startTransmission(Contact contact) async {
    final press = ++_press;
    if (contact.policy.blocked) return;
    final permissions = widget.permissions;
    if (!await permissions.hasMicrophone()) {
      // After the rationale and the system prompt the finger is long gone:
      // the user presses again to talk.
      await _askMicrophone();
      return;
    }
    if (press != _press || !mounted) return;
    final start = widget.onStartTransmission;
    if (start != null) {
      start(contact);
    } else {
      await widget.session?.startTransmission(contact);
    }
  }

  /// The rationale before the system prompt; a snack bar to settings after a
  /// refusal (spec §12).
  Future<void> _askMicrophone() async {
    final permissions = widget.permissions;
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    final accepted = await PermissionRationaleDialog.show(
      context,
      icon: Icons.mic_none,
      title: l10n.permissionMicrophoneRationaleTitle,
      message: l10n.permissionMicrophoneRationaleMessage,
    );
    if (!accepted || !mounted) return;
    if (await permissions.requestMicrophone() || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(l10n.permissionMicrophoneDenied),
        action: SnackBarAction(
          label: l10n.permissionActionSettings,
          onPressed: () => unawaited(permissions.openSettings()),
        ),
      ),
    );
  }

  void _stopTransmission() {
    _press++;
    final stop = widget.onStopTransmission;
    if (stop != null) {
      stop();
    } else {
      unawaited(widget.session?.stopTransmission());
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        titleSpacing: Spacing.lg,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const BrandMark(),
            const SizedBox(width: Spacing.sm),
            Flexible(child: Text(l10n.appTitle)),
          ],
        ),
        actions: [
          if (widget.onSettings != null)
            IconButton(
              onPressed: widget.onSettings,
              icon: const Icon(Icons.settings_outlined),
              tooltip: l10n.listeningSettingsTitle,
            ),
          IconButton(
            onPressed: widget.onPair,
            icon: const Icon(Icons.qr_code_scanner),
            tooltip: l10n.homePair,
          ),
          const SizedBox(width: Spacing.xs),
        ],
      ),
      body: ValueListenableBuilder<List<Contact>>(
        valueListenable: widget.contacts,
        builder: (context, contacts, _) {
          final target = _target(contacts);
          return LayoutBuilder(
            builder: (context, constraints) {
              final side = constraints.maxWidth >= Breakpoints.medium;
              final panel = SafeArea(
                bottom: target == null || side,
                right: !side,
                child: _ContactsPanel(
                  contacts: contacts,
                  target: target,
                  screen: widget,
                  presence: widget.presence ?? _noPresence,
                  canReceive: widget.canReceiveListenable ?? _fixedCanReceive,
                  onSetReceiveState: _setReceiveState,
                  onSelect: (c) => setState(() => _selectedKey = c.publicKey),
                ),
              );
              if (target == null) return panel;

              final shortest = constraints.biggest.shortestSide;
              final dock = ValueListenableBuilder<SessionState>(
                valueListenable: _sessionState,
                builder: (context, state, _) =>
                    ValueListenableBuilder<Map<String, StatusState>>(
                      valueListenable: widget.presence ?? _noPresence,
                      builder: (context, presence, _) => PttDock(
                        target: target,
                        sessionState: state,
                        captureLevels: widget.captureLevels,
                        receivedLevels: widget.receivedLevels,
                        presence: presence[base64.encode(target.publicKey)],
                        side: side,
                        pttDiameter: (shortest * 0.3).clamp(
                          PttButton.minDiameter,
                          PttButton.defaultDiameter,
                        ),
                        onStart: () => unawaited(_startTransmission(target)),
                        onStop: _stopTransmission,
                        onAccept: (id) =>
                            unawaited(widget.session?.acceptIncoming(id)),
                        onReject: (id) =>
                            unawaited(widget.session?.rejectIncoming(id)),
                      ),
                    ),
              );
              if (!side) {
                return Column(
                  children: [
                    Expanded(child: panel),
                    // Huge text must not push the list off the screen: past
                    // this height the dock scrolls inside.
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: constraints.maxHeight * 0.7,
                      ),
                      child: dock,
                    ),
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: panel),
                  SizedBox(
                    width: (constraints.maxWidth * 0.42).clamp(
                      SignalRings.outerDiameter(PttButton.defaultDiameter) +
                          Spacing.xxl * 2,
                      maxContentWidth,
                    ),
                    child: dock,
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

/// Reception state, notices and contacts, scrolling as one (design.md §10):
/// the PTT dock stays put, everything else may scroll at large text sizes.
class _ContactsPanel extends StatelessWidget {
  const _ContactsPanel({
    required this.contacts,
    required this.target,
    required this.screen,
    required this.presence,
    required this.canReceive,
    required this.onSetReceiveState,
    required this.onSelect,
  });

  final List<Contact> contacts;
  final Contact? target;
  final HomeScreen screen;
  final ValueListenable<Map<String, StatusState>> presence;
  final ValueListenable<bool> canReceive;
  final ValueChanged<ReceiveState> onSetReceiveState;
  final ValueChanged<Contact> onSelect;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final target = this.target;
    const gutter = EdgeInsets.symmetric(horizontal: Spacing.lg);

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(
            Spacing.lg,
            Spacing.sm,
            Spacing.lg,
            Spacing.md,
          ),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SectionLabel(l10n.homeReceiveSection),
                const SizedBox(height: Spacing.sm),
                ValueListenableBuilder<bool>(
                  valueListenable: canReceive,
                  builder: (context, canReceive, _) =>
                      ValueListenableBuilder<ReceiveState>(
                        valueListenable: screen.receiveState,
                        builder: (context, state, _) => ReceiveStateSelector(
                          current: state,
                          canReceive: canReceive,
                          onChanged: onSetReceiveState,
                        ),
                      ),
                ),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(child: _Notices(screen: screen)),
        if (target == null)
          SliverFillRemaining(
            hasScrollBody: false,
            child: StateMessage(
              icon: Icons.people_outline,
              title: l10n.homeNoContactsTitle,
              message: l10n.homeNoContactsMessage,
              action: FilledButton.icon(
                onPressed: screen.onPair,
                icon: const Icon(Icons.qr_code_scanner),
                label: Text(l10n.homePair),
              ),
            ),
          )
        else ...[
          SliverPadding(
            padding: gutter.copyWith(top: Spacing.sm, bottom: Spacing.sm),
            sliver: SliverToBoxAdapter(
              child: SectionLabel(l10n.homeContactsSection),
            ),
          ),
          ValueListenableBuilder<Map<String, StatusState>>(
            valueListenable: presence,
            builder: (context, presence, _) => SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                Spacing.sm,
                0,
                Spacing.sm,
                Spacing.lg,
              ),
              sliver: SliverList.separated(
                itemCount: contacts.length,
                separatorBuilder: (_, _) => const SizedBox(height: Spacing.xs),
                itemBuilder: (context, i) {
                  final c = contacts[i];
                  return _ContactRow(
                    key: ValueKey(base64.encode(c.publicKey)),
                    contact: c,
                    selected: identical(c, target),
                    presence: presence[base64.encode(c.publicKey)],
                    screen: screen,
                    onSelect: () => onSelect(c),
                  );
                },
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// One contact and the dialogs behind its menu.
class _ContactRow extends StatelessWidget {
  const _ContactRow({
    super.key,
    required this.contact,
    required this.selected,
    required this.presence,
    required this.screen,
    required this.onSelect,
  });

  final Contact contact;
  final bool selected;
  final StatusState? presence;
  final HomeScreen screen;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) => ContactTile(
    contact: contact,
    selected: selected,
    presence: presence,
    onTap: onSelect,
    onToggleFavorite: () => unawaited(screen.onToggleFavorite(contact)),
    onToggleBlocked: () => unawaited(screen.onToggleBlocked(contact)),
    onRename: () => unawaited(_rename(context)),
    onEditPolicy: () => unawaited(_editPolicy(context)),
    onDelete: () => unawaited(_confirmDelete(context)),
  );

  Future<void> _rename(BuildContext context) async {
    final alias = await showDialog<String>(
      context: context,
      builder: (_) => _RenameDialog(initial: contact.alias),
    );
    if (alias == null) return;
    final saved = await screen.onRename(contact, alias);
    if (!saved && context.mounted) {
      _showError(context, AppLocalizations.of(context).contactRenameFailed);
    }
  }

  Future<void> _editPolicy(BuildContext context) async {
    final policy = await showDialog<ContactPolicy>(
      context: context,
      builder: (_) => ContactPolicyDialog(contact: contact),
    );
    if (policy == null) return;
    final saved = await screen.onUpdatePolicy(contact, policy);
    if (!saved && context.mounted) {
      _showError(context, AppLocalizations.of(context).contactPolicyFailed);
    }
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final name = contact.alias.isEmpty ? l10n.contactUnnamed : contact.alias;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.delete_outline),
        title: Text(l10n.contactDeleteTitle(name)),
        content: Text(l10n.contactDeleteMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: scheme.error,
              foregroundColor: scheme.onError,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(l10n.contactDeleteConfirm),
          ),
        ],
      ),
    );
    if (confirmed ?? false) await screen.onDeleteContact(contact);
  }

  static void _showError(BuildContext context, String message) =>
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
}

/// What may stop reception right now: the system killed the app before
/// (spec §12), or the network blocks peers (R-005).
class _Notices extends StatelessWidget {
  const _Notices({required this.screen});

  final HomeScreen screen;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final lastExit = screen.lastExitInfo;
    final isolation = screen.clientIsolationSuspected;
    const padding = EdgeInsets.fromLTRB(Spacing.lg, 0, Spacing.lg, Spacing.md);
    return Column(
      children: [
        if (lastExit != null)
          ValueListenableBuilder<ExitInfo?>(
            valueListenable: lastExit,
            builder: (context, exit, _) {
              if (exit == null || !exit.wasKilledBySystem) {
                return const SizedBox.shrink();
              }
              final time = MaterialLocalizations.of(context).formatTimeOfDay(
                TimeOfDay.fromDateTime(exit.timestamp),
                alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(
                  context,
                ),
              );
              final openSettings = screen.onOpenBatterySettings;
              return Padding(
                padding: padding,
                child: NoticeBanner(
                  tone: NoticeTone.warning,
                  icon: Icons.battery_alert,
                  title: l10n.safeDegradationTitle,
                  message: l10n.safeDegradationMessage(time),
                  onDismiss: screen.onDismissExitInfo,
                  dismissTooltip: l10n.safeDegradationActionDismiss,
                  actions: [
                    if (openSettings != null)
                      TextButton(
                        onPressed: openSettings,
                        child: Text(l10n.safeDegradationActionBattery),
                      ),
                  ],
                ),
              );
            },
          ),
        if (isolation != null)
          ValueListenableBuilder<bool>(
            valueListenable: isolation,
            builder: (context, suspected, _) => suspected
                ? Padding(
                    padding: padding,
                    child: NoticeBanner(
                      icon: Icons.wifi_find,
                      title: l10n.clientIsolationTitle,
                      message: l10n.clientIsolationMessage,
                    ),
                  )
                : const SizedBox.shrink(),
          ),
      ],
    );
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
        // Longest valid name: 32 code points (protocol v1 §2).
        maxLength: 32,
        decoration: InputDecoration(labelText: l10n.contactRenameLabel),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _controller.text),
          child: Text(l10n.contactRenameSave),
        ),
      ],
    );
  }
}
