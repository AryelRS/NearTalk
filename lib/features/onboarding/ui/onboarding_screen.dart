// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:neartalk/app/theme/tokens.dart';
import 'package:neartalk/l10n/gen/app_localizations.dart';
import 'package:neartalk/shared/widgets/brand_mark.dart';
import 'package:neartalk/shared/widgets/signal_rings.dart';
import 'package:neartalk/shared/window_size.dart';

/// First-run explanation of NearTalk's privacy model (spec §0–§3).
class OnboardingScreen extends StatelessWidget {
  const OnboardingScreen({super.key, required this.onContinue});

  final VoidCallback onContinue;

  /// The disc around the mark; its rings add [Spacing.md] × 3 each side.
  static const double _heroDiameter = 96;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final margin = WindowSize.of(context).margin;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: maxContentWidth),
            child: ListView(
              padding: EdgeInsets.all(margin),
              children: [
                const SizedBox(height: Spacing.lg),
                Center(
                  child: SignalRings(
                    diameter: _heroDiameter,
                    rings: 3,
                    gap: Spacing.md,
                    color: theme.colorScheme.primary,
                    child: DecoratedBox(
                      decoration: ShapeDecoration(
                        color: theme.colorScheme.surfaceContainerHigh,
                        shape: const CircleBorder(),
                      ),
                      child: const Center(
                        child: BrandMark(size: _heroDiameter * 0.7),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: Spacing.xl),
                Semantics(
                  header: true,
                  child: Text(
                    l10n.onboardingTitle,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineMedium,
                  ),
                ),
                const SizedBox(height: Spacing.xl),
                _Principle(
                  icon: Icons.graphic_eq,
                  title: l10n.onboardingLiveTitle,
                  body: l10n.onboardingLiveBody,
                ),
                _Principle(
                  icon: Icons.verified_user_outlined,
                  title: l10n.onboardingControlTitle,
                  body: l10n.onboardingControlBody,
                ),
                _Principle(
                  icon: Icons.wifi_tethering,
                  title: l10n.onboardingLocalTitle,
                  body: l10n.onboardingLocalBody,
                ),
                const SizedBox(height: Spacing.lg),
                FilledButton(
                  onPressed: onContinue,
                  child: Text(l10n.onboardingContinue),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Principle extends StatelessWidget {
  const _Principle({
    required this.icon,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: Spacing.xl),
      child: MergeSemantics(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(
              child: SizedBox.square(
                dimension: minTouchTarget - Spacing.sm,
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    color: scheme.secondaryContainer,
                    shape: const CircleBorder(),
                  ),
                  child: Icon(
                    icon,
                    size: IconSizes.md,
                    color: scheme.onSecondaryContainer,
                  ),
                ),
              ),
            ),
            const SizedBox(width: Spacing.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.titleMedium),
                  const SizedBox(height: Spacing.xs),
                  Text(
                    body,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
