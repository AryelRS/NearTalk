// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:neartalk/app/theme/status_colors.dart';
import 'package:neartalk/app/theme/tokens.dart';
import 'package:neartalk/core/contacts/contacts.dart';
import 'package:neartalk/core/protocol/control.dart';
import 'package:neartalk/l10n/gen/app_localizations.dart';

/// Contact list row with privacy-respecting state and accessible actions
/// (design.md §5, spec §13). Never displays "last seen" or read receipts.
class ContactTile extends StatelessWidget {
  const ContactTile({
    super.key,
    required this.contact,
    this.selected = false,
    this.onTap,
    this.presence,
    required this.onToggleFavorite,
    required this.onToggleBlocked,
    required this.onRename,
    required this.onEditPolicy,
    required this.onDelete,
  });

  final Contact contact;
  final bool selected;
  final StatusState? presence;
  final VoidCallback? onTap;
  final VoidCallback onToggleFavorite;
  final VoidCallback onToggleBlocked;
  final VoidCallback onRename;
  final VoidCallback onEditPolicy;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final statusColors = StatusColors.of(context);

    final isBlocked = contact.policy.blocked;
    final isFavorite = contact.policy.favorite;
    final isPending = contact.status == PairingStatus.pending;
    final isOnline = presence == StatusState.available;

    final leadingIcon = isBlocked
        ? Icons.block
        : isFavorite
        ? Icons.star
        : isOnline
        ? Icons.person
        : Icons.person_outline;

    final leadingColor = isBlocked
        ? theme.colorScheme.error
        : isFavorite
        ? statusColors.favoritesOnly.onContainer
        : isOnline
        ? statusColors.available.onContainer
        : theme.colorScheme.onSurfaceVariant;

    final title = contact.alias.isEmpty ? l10n.contactUnnamed : contact.alias;

    Widget? subtitle;
    if (isBlocked) {
      subtitle = Text(
        l10n.contactBlockedBadge,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.error,
          fontWeight: FontWeight.bold,
        ),
      );
    } else if (isPending) {
      subtitle = Text(
        l10n.contactPending,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      );
    } else if (isFavorite) {
      final text = isOnline
          ? '${l10n.contactFavoriteBadge} · ${l10n.contactOnline}'
          : l10n.contactFavoriteBadge;
      subtitle = Text(
        text,
        style: theme.textTheme.bodySmall?.copyWith(
          color: isOnline
              ? statusColors.available.onContainer
              : statusColors.favoritesOnly.onContainer,
          fontWeight: FontWeight.w500,
        ),
      );
    } else if (isOnline) {
      subtitle = Text(
        l10n.contactOnline,
        style: theme.textTheme.bodySmall?.copyWith(
          color: statusColors.available.onContainer,
          fontWeight: FontWeight.w500,
        ),
      );
    }

    return ListTile(
      selected: selected,
      leading: Icon(leadingIcon, color: leadingColor),
      title: Text(title),
      subtitle: subtitle,
      onTap: onTap,
      trailing: PopupMenuButton<_ContactAction>(
        icon: const Icon(Icons.more_vert),
        tooltip: l10n.contactOptions(title),
        onSelected: (action) {
          switch (action) {
            case _ContactAction.favorite:
              onToggleFavorite();
            case _ContactAction.block:
              onToggleBlocked();
            case _ContactAction.rename:
              onRename();
            case _ContactAction.permissions:
              onEditPolicy();
            case _ContactAction.delete:
              onDelete();
          }
        },
        itemBuilder: (context) => [
          PopupMenuItem(
            value: _ContactAction.favorite,
            child: Row(
              children: [
                Icon(
                  isFavorite ? Icons.star_border : Icons.star,
                  size: 20,
                  color: isFavorite
                      ? theme.colorScheme.onSurfaceVariant
                      : statusColors.favoritesOnly.onContainer,
                ),
                const SizedBox(width: Spacing.md),
                Expanded(
                  child: Text(
                    isFavorite ? l10n.contactUnfavorite : l10n.contactFavorite,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          PopupMenuItem(
            value: _ContactAction.block,
            child: Row(
              children: [
                Icon(
                  isBlocked ? Icons.lock_open : Icons.block,
                  size: 20,
                  color: isBlocked
                      ? theme.colorScheme.primary
                      : theme.colorScheme.error,
                ),
                const SizedBox(width: Spacing.md),
                Expanded(
                  child: Text(
                    isBlocked ? l10n.contactUnblock : l10n.contactBlock,
                    style: isBlocked
                        ? null
                        : TextStyle(color: theme.colorScheme.error),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          PopupMenuItem(
            value: _ContactAction.rename,
            child: Row(
              children: [
                const Icon(Icons.edit_outlined, size: 20),
                const SizedBox(width: Spacing.md),
                Expanded(
                  child: Text(
                    l10n.contactRenameTitle,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          PopupMenuItem(
            value: _ContactAction.permissions,
            child: Row(
              children: [
                const Icon(Icons.tune, size: 20),
                const SizedBox(width: Spacing.md),
                Expanded(
                  child: Text(
                    l10n.contactPermissionsTitle(title),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          const PopupMenuDivider(),
          PopupMenuItem(
            value: _ContactAction.delete,
            child: Row(
              children: [
                Icon(
                  Icons.delete_outline,
                  size: 20,
                  color: theme.colorScheme.error,
                ),
                const SizedBox(width: Spacing.md),
                Expanded(
                  child: Text(
                    l10n.contactDelete,
                    style: TextStyle(color: theme.colorScheme.error),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

enum _ContactAction { favorite, block, rename, permissions, delete }
