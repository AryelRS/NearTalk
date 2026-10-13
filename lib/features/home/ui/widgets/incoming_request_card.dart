// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:neartalk/app/theme/tokens.dart';
import 'package:neartalk/core/contacts/contacts.dart';
import 'package:neartalk/l10n/gen/app_localizations.dart';
import 'package:neartalk/shared/widgets/contact_avatar.dart';

/// "X quiere hablarte" for a contact whose voice needs my yes first
/// (`live_voice: ask`, OQ-001, INV-006). Nothing plays before «Escuchar»;
/// without an answer the session rejects it on its own (protocol v1 §8.2).
class IncomingRequestCard extends StatelessWidget {
  const IncomingRequestCard({
    super.key,
    required this.contact,
    required this.onAccept,
    required this.onReject,
  });

  final Contact contact;
  final VoidCallback onAccept;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final name = contact.alias.isEmpty ? l10n.contactUnnamed : contact.alias;

    return Semantics(
      container: true,
      liveRegion: true,
      child: Card(
        color: scheme.tertiaryContainer,
        child: Padding(
          padding: const EdgeInsets.all(Spacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  ContactAvatar(name: name, publicKey: contact.publicKey),
                  const SizedBox(width: Spacing.md),
                  Expanded(
                    child: Text(
                      l10n.incomingRequestTitle(name),
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: scheme.onTertiaryContainer,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Spacing.sm),
              Text(
                l10n.incomingRequestHint,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onTertiaryContainer,
                ),
              ),
              const SizedBox(height: Spacing.md),
              OverflowBar(
                alignment: MainAxisAlignment.end,
                spacing: Spacing.sm,
                overflowSpacing: Spacing.sm,
                overflowAlignment: OverflowBarAlignment.end,
                children: [
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: scheme.onTertiaryContainer,
                      side: BorderSide(color: scheme.onTertiaryContainer),
                    ),
                    onPressed: onReject,
                    child: Text(l10n.incomingRequestReject),
                  ),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: scheme.tertiary,
                      foregroundColor: scheme.onTertiary,
                    ),
                    onPressed: onAccept,
                    icon: const Icon(Icons.hearing),
                    label: Text(l10n.incomingRequestAccept),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
