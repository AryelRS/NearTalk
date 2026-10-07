// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:neartalk/app/theme/tokens.dart';
import 'package:neartalk/l10n/gen/app_localizations.dart';
import 'package:neartalk/shared/window_size.dart';

/// First-run explanation of NearTalk's privacy model (spec §0–§3).
class OnboardingScreen extends StatelessWidget {
  const OnboardingScreen({super.key, required this.onContinue});

  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final margin = WindowSize.of(context).margin;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: maxContentWidth),
            child: ListView(
              padding: EdgeInsets.all(margin),
              children: [
                const SizedBox(height: Spacing.xl),
                Semantics(
                  header: true,
                  child: Text(
                    l10n.onboardingTitle,
                    style: Theme.of(context).textTheme.headlineMedium,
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
                const SizedBox(height: Spacing.xl),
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
    return Padding(
      padding: const EdgeInsets.only(bottom: Spacing.xl),
      child: MergeSemantics(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(
              child: Icon(icon, color: theme.colorScheme.primary),
            ),
            const SizedBox(width: Spacing.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.titleMedium),
                  const SizedBox(height: Spacing.xs),
                  Text(body, style: theme.textTheme.bodyMedium),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
