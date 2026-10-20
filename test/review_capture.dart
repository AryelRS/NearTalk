// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_app.dart';

const reviewBoundaryKey = ValueKey('review-frame');

Widget reviewApp(Widget child, {bool dark = false}) => RepaintBoundary(
  key: reviewBoundaryKey,
  child: testApp(child, dark: dark),
);

/// Review-only SDK fonts and screenshots; normal tests stay hermetic.
Future<void> loadReviewFonts() async {
  const fontDir = String.fromEnvironment('FLUTTER_FONT_DIR');
  if (!const bool.fromEnvironment('CAPTURE_UI') || fontDir.isEmpty) return;
  for (final (family, file) in [
    ('Roboto', 'roboto-regular.ttf'),
    ('Roboto', 'roboto-medium.ttf'),
    ('Roboto', 'roboto-bold.ttf'),
    ('MaterialIcons', 'materialicons-regular.otf'),
  ]) {
    final loader = FontLoader(family);
    loader.addFont(
      Future.value(
        ByteData.sublistView(await File('$fontDir/$file').readAsBytes()),
      ),
    );
    await loader.load();
  }
}

Future<void> captureReview(WidgetTester tester, String name) async {
  if (!const bool.fromEnvironment('CAPTURE_UI')) return;
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(reviewBoundaryKey),
  );
  await tester.runAsync(() async {
    final image = await boundary.toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    final dir = Directory('build/f21-review');
    await dir.create(recursive: true);
    await File(
      '${dir.path}/$name.png',
    ).writeAsBytes(bytes!.buffer.asUint8List());
  });
}
