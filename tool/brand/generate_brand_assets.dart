// SPDX-License-Identifier: GPL-3.0-or-later
// Regenerates the launcher icon, the splash mark and the master assets from
// BrandMarkGeometry and BrandPalette (design.md §4.9). From the repo root:
//
//   flutter test tool/brand/generate_brand_assets.dart
//
// It runs as a test only because rasterizing the PNGs needs the Flutter
// engine; tool/check.sh never runs it. test/android/launcher_icon_test.dart
// fails if a committed file drifts from what this writes.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/app/theme/brand.dart';
import 'package:neartalk/shared/widgets/brand_mark.dart';

import 'brand_assets.dart';

Future<void> _png(
  String path,
  int size, {
  required Color body,
  required Color signal,
  Rect viewBox = BrandMarkGeometry.frame,
  Color? background,
}) async {
  final recorder = ui.PictureRecorder();
  paintBrandMark(
    Canvas(recorder),
    Size.square(size.toDouble()),
    body: body,
    signal: signal,
    viewBox: viewBox,
    background: background,
  );
  final image = await recorder.endRecording().toImage(size, size);
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  File(path)
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(png!.buffer.asUint8List());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('generate brand assets', () async {
    textAssets.forEach((path, content) {
      File(path)
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(content);
    });

    // Master raster: transparent background, colors for light backgrounds.
    await _png(
      'branding/neartalk_mark_1024.png',
      1024,
      body: BrandPalette.ink,
      signal: BrandPalette.signalOnLight,
    );
    // Opaque full-bleed icons: store listing (512) and iOS / large uses
    // (1024; iOS rejects transparency).
    for (final size in [512, 1024]) {
      await _png(
        'branding/neartalk_icon_$size.png',
        size,
        body: BrandPalette.ice,
        signal: BrandPalette.signal,
        background: BrandPalette.ink,
        viewBox: iconViewBox,
      );
    }
  });
}
