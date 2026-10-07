// SPDX-License-Identifier: GPL-3.0-or-later
// F0.2 spike: summary statistics for benchmark samples.

/// Nearest-rank percentile (p in 0..100) of [values]; null when empty.
num? percentile(List<num> values, double p) {
  if (values.isEmpty) return null;
  final sorted = [...values]..sort();
  final rank = (p / 100 * sorted.length).ceil().clamp(1, sorted.length);
  return sorted[rank - 1];
}

/// Summary of samples where `null` means the attempt failed or timed out.
Map<String, Object?> summarize(List<num?> samples) {
  final ok = samples.whereType<num>().toList();
  return {
    'attempts': samples.length,
    'ok': ok.length,
    'p50': percentile(ok, 50),
    'p95': percentile(ok, 95),
    'max': ok.isEmpty ? null : ok.reduce((a, b) => a > b ? a : b),
  };
}
