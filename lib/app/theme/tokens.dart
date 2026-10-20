// SPDX-License-Identifier: GPL-3.0-or-later

/// Primitive layout tokens (design.md §3). Widgets use these instead of
/// hardcoded numbers. Colors live in `AppTheme`, `StatusColors` and
/// `BrandPalette`; motion uses Flutter's Material 3 `Durations` and `Easing`.
library;

/// 4 dp spacing grid.
abstract final class Spacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
  static const double xxxl = 48;
}

/// Corner radii. Material 3 shape scale subset used by NearTalk.
abstract final class Radii {
  /// Chips, small badges.
  static const double sm = 8;

  /// Fields, menus and snack bars.
  static const double md = 12;

  /// Cards, list rows and receive-state tiles.
  static const double lg = 16;

  /// Dialogs and the PTT dock.
  static const double xl = 28;
}

/// Icon sizes (design.md §4.8).
abstract final class IconSizes {
  /// Inline with small labels (chips, presence line).
  static const double sm = 16;

  /// Menus and receive-state tiles.
  static const double md = 20;

  /// Material default.
  static const double lg = 24;

  /// The PTT glyph.
  static const double xl = 32;

  /// State messages and dialog heroes.
  static const double hero = 48;
}

/// Material 3 window size classes (width breakpoints, logical pixels).
abstract final class Breakpoints {
  static const double medium = 600;
  static const double expanded = 840;
  static const double large = 1200;
}

/// Minimum interactive size (Material / WCAG 2.5.8 target size).
const double minTouchTarget = 48;

/// Maximum width of reading content on medium and larger windows.
const double maxContentWidth = 560;
