// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:neartalk/app/theme/status_colors.dart';
import 'package:neartalk/app/theme/tokens.dart';
import 'package:neartalk/core/policy/policy.dart';
import 'package:neartalk/l10n/gen/app_localizations.dart';

/// Large, touch-friendly selector for the receiver's availability state
/// (spec §13, design.md §5). Never communicates state by color alone.
class ReceiveStateSelector extends StatelessWidget {
  const ReceiveStateSelector({
    super.key,
    required this.current,
    required this.onChanged,
    this.canReceive = true,
  });

  final ReceiveState current;
  final ValueChanged<ReceiveState> onChanged;

  /// Whether device connectivity currently allows receiving traffic.
  /// If false, a clear helper message is shown beneath (spec §4).
  final bool canReceive;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final statusColors = StatusColors.of(context);

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(Spacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                // In wide views without heavy text scaling, 4-in-a-row is fine;
                // otherwise use a 2x2 grid to prevent overflow at 200% text scale.
                final isWide = constraints.maxWidth >= Breakpoints.medium;
                final textScale = MediaQuery.textScalerOf(context).scale(1.0);
                final useSingleRow = isWide && textScale <= 1.3;

                final items = [
                  _Option(
                    state: ReceiveState.available,
                    label: l10n.receiveStateAvailable,
                    icon: Icons.hearing,
                    colors: statusColors.available,
                  ),
                  _Option(
                    state: ReceiveState.favoritesOnly,
                    label: l10n.receiveStateFavoritesOnly,
                    icon: Icons.star,
                    colors: statusColors.favoritesOnly,
                  ),
                  _Option(
                    state: ReceiveState.doNotDisturb,
                    label: l10n.receiveStateDoNotDisturb,
                    icon: Icons.do_not_disturb_on,
                    colors: statusColors.doNotDisturb,
                  ),
                  _Option(
                    state: ReceiveState.offline,
                    label: l10n.receiveStateOffline,
                    icon: Icons.link_off,
                    colors: statusColors.offline,
                  ),
                ];

                if (useSingleRow) {
                  return Row(
                    children: [
                      for (var i = 0; i < items.length; i++) ...[
                        if (i > 0) const SizedBox(width: Spacing.sm),
                        Expanded(child: _buildButton(context, items[i])),
                      ],
                    ],
                  );
                }

                return Column(
                  children: [
                    Row(
                      children: [
                        Expanded(child: _buildButton(context, items[0])),
                        const SizedBox(width: Spacing.sm),
                        Expanded(child: _buildButton(context, items[1])),
                      ],
                    ),
                    const SizedBox(height: Spacing.sm),
                    Row(
                      children: [
                        Expanded(child: _buildButton(context, items[2])),
                        const SizedBox(width: Spacing.sm),
                        Expanded(child: _buildButton(context, items[3])),
                      ],
                    ),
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
                    size: 16,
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
        ),
      ),
    );
  }

  Widget _buildButton(BuildContext context, _Option option) {
    final theme = Theme.of(context);
    final isSelected = current == option.state;

    final backgroundColor = isSelected
        ? option.colors.container
        : theme.colorScheme.surfaceContainerHigh;
    final foregroundColor = isSelected
        ? option.colors.onContainer
        : theme.colorScheme.onSurfaceVariant;

    return Semantics(
      button: true,
      selected: isSelected,
      label: option.label,
      child: Material(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(Radii.md),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            if (!isSelected) {
              HapticFeedback.selectionClick();
              onChanged(option.state);
            }
          },
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: minTouchTarget),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: Spacing.sm,
                vertical: Spacing.sm,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    option.icon,
                    size: 20,
                    color: foregroundColor,
                  ),
                  const SizedBox(width: Spacing.xs),
                  Flexible(
                    child: Text(
                      option.label,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: foregroundColor,
                        fontWeight:
                            isSelected ? FontWeight.bold : FontWeight.w500,
                      ),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 2,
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
    required this.colors,
  });

  final ReceiveState state;
  final String label;
  final IconData icon;
  final ColorPair colors;
}
