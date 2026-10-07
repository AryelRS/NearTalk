// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/app/theme/app_theme.dart';
import 'package:neartalk/app/theme/status_colors.dart';

/// WCAG 2.x contrast ratio.
double contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (la > lb ? la + 0.05 : lb + 0.05) / (la > lb ? lb + 0.05 : la + 0.05);
}

void main() {
  for (final (name, theme) in [
    ('light', AppTheme.light),
    ('dark', AppTheme.dark),
  ]) {
    group('$name theme', () {
      final status = theme.extension<StatusColors>()!;

      test('status pairs meet WCAG AA text contrast (4.5:1)', () {
        final pairs = {
          'available': status.available,
          'favoritesOnly': status.favoritesOnly,
          'doNotDisturb': status.doNotDisturb,
          'offline': status.offline,
        };
        pairs.forEach((key, pair) {
          expect(
            contrast(pair.container, pair.onContainer),
            greaterThanOrEqualTo(4.5),
            reason: key,
          );
        });
      });

      test('emergency band meets AAA contrast (7:1)', () {
        expect(
          contrast(status.emergency.container, status.emergency.onContainer),
          greaterThanOrEqualTo(7),
        );
      });

      test('uses ripple, not the shader-based InkSparkle', () {
        expect(theme.splashFactory, same(InkRipple.splashFactory));
      });
    });
  }
}
