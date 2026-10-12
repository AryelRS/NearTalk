// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_zxing/flutter_zxing.dart';
import 'package:neartalk/app/theme/tokens.dart';

/// Live QR scanner (ADR-0011). One of the two files that import
/// `flutter_zxing`: it hands out the decoded text and never package types.
class QrScannerView extends StatelessWidget {
  const QrScannerView({
    super.key,
    required this.onScan,
    required this.onCameraError,
  });

  /// The QR's text; the caller validates it (`parseInvite`).
  final ValueChanged<String> onScan;

  /// The camera did not start, usually because its permission was denied.
  final VoidCallback onCameraError;

  @override
  Widget build(BuildContext context) {
    final frame = Theme.of(context).colorScheme.primary;
    return Stack(
      fit: StackFit.expand,
      children: [
        ReaderWidget(
          codeFormat: Format.qrCode,
          onScan: (code) {
            final text = code.text;
            if (code.isValid && text != null) onScan(text);
          },
          onControllerCreated: (_, error) {
            if (error != null) onCameraError();
          },
          showGallery: false, // live scan only (ADR-0011)
          showToggleCamera: false,
          // Its button has no label for TalkBack and no string in the ARB.
          showFlashlight: false,
          // Its overlay paints with saveLayer, banned by design.md §8.
          showScannerOverlay: false,
          tryHarder: true,
          scanDelay: const Duration(milliseconds: 300),
        ),
        Center(
          child: FractionallySizedBox(
            widthFactor: 0.6,
            child: AspectRatio(
              aspectRatio: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(color: frame, width: 3),
                  borderRadius: BorderRadius.circular(Radii.md),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
