// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:neartalk/app/theme/status_colors.dart';
import 'package:neartalk/app/theme/tokens.dart';
import 'package:neartalk/core/contacts/contacts.dart';
import 'package:neartalk/core/protocol/control.dart';
import 'package:neartalk/l10n/gen/app_localizations.dart';
import 'package:neartalk/shared/widgets/contact_avatar.dart';

/// Contact row with privacy-respecting state and accessible actions
/// (design.md §5, spec §13). Never displays "last seen" or read receipts.
/// Tapping selects the contact as the PTT recipient; everything else is in
/// the options menu.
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
    final status = StatusColors.of(context);

    final isBlocked = contact.policy.blocked;
    final isFavorite = contact.policy.favorite;
    final isPending = contact.status == PairingStatus.pending;
    final isUnpaired = contact.status == PairingStatus.unpaired;
    final isOnline =
        contact.status == PairingStatus.paired &&
        presence == StatusState.available;
    final title = contact.alias.isEmpty ? l10n.contactUnnamed : contact.alias;

    // Blocked hides everything else: it takes precedence (spec §5).
    final facts = <_Fact>[
      if (isBlocked)
        _Fact(Icons.block, l10n.contactBlockedBadge, theme.colorScheme.error)
      else ...[
        if (isUnpaired)
          _Fact(
            Icons.link_off,
            l10n.contactUnpaired,
            theme.colorScheme.onSurfaceVariant,
          ),
        if (isPending)
          _Fact(
            Icons.hourglass_empty,
            l10n.contactPending,
            theme.colorScheme.onSurfaceVariant,
          ),
        if (isFavorite)
          _Fact(
            Icons.star,
            l10n.contactFavoriteBadge,
            status.favoritesOnly.onContainer,
          ),
        if (isOnline)
          _Fact(
            Icons.sensors,
            l10n.contactOnline,
            status.available.onContainer,
          ),
      ],
    ];

    return ListTile(
      selected: selected,
      minVerticalPadding: Spacing.md,
      leading: ContactAvatar(
        name: title,
        publicKey: contact.publicKey,
        icon: isBlocked ? Icons.block : null,
      ),
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: facts.isEmpty
          ? null
          : Wrap(
              spacing: Spacing.md,
              runSpacing: Spacing.xs,
              children: [for (final fact in facts) _FactLabel(fact)],
            ),
      onTap: onTap,
      trailing: PopupMenuButton<_ContactAction>(
        icon: const Icon(Icons.more_vert),
        tooltip: l10n.contactOptions(title),
        onSelected: (action) => switch (action) {
          _ContactAction.favorite => onToggleFavorite(),
          _ContactAction.block => onToggleBlocked(),
          _ContactAction.rename => onRename(),
          _ContactAction.permissions => onEditPolicy(),
          _ContactAction.delete => onDelete(),
        },
        itemBuilder: (context) => [
          _menuItem(
            _ContactAction.favorite,
            isFavorite ? Icons.star_border : Icons.star,
            isFavorite ? l10n.contactUnfavorite : l10n.contactFavorite,
          ),
          _menuItem(
            _ContactAction.permissions,
            Icons.tune,
            l10n.contactPermissionsTitle(title),
          ),
          _menuItem(
            _ContactAction.rename,
            Icons.edit_outlined,
            l10n.contactRenameTitle,
          ),
          const PopupMenuDivider(),
          _menuItem(
            _ContactAction.block,
            isBlocked ? Icons.lock_open : Icons.block,
            isBlocked ? l10n.contactUnblock : l10n.contactBlock,
            danger: !isBlocked,
          ),
          _menuItem(
            _ContactAction.delete,
            Icons.delete_outline,
            l10n.contactDelete,
            danger: true,
          ),
        ],
      ),
    );
  }

  PopupMenuItem<_ContactAction> _menuItem(
    _ContactAction action,
    IconData icon,
    String label, {
    bool danger = false,
  }) => PopupMenuItem(
    value: action,
    child: _MenuRow(icon: icon, label: label, danger: danger),
  );
}

enum _ContactAction { favorite, permissions, rename, block, delete }

class _Fact {
  const _Fact(this.icon, this.label, this.color);

  final IconData icon;
  final String label;
  final Color color;
}

class _FactLabel extends StatelessWidget {
  const _FactLabel(this.fact);

  final _Fact fact;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: fact.color,
      fontWeight: FontWeight.w600,
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(
          child: Icon(
            fact.icon == Icons.sensors ? Icons.circle : fact.icon,
            size: fact.icon == Icons.sensors ? Spacing.sm : IconSizes.sm,
            color: fact.color,
          ),
        ),
        const SizedBox(width: Spacing.xs),
        Flexible(child: Text(fact.label, style: style)),
      ],
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({
    required this.icon,
    required this.label,
    required this.danger,
  });

  final IconData icon;
  final String label;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = danger ? scheme.error : scheme.onSurface;
    return Row(
      children: [
        Icon(icon, size: IconSizes.md, color: color),
        const SizedBox(width: Spacing.md),
        Expanded(
          child: Text(
            label,
            style: DefaultTextStyle.of(context).style.copyWith(color: color),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
