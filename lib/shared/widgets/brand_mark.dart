// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:neartalk/app/theme/tokens.dart';

/// The NearTalk mark: a compact pocket radio sending a signal.
///
/// One geometry feeds the in-app mark, the launcher icon and the master
/// assets (tool/brand/generate_brand_assets.dart, design.md §4.9). Units are
/// those of an Android adaptive icon layer: a 108×108 canvas whose middle
/// 66-unit circle is never masked.
abstract final class BrandMarkGeometry {
  static const double canvas = 108;

  /// The middle circle no launcher mask ever cuts lies inside this square.
  static const Rect safeZone = Rect.fromLTWH(21, 21, 66, 66);

  /// The square that frames the whole mark, waves included, centered on it
  /// (it spans x 38–68, y 20.3–85): the in-app mark and the master assets.
  static const Rect frame = Rect.fromLTWH(17, 16.5, 72, 72);

  static const Rect body = Rect.fromLTWH(38, 43, 30, 42);
  static const double bodyRadius = 9;

  /// A short, thick antenna: modern radios have no whip.
  static const Rect antenna = Rect.fromLTWH(42, 32, 6, 16);
  static const double antennaRadius = 3;

  /// The display, cut out of the body.
  static const Rect window = Rect.fromLTWH(43, 51, 20, 12);
  static const double windowRadius = 4;

  /// The talk button, in the signal color.
  static const Offset button = Offset(53, 74);
  static const double buttonRadius = 6.5;

  /// Two waves leave the antenna tip towards the upper right.
  static const Offset waveCenter = Offset(45, 35);
  static const List<double> waveRadii = [8, 13.5];
  static const double waveStartDegrees = -70;
  static const double waveSweepDegrees = 75;
  static const double waveWidth = 4;

  static RRect get bodyRRect =>
      RRect.fromRectAndRadius(body, const Radius.circular(bodyRadius));
  static RRect get antennaRRect =>
      RRect.fromRectAndRadius(antenna, const Radius.circular(antennaRadius));
  static RRect get windowRRect =>
      RRect.fromRectAndRadius(window, const Radius.circular(windowRadius));

  static double get waveStart => waveStartDegrees * math.pi / 180;
  static double get waveSweep => waveSweepDegrees * math.pi / 180;
}

/// Paints the mark into [viewBox] (in [BrandMarkGeometry] units) scaled to
/// [size]. With [monochrome], the talk button is a hole like the window, so
/// one color still shows every part (Android themed icons).
void paintBrandMark(
  Canvas canvas,
  Size size, {
  required Color body,
  required Color signal,
  Rect viewBox = BrandMarkGeometry.frame,
  Color? background,
  bool monochrome = false,
}) {
  canvas
    ..save()
    ..scale(size.width / viewBox.width, size.height / viewBox.height)
    ..translate(-viewBox.left, -viewBox.top);
  if (background != null) {
    canvas.drawRect(viewBox, Paint()..color = background);
  }

  final fill = Paint()
    ..isAntiAlias = true
    ..color = body;
  final device = Path()
    ..fillType = PathFillType.evenOdd
    ..addRRect(BrandMarkGeometry.bodyRRect)
    ..addRRect(BrandMarkGeometry.windowRRect);
  if (monochrome) {
    device.addOval(
      Rect.fromCircle(
        center: BrandMarkGeometry.button,
        radius: BrandMarkGeometry.buttonRadius,
      ),
    );
  }
  canvas
    ..drawPath(device, fill)
    ..drawRRect(BrandMarkGeometry.antennaRRect, fill);

  final accent = Paint()
    ..isAntiAlias = true
    ..color = monochrome ? body : signal;
  if (!monochrome) {
    canvas.drawCircle(
      BrandMarkGeometry.button,
      BrandMarkGeometry.buttonRadius,
      accent,
    );
  }
  accent
    ..style = PaintingStyle.stroke
    ..strokeWidth = BrandMarkGeometry.waveWidth
    ..strokeCap = StrokeCap.round;
  for (final radius in BrandMarkGeometry.waveRadii) {
    canvas.drawArc(
      Rect.fromCircle(center: BrandMarkGeometry.waveCenter, radius: radius),
      BrandMarkGeometry.waveStart,
      BrandMarkGeometry.waveSweep,
      false,
      accent,
    );
  }
  canvas.restore();
}

/// The mark inside the app, in theme colors: [ColorScheme.onSurface] body and
/// [ColorScheme.primary] signal unless given. Decorative: no semantics.
class BrandMark extends StatelessWidget {
  const BrandMark({
    super.key,
    this.size = IconSizes.xl,
    this.body,
    this.signal,
  });

  final double size;
  final Color? body;
  final Color? signal;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(
          painter: _BrandMarkPainter(
            body: body ?? scheme.onSurface,
            signal: signal ?? scheme.primary,
          ),
        ),
      ),
    );
  }
}

class _BrandMarkPainter extends CustomPainter {
  const _BrandMarkPainter({required this.body, required this.signal});

  final Color body;
  final Color signal;

  @override
  void paint(Canvas canvas, Size size) =>
      paintBrandMark(canvas, size, body: body, signal: signal);

  @override
  bool shouldRepaint(_BrandMarkPainter old) =>
      old.body != body || old.signal != signal;
}
