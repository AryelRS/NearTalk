// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';

/// A background/foreground pair. The foreground must keep >= 4.5:1 contrast
/// on the background (verified in test/app/theme/status_colors_test.dart).
@immutable
class ColorPair {
  const ColorPair(this.container, this.onContainer);

  final Color container;
  final Color onContainer;
}

/// Semantic colors the Material 3 `ColorScheme` has no roles for: reception
/// states, the PTT on air and the emergency band (design.md §4.3).
///
/// Color never carries meaning alone: every status is shown with icon + label.
@immutable
class StatusColors extends ThemeExtension<StatusColors> {
  const StatusColors({
    required this.available,
    required this.favoritesOnly,
    required this.doNotDisturb,
    required this.offline,
    required this.onAir,
    required this.emergency,
  });

  final ColorPair available;
  final ColorPair favoritesOnly;
  final ColorPair doNotDisturb;
  final ColorPair offline;

  /// The PTT while transmitting: the radio "on air" lamp, warm so it never
  /// reads as the signal cyan of the idle button nor as an error.
  final ColorPair onAir;

  /// Public emergency channel band. Same in both themes: maximum contrast.
  final ColorPair emergency;

  static const light = StatusColors(
    available: ColorPair(Color(0xFFCDEFD3), Color(0xFF0B3D1A)),
    favoritesOnly: ColorPair(Color(0xFFEADDFF), Color(0xFF25005A)),
    doNotDisturb: ColorPair(Color(0xFFFFDAD6), Color(0xFF410002)),
    offline: ColorPair(Color(0xFFE2E2E6), Color(0xFF2F3033)),
    onAir: ColorPair(Color(0xFFB93A0A), Color(0xFFFFFFFF)),
    emergency: ColorPair(Color(0xFFFFB300), Color(0xFF000000)),
  );

  static const dark = StatusColors(
    available: ColorPair(Color(0xFF1F4D2B), Color(0xFFBFF0C8)),
    favoritesOnly: ColorPair(Color(0xFF4A2C7A), Color(0xFFEADDFF)),
    doNotDisturb: ColorPair(Color(0xFF7A1F1A), Color(0xFFFFDAD6)),
    offline: ColorPair(Color(0xFF3A3B3F), Color(0xFFE2E2E6)),
    onAir: ColorPair(Color(0xFFFF8A4C), Color(0xFF3B0F00)),
    emergency: ColorPair(Color(0xFFFFB300), Color(0xFF000000)),
  );

  static StatusColors of(BuildContext context) =>
      Theme.of(context).extension<StatusColors>()!;

  @override
  StatusColors copyWith({
    ColorPair? available,
    ColorPair? favoritesOnly,
    ColorPair? doNotDisturb,
    ColorPair? offline,
    ColorPair? onAir,
    ColorPair? emergency,
  }) => StatusColors(
    available: available ?? this.available,
    favoritesOnly: favoritesOnly ?? this.favoritesOnly,
    doNotDisturb: doNotDisturb ?? this.doNotDisturb,
    offline: offline ?? this.offline,
    onAir: onAir ?? this.onAir,
    emergency: emergency ?? this.emergency,
  );

  // ponytail: snaps instead of interpolating; theme switches are instant for
  // status colors. Interpolate per pair if a visible transition is wanted.
  @override
  StatusColors lerp(StatusColors? other, double t) =>
      other == null || t < 0.5 ? this : other;
}
