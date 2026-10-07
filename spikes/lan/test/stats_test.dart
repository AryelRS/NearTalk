// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:lan_spike/stats.dart';

void main() {
  test('nearest-rank percentiles', () {
    final v = [for (var i = 1; i <= 20; i++) i];
    expect(percentile(v, 50), 10);
    expect(percentile(v, 95), 19);
    expect(percentile(v, 100), 20);
    expect(percentile([7], 95), 7);
    expect(percentile([], 50), isNull);
  });

  test('summary counts failures as null samples', () {
    final s = summarize([30, null, 10, 20]);
    expect(s['attempts'], 4);
    expect(s['ok'], 3);
    expect(s['p50'], 20);
    expect(s['max'], 30);
    expect(summarize([null])['p50'], isNull);
  });
}
