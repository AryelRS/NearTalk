// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/painting.dart';

/// Fixed brand colors of the launcher icon, the splash and the master mark
/// (design.md §4.9). They never follow the theme: the icon looks the same on
/// every home screen. Inside the app the mark takes theme colors instead.
abstract final class BrandPalette {
  /// Deep teal night: the icon plate and the dark splash.
  static const ink = Color(0xFF071A1D);

  /// The device body on the icon.
  static const ice = Color(0xFFE6FBFC);

  /// Signal accent on dark: the waves and the talk button of the icon. Same
  /// hue as the dark theme's primary.
  static const signal = Color(0xFF00DBE7);

  /// Signal accent on light backgrounds (master mark) and the theme seed.
  static const signalOnLight = Color(0xFF00838A);

  /// Light splash background, close to the light theme's surface.
  static const mist = Color(0xFFEEFCFD);
}
