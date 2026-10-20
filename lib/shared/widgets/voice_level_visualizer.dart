// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:neartalk/app/theme/tokens.dart';

/// A local, decorative amplitude display. No ticker and no simulated waveform.
class VoiceLevelVisualizer extends StatelessWidget {
  const VoiceLevelVisualizer({
    super.key,
    required this.level,
    this.barCount = 5,
    this.maxHeight = Spacing.xxxl,
    this.mirrored = false,
    this.color,
  }) : assert(barCount > 0),
       assert(maxHeight >= Spacing.xs);

  final double level;
  final int barCount;
  final double maxHeight;
  final bool mirrored;
  final Color? color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      width: barCount * Spacing.sm,
      height: maxHeight,
      child: CustomPaint(
        painter: _BarsPainter(
          level: level.isFinite ? level.clamp(0.0, 1.0) : 0,
          count: barCount,
          mirrored: mirrored,
          color: color ?? Theme.of(context).colorScheme.primary,
        ),
      ),
    ),
  );
}

class _BarsPainter extends CustomPainter {
  const _BarsPainter({
    required this.level,
    required this.count,
    required this.mirrored,
    required this.color,
  });

  final double level;
  final int count;
  final bool mirrored;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeCap = StrokeCap.round
      ..strokeWidth = Spacing.xs;
    for (var i = 0; i < count; i++) {
      final index = mirrored ? count - 1 - i : i;
      final weight = 0.4 + 0.6 * math.sin(math.pi * (index + 1) / (count + 1));
      final height = Spacing.xs + level * weight * (size.height - Spacing.xs);
      final x = (i + 0.5) * size.width / count;
      canvas.drawLine(
        Offset(x, (size.height - height + Spacing.xs) / 2),
        Offset(x, (size.height + height - Spacing.xs) / 2),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) =>
      old.level != level ||
      old.count != count ||
      old.mirrored != mirrored ||
      old.color != color;
}
