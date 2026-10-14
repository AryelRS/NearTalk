// SPDX-License-Identifier: GPL-3.0-or-later
// The launcher icon, the splash and the master assets are NearTalk's own and
// match BrandMarkGeometry (TD-005, design.md §4.9).

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/app/theme/brand.dart';
import 'package:neartalk/shared/widgets/brand_mark.dart';

import '../../tool/brand/brand_assets.dart';

const _res = 'android/app/src/main/res';

String _read(String path) =>
    File(path).readAsStringSync().replaceAll('\r\n', '\n');

Future<ui.Image> _decode(String path) async {
  final codec = await ui.instantiateImageCodec(File(path).readAsBytesSync());
  return (await codec.getNextFrame()).image;
}

Future<int> _alphaAt(ui.Image image, int x, int y) async {
  final rgba = await image.toByteData();
  return rgba!.getUint8((y * image.width + x) * 4 + 3);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('generated files match the geometry (regenerate if this fails)', () {
    textAssets.forEach((path, expected) {
      expect(
        File(path).existsSync(),
        isTrue,
        reason:
            '$path missing: flutter test tool/brand/generate_brand_assets.dart',
      );
      expect(
        _read(path),
        expected,
        reason:
            '$path drifted from BrandMarkGeometry: '
            'flutter test tool/brand/generate_brand_assets.dart',
      );
    });
  });

  test('the Flutter default icon is gone; the adaptive icon is used', () {
    final manifest = _read('android/app/src/main/AndroidManifest.xml');
    expect(manifest, contains('android:icon="@mipmap/ic_launcher"'));

    final rasters = Directory(_res)
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.contains('mipmap-'))
        .where((f) => RegExp(r'\.(png|webp)$').hasMatch(f.path));
    expect(rasters, isEmpty, reason: 'minSdk 29: the vector icon covers all');

    final adaptive = _read('$_res/mipmap-anydpi-v26/ic_launcher.xml');
    for (final layer in ['background', 'foreground', 'monochrome']) {
      expect(adaptive, contains('<$layer '), reason: layer);
    }
  });

  test('the splash shows the brand on every supported Android', () {
    final legacy = _read('$_res/drawable/launch_background.xml');
    expect(legacy, contains('@color/splash_background'));
    expect(legacy, contains('@drawable/splash_mark'));
    expect(File('$_res/drawable-night/splash_mark.xml').existsSync(), isTrue);

    for (final folder in ['values-v31', 'values-night-v31']) {
      expect(
        _read('$_res/$folder/styles.xml'),
        contains(
          '<item name="android:windowSplashScreenBackground">'
          '@color/splash_background</item>',
        ),
        reason: folder,
      );
    }
  });

  test('the PNGs follow the geometry, not just their size', () async {
    // Points of the mark, sampled in each raster: a PNG drawn from older
    // geometry puts the wrong color under at least one of them.
    Future<ui.Color> at(ui.Image image, Rect viewBox, Offset point) async {
      final x = ((point.dx - viewBox.left) / viewBox.width * image.width)
          .floor();
      final y = ((point.dy - viewBox.top) / viewBox.height * image.height)
          .floor();
      final rgba = await image.toByteData();
      final i = (y * image.width + x) * 4;
      return ui.Color.fromARGB(
        rgba!.getUint8(i + 3),
        rgba.getUint8(i),
        rgba.getUint8(i + 1),
        rgba.getUint8(i + 2),
      );
    }

    const button = BrandMarkGeometry.button;
    final window = BrandMarkGeometry.window.center;
    final body = Offset(
      // Left strip of the body, clear of the button and the window.
      BrandMarkGeometry.body.left + 3,
      BrandMarkGeometry.button.dy,
    );

    final icon = await _decode('branding/neartalk_icon_512.png');
    expect(await at(icon, iconViewBox, button), BrandPalette.signal);
    expect(await at(icon, iconViewBox, window), BrandPalette.ink);
    expect(await at(icon, iconViewBox, body), BrandPalette.ice);

    final mark = await _decode('branding/neartalk_mark_1024.png');
    const frame = BrandMarkGeometry.frame;
    expect(await at(mark, frame, button), BrandPalette.signalOnLight);
    expect((await at(mark, frame, window)).a, 0, reason: 'window is a hole');
    expect(await at(mark, frame, body), BrandPalette.ink);
  });

  test('master assets: transparent mark, opaque icons', () async {
    final mark = await _decode('branding/neartalk_mark_1024.png');
    expect((mark.width, mark.height), (1024, 1024));
    expect(await _alphaAt(mark, 0, 0), 0, reason: 'transparent master');
    expect(await _alphaAt(mark, 512, 800), 255, reason: 'the body is solid');

    for (final size in [512, 1024]) {
      final icon = await _decode('branding/neartalk_icon_$size.png');
      expect((icon.width, icon.height), (size, size));
      // iOS and the stores reject transparency in app icons.
      for (final (x, y) in [(0, 0), (size - 1, size - 1), (size ~/ 2, 1)]) {
        expect(await _alphaAt(icon, x, y), 255, reason: '$size at $x,$y');
      }
    }
  });
}
