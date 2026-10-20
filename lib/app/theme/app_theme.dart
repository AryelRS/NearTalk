// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:neartalk/app/theme/brand.dart';
import 'package:neartalk/app/theme/status_colors.dart';
import 'package:neartalk/app/theme/tokens.dart';

/// NearTalk theme: Material 3 base + the "Señal" layer (ADR-0003,
/// design.md §4). Override a Material default only when NearTalk's identity,
/// accessibility or the GPU rule requires it, and say why next to it.
abstract final class AppTheme {
  /// Brand seed. Changing it requires re-running the contrast tests.
  static const Color seed = BrandPalette.signalOnLight;

  static final ThemeData light = _build(Brightness.light);
  static final ThemeData dark = _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    // `vibrant` keeps the seed's chroma: a luminous signal cyan and teal-black
    // surfaces in dark, instead of tonalSpot's grey teal (design.md §4.2).
    final generated = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: brightness,
      dynamicSchemeVariant: DynamicSchemeVariant.vibrant,
    );
    // Neutral surfaces keep the contact list calm; incoming speech has its
    // own indigo roles, independent of the outgoing teal signal.
    final scheme = brightness == Brightness.light
        ? generated.copyWith(
            primary: const Color(0xFF087C80),
            onPrimary: const Color(0xFFFFFFFF),
            primaryContainer: const Color(0xFFBDECEF),
            onPrimaryContainer: const Color(0xFF103D40),
            surface: const Color(0xFFF7FAFA),
            surfaceContainerLow: const Color(0xFFF1F6F6),
            surfaceContainer: const Color(0xFFEAF1F1),
            surfaceContainerHigh: const Color(0xFFDFE8E8),
            onSurface: const Color(0xFF172122),
            onSurfaceVariant: const Color(0xFF596667),
            outlineVariant: const Color(0xFFCAD5D5),
            tertiary: const Color(0xFF4354BC),
            onTertiary: const Color(0xFFFFFFFF),
            tertiaryContainer: const Color(0xFFE0E3FF),
            onTertiaryContainer: const Color(0xFF17246F),
          )
        : generated.copyWith(
            tertiary: const Color(0xFFBCC3FF),
            onTertiary: const Color(0xFF15216A),
            tertiaryContainer: const Color(0xFF303F98),
            onTertiaryContainer: const Color(0xFFE0E3FF),
          );
    final base = ThemeData(useMaterial3: true, colorScheme: scheme);
    final text = _textTheme(base.textTheme);
    RoundedRectangleBorder rounded(double radius) =>
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius));
    // Field use, sometimes under stress: buttons as tall as a touch target.
    const buttonSize = Size(64, minTouchTarget);

    return base.copyWith(
      textTheme: text,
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
      appBarTheme: AppBarTheme(
        centerTitle: false,
        scrolledUnderElevation: 0,
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surfaceContainerLow,
        shape: rounded(Radii.lg),
        margin: EdgeInsets.zero,
      ),
      // Rows are rounded tiles of the list; the selected one is the PTT
      // target, so selection must read at a glance (design.md §5).
      listTileTheme: ListTileThemeData(
        shape: rounded(Radii.lg),
        selectedTileColor: scheme.primaryContainer,
        selectedColor: scheme.onPrimaryContainer,
        iconColor: scheme.onSurfaceVariant,
        contentPadding: const EdgeInsets.symmetric(horizontal: Spacing.md),
      ),
      dialogTheme: DialogThemeData(
        shape: rounded(Radii.xl),
        backgroundColor: scheme.surfaceContainerHigh,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: buttonSize,
          textStyle: text.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: buttonSize,
          textStyle: text.labelLarge,
          // Brand primary is tuned for filled controls; its deeper container
          // foreground also reads on the darker dialog surface in light mode.
          foregroundColor: brightness == Brightness.light
              ? scheme.onPrimaryContainer
              : scheme.primary,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: buttonSize,
          textStyle: text.labelLarge,
          foregroundColor: brightness == Brightness.light
              ? scheme.onPrimaryContainer
              : scheme.primary,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Radii.md),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        shape: rounded(Radii.md),
        color: scheme.surfaceContainer,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: rounded(Radii.md),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
        space: 1,
        thickness: 1,
      ),
    );
  }

  /// The M3 type scale with an instrument feel: firmer titles, tighter
  /// headlines. Sizes stay M3's, so text scaling behaves as everywhere.
  static TextTheme _textTheme(TextTheme base) => base.copyWith(
    headlineMedium: base.headlineMedium?.copyWith(
      fontWeight: FontWeight.w700,
      letterSpacing: -0.5,
    ),
    headlineSmall: base.headlineSmall?.copyWith(
      fontWeight: FontWeight.w600,
      letterSpacing: -0.25,
    ),
    titleLarge: base.titleLarge?.copyWith(fontWeight: FontWeight.w600),
    titleMedium: base.titleMedium?.copyWith(fontWeight: FontWeight.w600),
    labelLarge: base.labelLarge?.copyWith(fontWeight: FontWeight.w600),
  );
}
