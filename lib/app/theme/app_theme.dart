// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:neartalk/app/theme/status_colors.dart';
import 'package:neartalk/app/theme/tokens.dart';

/// NearTalk theme: Material 3 base + minimal custom layer (ADR-0003,
/// design.md §4). Override a Material default only when NearTalk's identity
/// or the GPU rule requires it, and say why next to the override.
abstract final class AppTheme {
  /// Brand seed. Changing it requires re-running the contrast tests.
  static const Color seed = Color(0xFF2E5E7E);

  static final ThemeData light = _build(Brightness.light);
  static final ThemeData dark = _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final scheme = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: brightness,
    );
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(Radii.md),
    );

    return ThemeData(
      colorScheme: scheme,
      // M3 defaults to InkSparkle on Android, a fragment shader. The plain
      // ripple gives the same feedback without the shader (design.md §8).
      splashFactory: InkRipple.splashFactory,
      extensions: [
        if (brightness == Brightness.light)
          StatusColors.light
        else
          StatusColors.dark,
      ],
      // Flat, tonal surfaces instead of shadows (design.md §4.6).
      appBarTheme: const AppBarTheme(
        centerTitle: false,
        scrolledUnderElevation: 0,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surfaceContainerLow,
        shape: shape,
        margin: EdgeInsets.zero,
      ),
      dialogTheme: DialogThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.xl),
        ),
      ),
    );
  }
}
