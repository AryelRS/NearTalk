// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/app/theme/app_theme.dart';
import 'package:neartalk/app/theme/brand.dart';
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
      final scheme = theme.colorScheme;

      test('status pairs meet WCAG AA text contrast (4.5:1)', () {
        final pairs = {
          'available': status.available,
          'favoritesOnly': status.favoritesOnly,
          'doNotDisturb': status.doNotDisturb,
          'offline': status.offline,
          'onAir': status.onAir,
        };
        pairs.forEach((key, pair) {
          expect(
            contrast(pair.container, pair.onContainer),
            greaterThanOrEqualTo(4.5),
            reason: key,
          );
        });
      });

      test('status foregrounds read on the page too (list facts)', () {
        // ContactTile writes these on the surface and on the selected row.
        for (final background in [scheme.surface, scheme.primaryContainer]) {
          for (final pair in [status.available, status.favoritesOnly]) {
            expect(
              contrast(pair.onContainer, background),
              greaterThanOrEqualTo(4.5),
            );
          }
        }
      });

      test('"Hablando" in the on-air color reads on the dock', () {
        expect(
          contrast(status.onAir.container, scheme.surfaceContainer),
          greaterThanOrEqualTo(4.5),
        );
      });

      test('on air never looks like idle, error or emergency', () {
        for (final other in [
          scheme.primary,
          scheme.error,
          status.emergency.container,
        ]) {
          expect(status.onAir.container, isNot(other));
        }
      });

      test('emergency band meets AAA contrast (7:1)', () {
        expect(
          contrast(status.emergency.container, status.emergency.onContainer),
          greaterThanOrEqualTo(7),
        );
      });

      test('the idle PTT disc meets AA (4.5:1) for its glyph', () {
        expect(
          contrast(scheme.primary, scheme.onPrimary),
          greaterThanOrEqualTo(4.5),
        );
      });

      test('incoming speech and selected contacts meet AA (4.5:1)', () {
        for (final pair in [
          (scheme.tertiary, scheme.onTertiary),
          (scheme.tertiaryContainer, scheme.onTertiaryContainer),
          (scheme.primaryContainer, scheme.onPrimaryContainer),
          (scheme.surface, scheme.onSurfaceVariant),
        ]) {
          expect(contrast(pair.$1, pair.$2), greaterThanOrEqualTo(4.5));
        }
        expect(scheme.tertiary, isNot(scheme.primary));
      });

      test('uses ripple, not the shader-based InkSparkle', () {
        expect(theme.splashFactory, same(InkRipple.splashFactory));
      });

      test('dialog action text meets AA on its tonal surface', () {
        for (final style in [
          theme.textButtonTheme.style!,
          theme.outlinedButtonTheme.style!,
        ]) {
          expect(
            contrast(
              style.foregroundColor!.resolve({})!,
              scheme.surfaceContainerHigh,
            ),
            greaterThanOrEqualTo(4.5),
          );
        }
      });
    });
  }

  test('the theme grows from the brand seed', () {
    expect(AppTheme.seed, BrandPalette.signalOnLight);
  });

  test('the icon palette keeps its parts apart (WCAG 1.4.11, 3:1)', () {
    expect(contrast(BrandPalette.ice, BrandPalette.ink), greaterThan(7));
    expect(contrast(BrandPalette.signal, BrandPalette.ink), greaterThan(3));
    expect(
      contrast(BrandPalette.signalOnLight, const Color(0xFFFFFFFF)),
      greaterThan(3),
      reason: 'the master mark on light backgrounds',
    );
  });
}
