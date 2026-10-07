// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:io';
import 'dart:math';

/// Nearest-rank percentiles, rounded to 0.1.
Map<String, Object?> summarize(List<num> values) {
  if (values.isEmpty) return {'n': 0};
  final s = [...values]..sort();
  num q(double p) => _r(s[min(s.length - 1, (p * s.length).ceil() - 1)]);
  return {
    'n': s.length,
    'min': _r(s.first),
    'p50': q(.50),
    'p95': q(.95),
    'p99': q(.99),
    'max': _r(s.last),
  };
}

num _r(num v) => (v * 10).round() / 10;

/// Process CPU time (user + system) in clock ticks of 10 ms.
int cpuTicks() {
  final stat = File('/proc/self/stat').readAsStringSync();
  final f = stat.substring(stat.lastIndexOf(')') + 2).split(' ');
  return int.parse(f[11]) + int.parse(f[12]); // utime, stime
}

/// Percentage of one core used between two [cpuTicks] readings.
double cpuPercent(int ticks, int wallNs) => _r(ticks * 1e9 / wallNs).toDouble();
