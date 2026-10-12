// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_zxing/flutter_zxing.dart';

/// Draws [text] as a QR code (ADR-0011). One of the two files that import
/// `flutter_zxing`. The symbol is encoded once at one pixel per module and
/// painted as vector squares, so it stays sharp at any size without an image.
class QrCodeView extends StatefulWidget {
  const QrCodeView({
    super.key,
    required this.text,
    required this.semanticLabel,
  });

  final String text;
  final String semanticLabel;

  @override
  State<QrCodeView> createState() => _QrCodeViewState();
}

class _QrCodeViewState extends State<QrCodeView> {
  late _Modules _modules = _encode(widget.text);

  @override
  void didUpdateWidget(QrCodeView old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text) _modules = _encode(widget.text);
  }

  static _Modules _encode(String text) {
    final result = zx.encodeBarcode(
      contents: text,
      // A box of 1 px: zxing grows it to one pixel per module, plus a quiet
      // zone of 4 modules.
      params: EncodeParams(width: 1, height: 1, margin: 4),
    );
    final data = result.data;
    if (!result.isValid || data == null) {
      throw StateError('QR encoding failed: ${result.error}');
    }
    return (data: data, width: result.width!, height: result.height!);
  }

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: widget.semanticLabel,
    child: AspectRatio(
      aspectRatio: 1,
      // Always dark on white, whatever the theme: scanners expect it.
      child: ColoredBox(
        color: Colors.white,
        child: CustomPaint(painter: _QrPainter(_modules)),
      ),
    ),
  );
}

typedef _Modules = ({Uint8List data, int width, int height});

class _QrPainter extends CustomPainter {
  _QrPainter(this.modules);

  final _Modules modules;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.shortestSide / modules.width;
    final path = Path();
    for (var y = 0; y < modules.height; y++) {
      for (var x = 0; x < modules.width; x++) {
        if (modules.data[y * modules.width + x] < 128) {
          path.addRect(Rect.fromLTWH(x * cell, y * cell, cell, cell));
        }
      }
    }
    canvas.drawPath(path, Paint()..color = Colors.black);
  }

  @override
  bool shouldRepaint(_QrPainter old) => old.modules != modules;
}
