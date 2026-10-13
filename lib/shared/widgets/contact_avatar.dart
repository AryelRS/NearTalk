// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:neartalk/app/theme/tokens.dart';

/// A contact's initial in a tonal circle (design.md §5). The tone comes from
/// the public key, so it survives renames and two "Ana" still differ.
/// Decorative: the name is always next to it.
class ContactAvatar extends StatelessWidget {
  const ContactAvatar({
    super.key,
    required this.name,
    required this.publicKey,
    this.icon,
    this.size = minTouchTarget - Spacing.sm,
  });

  final String name;
  final List<int> publicKey;

  /// Replaces the initial (for example, blocked).
  final IconData? icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    // Not secondaryContainer: it is the selected row's color (ListTileTheme),
    // and the circle would vanish on the PTT recipient.
    final tones = [
      (scheme.primaryContainer, scheme.onPrimaryContainer),
      (scheme.tertiaryContainer, scheme.onTertiaryContainer),
      (scheme.surfaceContainerHighest, scheme.onSurface),
    ];
    final icon = this.icon;
    final seed = publicKey.fold(0, (a, b) => a + b);
    final (background, foreground) = icon == null
        ? tones[seed % tones.length]
        : (scheme.surfaceContainerHighest, scheme.onSurfaceVariant);
    final initial = name.trim().isEmpty
        ? '?'
        : name.trim().characters.first.toUpperCase();

    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: background,
            shape: const CircleBorder(),
          ),
          child: Padding(
            padding: EdgeInsets.all(size / 4),
            child: Center(
              child: icon != null
                  ? Icon(icon, color: foreground, size: size / 2)
                  // Large text shrinks to the circle instead of overflowing;
                  // the name beside it carries the scaled text.
                  : FittedBox(
                      child: Text(
                        initial,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: foreground,
                        ),
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
