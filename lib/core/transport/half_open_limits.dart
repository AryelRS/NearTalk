// SPDX-License-Identifier: GPL-3.0-or-later

/// Limits for connections that have not completed their handshake (protocol
/// v1 §11, T-23, T-37): at most [perIp] per address and [total] overall. At
/// the total, the oldest connection of the address with the most is evicted,
/// so a few addresses cannot keep every slot while a new peer is refused.
final class HalfOpenLimits<T> {
  HalfOpenLimits({required this.evict, this.perIp = 2, this.total = 8});

  /// Closes an evicted connection.
  final void Function(T connection) evict;
  final int perIp;
  final int total;

  /// Oldest first.
  final _open = <({Object ip, T connection})>[];

  int get openCount => _open.length;

  /// Whether [connection] from [ip] may proceed; false means refuse it.
  bool admit(Object ip, T connection) {
    if (_open.where((e) => e.ip == ip).length >= perIp) return false;
    if (_open.length >= total) {
      final counts = <Object, int>{};
      for (final e in _open) {
        counts[e.ip] = (counts[e.ip] ?? 0) + 1;
      }
      final most = counts.values.reduce((a, b) => a > b ? a : b);
      // The first entry of an address holding the most is the oldest such.
      final victim = _open.firstWhere((e) => counts[e.ip] == most);
      _open.remove(victim);
      evict(victim.connection);
    }
    _open.add((ip: ip, connection: connection));
    return true;
  }

  /// The handshake ended, one way or the other.
  void release(T connection) =>
      _open.removeWhere((e) => identical(e.connection, connection));
}
