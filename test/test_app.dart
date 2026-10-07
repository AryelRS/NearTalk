// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:neartalk/app/theme/app_theme.dart';
import 'package:neartalk/l10n/gen/app_localizations.dart';

/// Wraps [home] with NearTalk's theme and Spanish localizations.
Widget testApp(Widget home, {bool dark = false}) => MaterialApp(
  theme: dark ? AppTheme.dark : AppTheme.light,
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: home,
);

/// Window sizes from design.md §10: small phone, large phone, landscape, tablet.
const testWindowSizes = [
  Size(320, 640),
  Size(411, 891),
  Size(891, 411),
  Size(1280, 800),
];
