// SPDX-License-Identifier: GPL-3.0-or-later

/// Session message-1 budgets checked before any DH (protocol v1 §11,
/// ADR-0006 C2, T-19, T-23): a known address gets [knownPerIp] per window;
/// unknown ones [unknownPerIp] each and [unknownTotal] together. Separate
/// budgets, so a flood of strangers never silences a known contact. An
/// address is known if the caller says so (a contact's last address) or it
/// confirmed a session channel within [knownFor].
final class HandshakeBudget {
  HandshakeBudget({
    DateTime Function()? now,
    this.window = const Duration(seconds: 10),
    this.knownFor = const Duration(minutes: 10),
    this.knownPerIp = 30,
    this.unknownPerIp = 5,
    this.unknownTotal = 100,
  }) : _now = now ?? DateTime.now;

  final DateTime Function() _now;
  final Duration window;
  final Duration knownFor;
  final int knownPerIp;
  final int unknownPerIp;
  final int unknownTotal;

  final _known = <Object, List<DateTime>>{};
  final _unknown = <Object, List<DateTime>>{};
  final _succeeded = <Object, DateTime>{};

  /// Whether a message 1 from [ip] may be processed; counts it if so.
  bool allow(Object ip, {bool knownAddress = false}) {
    final now = _now();
    _prune(now);
    final known = knownAddress || _succeeded.containsKey(ip);
    final bucket = known ? _known : _unknown;
    final times = bucket[ip] ?? <DateTime>[];
    if (times.length >= (known ? knownPerIp : unknownPerIp)) return false;
    if (!known &&
        _unknown.values.fold(0, (sum, t) => sum + t.length) >= unknownTotal) {
      return false;
    }
    bucket[ip] = times..add(now);
    return true;
  }

  /// [ip] confirmed a session channel: it counts as known for [knownFor].
  void succeeded(Object ip) => _succeeded[ip] = _now();

  void _prune(DateTime now) {
    for (final bucket in [_known, _unknown]) {
      bucket.removeWhere((_, times) {
        times.removeWhere((t) => now.difference(t) >= window);
        return times.isEmpty;
      });
    }
    _succeeded.removeWhere((_, t) => now.difference(t) >= knownFor);
  }
}
