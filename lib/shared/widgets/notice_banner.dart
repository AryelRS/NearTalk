// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:neartalk/app/theme/tokens.dart';

/// How much a notice matters: [warning] when reception is at risk.
enum NoticeTone { info, warning }

/// An inline banner for something the user should know now (design.md §5):
/// icon + message, optional title, actions and dismiss. Announced by
/// TalkBack when it appears.
class NoticeBanner extends StatelessWidget {
  const NoticeBanner({
    super.key,
    required this.icon,
    required this.message,
    this.title,
    this.tone = NoticeTone.info,
    this.actions = const [],
    this.onDismiss,
    this.dismissTooltip,
  });

  final IconData icon;
  final String message;
  final String? title;
  final NoticeTone tone;

  /// Usually [TextButton]s; they take the banner's foreground color.
  final List<Widget> actions;
  final VoidCallback? onDismiss;
  final String? dismissTooltip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final (background, foreground) = switch (tone) {
      NoticeTone.info => (
        scheme.secondaryContainer,
        scheme.onSecondaryContainer,
      ),
      NoticeTone.warning => (scheme.errorContainer, scheme.onErrorContainer),
    };
    final title = this.title;
    final onDismiss = this.onDismiss;

    return Semantics(
      container: true,
      liveRegion: true,
      child: Material(
        color: background,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.lg),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            Spacing.lg,
            Spacing.md,
            Spacing.sm,
            Spacing.md,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: Spacing.xs / 2),
                    child: ExcludeSemantics(
                      child: Icon(icon, color: foreground, size: IconSizes.md),
                    ),
                  ),
                  const SizedBox(width: Spacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (title != null)
                          Text(
                            title,
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: foreground,
                            ),
                          ),
                        Text(
                          message,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: foreground,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (onDismiss != null)
                    IconButton(
                      icon: const Icon(Icons.close),
                      color: foreground,
                      tooltip: dismissTooltip,
                      onPressed: onDismiss,
                    )
                  else
                    const SizedBox(width: Spacing.sm),
                ],
              ),
              if (actions.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(
                    left: IconSizes.md + Spacing.xs,
                  ),
                  child: TextButtonTheme(
                    data: TextButtonThemeData(
                      style: TextButton.styleFrom(foregroundColor: foreground),
                    ),
                    child: Wrap(spacing: Spacing.sm, children: actions),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
