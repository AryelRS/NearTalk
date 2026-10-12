// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:neartalk/app/theme/status_colors.dart';
import 'package:neartalk/app/theme/tokens.dart';
import 'package:neartalk/core/policy/policy.dart';
import 'package:neartalk/l10n/gen/app_localizations.dart';

/// Compact indicator combining icon + label (design.md §4.3, §5).
/// Never communicates by color alone (INV-008, spec §13).
class StatusChip extends StatelessWidget {
  const StatusChip({
    super.key,
    required this.icon,
    required this.label,
    required this.colors,
  });

  /// Builds a [StatusChip] displaying the given [state] with the appropriate
  /// localized string and [StatusColors] pair.
  factory StatusChip.forReceiveState(
    BuildContext context,
    ReceiveState state, {
    Key? key,
  }) {
    final l10n = AppLocalizations.of(context);
    final statusColors = StatusColors.of(context);
    return switch (state) {
      ReceiveState.available => StatusChip(
        key: key,
        icon: Icons.hearing,
        label: l10n.receiveStateAvailable,
        colors: statusColors.available,
      ),
      ReceiveState.favoritesOnly => StatusChip(
        key: key,
        icon: Icons.star,
        label: l10n.receiveStateFavoritesOnly,
        colors: statusColors.favoritesOnly,
      ),
      ReceiveState.doNotDisturb => StatusChip(
        key: key,
        icon: Icons.do_not_disturb_on,
        label: l10n.receiveStateDoNotDisturb,
        colors: statusColors.doNotDisturb,
      ),
      ReceiveState.offline => StatusChip(
        key: key,
        icon: Icons.link_off,
        label: l10n.receiveStateOffline,
        colors: statusColors.offline,
      ),
    };
  }

  final IconData icon;
  final String label;
  final ColorPair colors;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Container(
      decoration: BoxDecoration(
        color: colors.container,
        borderRadius: BorderRadius.circular(Radii.sm),
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: Spacing.sm,
        vertical: Spacing.xs,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: colors.onContainer),
          const SizedBox(width: Spacing.xs),
          Text(
            label,
            style: textTheme.labelMedium?.copyWith(
              color: colors.onContainer,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
