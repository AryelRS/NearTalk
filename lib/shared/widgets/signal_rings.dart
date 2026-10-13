// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:neartalk/app/theme/tokens.dart';

/// Concentric rings around a round [child]: NearTalk's "signal" motif
/// (design.md §4.9). Plain strokes: no layers, no blur, no animation.
///
/// With [progress], the outer ring becomes a track with an arc of that
/// fraction, clockwise from the top (the PTT's time left).
class SignalRings extends StatelessWidget {
  const SignalRings({
    super.key,
    required this.diameter,
    required this.color,
    required this.child,
    this.rings = 2,
    this.gap = Spacing.sm,
    this.strokeWidth = 2,
    this.progress,
  });

  /// Diameter of [child]; the rings add [rings] × [gap] around it.
  final double diameter;
  final Color color;
  final Widget child;
  final int rings;
  final double gap;
  final double strokeWidth;
  final double? progress;

  /// The full size, rings included.
  static double outerDiameter(
    double diameter, {
    int rings = 2,
    double gap = Spacing.sm,
  }) => diameter + 2 * rings * gap;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: outerDiameter(diameter, rings: rings, gap: gap),
      child: CustomPaint(
        painter: _RingsPainter(
          inner: diameter / 2,
          color: color,
          rings: rings,
          gap: gap,
          strokeWidth: strokeWidth,
          progress: progress,
        ),
        child: Center(
          child: SizedBox.square(dimension: diameter, child: child),
        ),
      ),
    );
  }
}

class _RingsPainter extends CustomPainter {
  const _RingsPainter({
    required this.inner,
    required this.color,
    required this.rings,
    required this.gap,
    required this.strokeWidth,
    required this.progress,
  });

  final double inner;
  final Color color;
  final int rings;
  final double gap;
  final double strokeWidth;
  final double? progress;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final paint = Paint()
      ..isAntiAlias = true
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    final progress = this.progress;
    for (var i = 1; i <= rings; i++) {
      final radius = inner + i * gap - strokeWidth / 2;
      final outer = i == rings;
      // Fading outwards, like a signal losing strength.
      paint.color = color.withValues(
        alpha: outer && progress != null ? 0.2 : 0.5 / i,
      );
      canvas.drawCircle(center, radius, paint);
      if (outer && progress != null) {
        canvas.drawArc(
          Rect.fromCircle(center: center, radius: radius),
          -math.pi / 2,
          2 * math.pi * progress.clamp(0, 1),
          false,
          paint
            ..color = color
            ..strokeCap = StrokeCap.round,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_RingsPainter old) =>
      old.color != color ||
      old.progress != progress ||
      old.inner != inner ||
      old.rings != rings ||
      old.gap != gap ||
      old.strokeWidth != strokeWidth;
}
