// SPDX-License-Identifier: GPL-3.0-or-later
// F0.5 spike: host benchmark.
//   TMPDIR=<same filesystem, no spaces> dart run bin/bench.dart

import 'package:crypto_spike/bench.dart';
import 'package:crypto_spike/primitives.dart';

void main() {
  sodiumInit();
  benchmark().forEach((k, v) => print('$k: ${v.toStringAsFixed(4)}'));
}
