// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:neartalk/app/theme/tokens.dart';
import 'package:neartalk/core/contacts/contacts.dart';
import 'package:neartalk/core/protocol/control.dart';
import 'package:neartalk/core/session/session.dart';
import 'package:neartalk/features/home/ui/widgets/incoming_request_card.dart';
import 'package:neartalk/l10n/gen/app_localizations.dart';
import 'package:neartalk/shared/widgets/contact_avatar.dart';
import 'package:neartalk/shared/widgets/ptt_button.dart';
import 'package:neartalk/shared/widgets/section_label.dart';

/// The talking end of the home screen (spec §13, design.md §10): who the PTT
/// talks to, the incoming voice or request, and the PTT itself. Anchored at
/// the bottom in portrait (thumb reach) and on the side when wide.
class PttDock extends StatelessWidget {
  const PttDock({
    super.key,
    required this.target,
    required this.sessionState,
    this.captureLevels,
    this.receivedLevels,
    required this.presence,
    required this.side,
    required this.pttDiameter,
    required this.onStart,
    required this.onStop,
    required this.onAccept,
    required this.onReject,
  });

  final Contact target;
  final SessionState sessionState;
  final Stream<double>? captureLevels;
  final Stream<double>? receivedLevels;
  final StatusState? presence;

  /// Beside the list (wide windows) instead of below it.
  final bool side;
  final double pttDiameter;
  final VoidCallback onStart;
  final VoidCallback onStop;
  final ValueChanged<int> onAccept;
  final ValueChanged<int> onReject;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final state = sessionState;
    final name = target.alias.isEmpty ? l10n.contactUnnamed : target.alias;
    const corner = Radius.circular(Radii.xl);

    final header = switch (state) {
      SessionAsking(:final contact, :final sessionId) => IncomingRequestCard(
        contact: contact,
        onAccept: () => onAccept(sessionId),
        onReject: () => onReject(sessionId),
      ),
      SessionReceiving(:final contact, notifyOnly: false) => _Target(
        contact: contact,
        name: contact.alias.isEmpty ? l10n.contactUnnamed : contact.alias,
        presence: null,
        receiving: true,
      ),
      SessionReceiving(:final contact, :final notifyOnly) => _Receiving(
        contact: contact,
        notifyOnly: notifyOnly,
      ),
      _ => _Target(contact: target, name: name, presence: presence),
    };

    return Material(
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: side
            ? const BorderRadius.only(topLeft: corner, bottomLeft: corner)
            : const BorderRadius.only(topLeft: corner, topRight: corner),
      ),
      child: SafeArea(
        top: side,
        left: false,
        child: Center(
          // Below the list it is as tall as its content; beside it, it
          // centers the PTT in the full height.
          heightFactor: side ? null : 1,
          // The PTT is never scrolled out of reach; this only saves extreme
          // text sizes from clipping (design.md §10).
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              Spacing.lg,
              Spacing.lg,
              Spacing.lg,
              Spacing.md,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: maxContentWidth),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  header,
                  const SizedBox(height: Spacing.md),
                  Center(
                    child: PttButton(
                      sessionState: state,
                      captureLevels: captureLevels,
                      receivedLevels: receivedLevels,
                      contactName: name,
                      blocked: target.policy.blocked,
                      enabled: target.status == PairingStatus.paired,
                      toggleMode: MediaQuery.accessibleNavigationOf(context),
                      diameter: pttDiameter,
                      onStartTransmission: onStart,
                      onStopTransmission: onStop,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "Hablar con · Ana", so the recipient is never a guess (spec §6 step 1).
class _Target extends StatelessWidget {
  const _Target({
    required this.contact,
    required this.name,
    required this.presence,
    this.receiving = false,
  });

  final Contact contact;
  final String name;
  final StatusState? presence;
  final bool receiving;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return MergeSemantics(
      child: Row(
        children: [
          ContactAvatar(name: name, publicKey: contact.publicKey),
          const SizedBox(width: Spacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!receiving) SectionLabel(l10n.pttTargetSection),
                Text(name, style: theme.textTheme.titleMedium),
              ],
            ),
          ),
          if (contact.status == PairingStatus.paired &&
              !contact.policy.blocked &&
              presence == StatusState.available) ...[
            const SizedBox(width: Spacing.sm),
            Icon(
              Icons.sensors,
              size: IconSizes.md,
              color: theme.colorScheme.primary,
              semanticLabel: l10n.contactOnline,
            ),
          ],
        ],
      ),
    );
  }
}

/// Live incoming voice, or its silent notice on the lock screen (ADR-0014).
class _Receiving extends StatelessWidget {
  const _Receiving({required this.contact, required this.notifyOnly});

  final Contact contact;
  final bool notifyOnly;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final name = contact.alias.isEmpty ? l10n.contactUnnamed : contact.alias;
    return Semantics(
      container: true,
      liveRegion: true,
      child: Material(
        color: scheme.tertiaryContainer,
        shape: const StadiumBorder(),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: Spacing.lg,
            vertical: Spacing.md,
          ),
          child: Row(
            children: [
              ExcludeSemantics(
                child: Icon(
                  notifyOnly ? Icons.volume_off_outlined : Icons.volume_up,
                  color: scheme.onTertiaryContainer,
                ),
              ),
              const SizedBox(width: Spacing.md),
              Expanded(
                child: Text(
                  notifyOnly
                      ? l10n.pttReceivingSilent(name)
                      : l10n.pttReceiving(name),
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: scheme.onTertiaryContainer,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
