// SPDX-License-Identifier: GPL-3.0-or-later
// F0.5 spike: runs the official Noise vectors and the crypto benchmark on an
// Android device and prints one `NTCRYPTO {json}` line to logcat.

import 'dart:convert';

import 'package:crypto_spike/bench.dart';
import 'package:crypto_spike/primitives.dart';
import 'package:crypto_spike/vectors.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final status = ValueNotifier('Running…');
  runApp(
    MaterialApp(
      home: Scaffold(
        body: SafeArea(
          child: ValueListenableBuilder(
            valueListenable: status,
            builder: (_, text, _) =>
                Padding(padding: const EdgeInsets.all(16), child: Text(text)),
          ),
        ),
      ),
    ),
  );
  // Let the first frame render before the CPU-heavy work.
  await Future<void>.delayed(const Duration(seconds: 2));

  sodiumInit();
  final fixture =
      jsonDecode(await rootBundle.loadString('assets/noise_vectors.json'))
          as Map;
  final vectors = (fixture['vectors'] as List).cast<Map<String, dynamic>>();
  final failures = [for (final v in vectors) ?checkVector(v)];
  final summary = {
    'spike': 'F0.5',
    'vectors': vectors.length,
    'vector_failures': failures,
    ...benchmark(handshakes: 200, frames: 20000),
  };
  final line = jsonEncode(summary);
  debugPrint('NTCRYPTO $line');
  status.value = const JsonEncoder.withIndent('  ').convert(summary);
}
