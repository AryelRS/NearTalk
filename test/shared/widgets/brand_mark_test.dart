// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/shared/widgets/brand_mark.dart';

import '../../test_app.dart';

/// Farthest point of [r] from [c], rounded corners included.
double _farthest(RRect r, Offset c) {
  final radius = r.tlRadiusX;
  var best = 0.0;
  for (final corner in [
    Offset(r.left + radius, r.top + radius),
    Offset(r.right - radius, r.top + radius),
    Offset(r.left + radius, r.bottom - radius),
    Offset(r.right - radius, r.bottom - radius),
  ]) {
    best = math.max(best, (corner - c).distance + radius);
  }
  return best;
}

void main() {
  const center = Offset(
    BrandMarkGeometry.canvas / 2,
    BrandMarkGeometry.canvas / 2,
  );

  group('BrandMarkGeometry (Android adaptive icon, 108 units)', () {
    test('every part stays inside the visible 72-unit circle', () {
      // Any launcher mask shows at least this circle (radius 36).
      const visible = 36.0;
      expect(_farthest(BrandMarkGeometry.bodyRRect, center), lessThan(visible));
      expect(
        _farthest(BrandMarkGeometry.antennaRRect, center),
        lessThan(visible),
      );
      for (final radius in BrandMarkGeometry.waveRadii) {
        final outer = radius + BrandMarkGeometry.waveWidth / 2;
        for (var t = 0.0; t <= 1; t += 0.05) {
          final angle =
              BrandMarkGeometry.waveStart + t * BrandMarkGeometry.waveSweep;
          final point =
              BrandMarkGeometry.waveCenter +
              Offset(math.cos(angle), math.sin(angle)) * outer;
          expect((point - center).distance, lessThan(visible));
        }
      }
    });

    test('the frame holds the whole mark, centered', () {
      const frame = BrandMarkGeometry.frame;
      const body = BrandMarkGeometry.body;
      double waveTop = double.infinity;
      for (var t = 0.0; t <= 1; t += 0.01) {
        final angle =
            BrandMarkGeometry.waveStart + t * BrandMarkGeometry.waveSweep;
        for (final radius in BrandMarkGeometry.waveRadii) {
          final y =
              BrandMarkGeometry.waveCenter.dy +
              math.sin(angle) * radius -
              BrandMarkGeometry.waveWidth / 2;
          waveTop = math.min(waveTop, y);
        }
      }
      expect(waveTop, greaterThan(frame.top), reason: 'waves not clipped');
      expect(body.bottom, lessThan(frame.bottom));
      expect(
        (frame.left - body.left).abs() - (frame.right - body.right).abs(),
        closeTo(0, 0.5),
        reason: 'centered horizontally on the body',
      );
      expect(
        (waveTop - frame.top) - (frame.bottom - body.bottom),
        closeTo(0, 1),
        reason: 'centered vertically on the whole mark',
      );
    });

    test('the device itself stays in the 66-unit safe zone', () {
      const safe = 33.0;
      expect(_farthest(BrandMarkGeometry.bodyRRect, center), lessThan(safe));
      expect(_farthest(BrandMarkGeometry.antennaRRect, center), lessThan(safe));
    });

    test('window and button sit inside the body, apart', () {
      const body = BrandMarkGeometry.body;
      const window = BrandMarkGeometry.window;
      final button = Rect.fromCircle(
        center: BrandMarkGeometry.button,
        radius: BrandMarkGeometry.buttonRadius,
      );
      expect(
        body.contains(window.topLeft) && body.contains(window.bottomRight),
        isTrue,
      );
      expect(
        body.contains(button.topLeft) && body.contains(button.bottomRight),
        isTrue,
      );
      expect(window.overlaps(button), isFalse);
    });

    test('no detail is thinner than 1.5 px on a 48 px launcher icon', () {
      const px = 48 / BrandMarkGeometry.canvas;
      expect(BrandMarkGeometry.waveWidth * px, greaterThanOrEqualTo(1.5));
      expect(BrandMarkGeometry.window.height * px, greaterThanOrEqualTo(1.5));
      expect(BrandMarkGeometry.antenna.width * px, greaterThanOrEqualTo(1.5));
    });

    test('waves leave the antenna tip without touching it', () {
      final tip =
          BrandMarkGeometry.antenna.topCenter +
          const Offset(0, BrandMarkGeometry.antennaRadius);
      expect(tip, BrandMarkGeometry.waveCenter);
      final innerEdge =
          BrandMarkGeometry.waveRadii.first - BrandMarkGeometry.waveWidth / 2;
      expect(innerEdge, greaterThan(BrandMarkGeometry.antennaRadius));
    });
  });

  testWidgets('BrandMark is decorative and sized as asked', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(testApp(const Center(child: BrandMark(size: 40))));
    expect(tester.getSize(find.byType(BrandMark)), const Size.square(40));
    expect(
      find.descendant(
        of: find.byType(BrandMark),
        matching: find.bySemanticsLabel(RegExp('.')),
      ),
      findsNothing,
    );
    handle.dispose();
  });
}
