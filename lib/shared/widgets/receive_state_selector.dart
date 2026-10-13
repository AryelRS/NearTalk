// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:neartalk/app/theme/motion.dart';
import 'package:neartalk/app/theme/status_colors.dart';
import 'package:neartalk/app/theme/tokens.dart';
import 'package:neartalk/core/policy/policy.dart';
import 'package:neartalk/l10n/gen/app_localizations.dart';

/// Large, touch-friendly selector for the receiver's availability state
/// (spec §13, design.md §5). The selected state shows its status color,
/// a filled icon, a border and bold text: never color alone.
class ReceiveStateSelector extends StatelessWidget {
  const ReceiveStateSelector({
    super.key,
    required this.current,
    required this.onChanged,
    this.canReceive = true,
  });

  /// Unscaled widths (dp ÷ text scale) from which tiles go 4 or 2 per row:
  /// each tile then has room for icon + "Desconectado" on one line.
  static const double _fourPerRow = 640;
  static const double _twoPerRow = 300;

  final ReceiveState current;
  final ValueChanged<ReceiveState> onChanged;

  /// Whether device connectivity currently allows receiving traffic.
  /// If false, a clear helper message is shown beneath (spec §4).
  final bool canReceive;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final status = StatusColors.of(context);

    final options = [
      _Option(
        state: ReceiveState.available,
        label: l10n.receiveStateAvailable,
        icon: Icons.hearing,
        selectedIcon: Icons.hearing,
        colors: status.available,
      ),
      _Option(
        state: ReceiveState.favoritesOnly,
        label: l10n.receiveStateFavoritesOnly,
        icon: Icons.star_border,
        selectedIcon: Icons.star,
        colors: status.favoritesOnly,
      ),
      _Option(
        state: ReceiveState.doNotDisturb,
        label: l10n.receiveStateDoNotDisturb,
        icon: Icons.do_not_disturb_on_outlined,
        selectedIcon: Icons.do_not_disturb_on,
        colors: status.doNotDisturb,
      ),
      _Option(
        state: ReceiveState.offline,
        label: l10n.receiveStateOffline,
        icon: Icons.link_off,
        selectedIcon: Icons.link_off,
        colors: status.offline,
      ),
    ];
    Widget tile(_Option option) => _StateTile(
      option: option,
      selected: option.state == current,
      onTap: () {
        if (option.state == current) return;
        HapticFeedback.selectionClick();
        onChanged(option.state);
      },
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            // As many per row as fit the longest label ("Desconectado")
            // whole: 4, 2 or 1. Words never break, at 200 % text either
            // (design.md §11).
            final room =
                constraints.maxWidth /
                MediaQuery.textScalerOf(context).scale(1);
            final perRow = room >= _fourPerRow
                ? 4
                : (room >= _twoPerRow ? 2 : 1);
            return Column(
              children: [
                for (
                  var start = 0;
                  start < options.length;
                  start += perRow
                ) ...[
                  if (start > 0) const SizedBox(height: Spacing.sm),
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = start; i < start + perRow; i++) ...[
                          if (i > start) const SizedBox(width: Spacing.sm),
                          Expanded(child: tile(options[i])),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            );
          },
        ),
        if (!canReceive &&
            (current == ReceiveState.available ||
                current == ReceiveState.favoritesOnly)) ...[
          const SizedBox(height: Spacing.sm),
          Row(
            children: [
              Icon(
                Icons.info_outline,
                size: IconSizes.sm,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: Spacing.xs),
              Expanded(
                child: Text(
                  l10n.receiveStateCannotReceive,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _StateTile extends StatelessWidget {
  const _StateTile({
    required this.option,
    required this.selected,
    required this.onTap,
  });

  final _Option option;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final background = selected
        ? option.colors.container
        : scheme.surfaceContainerLow;
    final foreground = selected
        ? option.colors.onContainer
        : scheme.onSurfaceVariant;

    return Semantics(
      button: true,
      selected: selected,
      label: option.label,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: background,
        animationDuration: motionDuration(context, Durations.short4),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.md),
          side: BorderSide(
            color: selected ? option.colors.onContainer : scheme.outlineVariant,
            width: selected ? 2 : 1,
          ),
        ),
        child: InkWell(
          customBorder: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.md),
          ),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: minTouchTarget + Spacing.sm,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: Spacing.sm,
                vertical: Spacing.sm,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    selected ? option.selectedIcon : option.icon,
                    size: IconSizes.md,
                    color: foreground,
                  ),
                  const SizedBox(width: Spacing.sm),
                  Flexible(
                    child: Text(
                      option.label,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: foreground,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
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

class _Option {
  const _Option({
    required this.state,
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.colors,
  });

  final ReceiveState state;
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final ColorPair colors;
}
