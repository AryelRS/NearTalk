// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:typed_data';

import 'package:audio_spike/session.dart';
import 'package:audio_spike/stats.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('nearest-rank percentiles', () {
    final s = summarize([for (var i = 1; i <= 100; i++) i]);
    expect(s, {
      'n': 100,
      'min': 1,
      'p50': 50,
      'p95': 95,
      'p99': 99,
      'max': 100,
    });
    expect(summarize([]), {'n': 0});
  });

  test('config falls back to defaults on missing or bad values', () {
    final c = Config.fromArgs({
      'role': 'rx',
      'peer': '10.0.0.2',
      'jb': 'x',
      'loss': '10',
    });
    expect(c.jb, 3);
    expect(c.loss, 10);
    expect(c.fec, isTrue);
    expect(c.toJson()['jitter_buffer_ms'], 60);
  });

  test('latency breakdown applies the clock offset to the capture time', () {
    // Sender clock 1000 ms behind: capture 0 -> 1000, arrival 1030, play 1100.
    final ms = 1000000;
    final t = Int64List.fromList([0, 1030 * ms, 1100 * ms]);
    final b = latencyBreakdown(t, 1000 * ms);
    expect((b['mouth_to_ear_ms']! as Map)['p50'], 100);
    expect((b['capture_to_arrival_ms']! as Map)['p50'], 30);
    expect((b['arrival_to_play_ms']! as Map)['p50'], 70);
  });
}
