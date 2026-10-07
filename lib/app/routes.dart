// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:neartalk/features/home/ui/home_screen.dart';
import 'package:neartalk/features/onboarding/ui/onboarding_screen.dart';

/// Typed routes (ADR-0004). Features never import each other: navigation
/// between them is wired here and passed to screens as callbacks.
abstract final class Routes {
  // ponytail: onboarding shows on every launch; F1.2 persists that it was seen.
  static Widget initial() => const _Start();

  static Route<void> home() =>
      MaterialPageRoute(builder: (_) => const HomeScreen());
}

class _Start extends StatelessWidget {
  const _Start();

  @override
  Widget build(BuildContext context) => OnboardingScreen(
    onContinue: () => Navigator.of(context).pushReplacement(Routes.home()),
  );
}
