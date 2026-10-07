// SPDX-License-Identifier: GPL-3.0-or-later
// F0.5 spike: sliding anti-replay window for explicit-nonce UDP packets
// (RFC 6479 style). Mark a nonce only after the packet authenticated, so
// forged packets cannot move the window.

class ReplayWindow {
  ReplayWindow([this.size = 1024]) : _seen = List.filled(size, false);

  /// Senders start a new session long before this (security review M-04:
  /// without a cap, nonce - highest overflows and mark() loops ~2^63 times).
  static const maxNonce = 1 << 48;

  final int size;
  final List<bool> _seen;
  int _highest = -1;

  /// Whether [nonce] may be accepted: newer than everything seen, or inside
  /// the window and not seen yet.
  bool accepts(int nonce) {
    if (nonce < 0 || nonce >= maxNonce) return false;
    if (nonce > _highest) return true;
    if (_highest - nonce >= size) return false;
    return !_seen[nonce % size];
  }

  void mark(int nonce) {
    if (!accepts(nonce)) throw StateError('nonce $nonce not acceptable');
    if (nonce > _highest) {
      final gap = nonce - _highest;
      if (gap >= size) {
        _seen.fillRange(0, size, false);
      } else {
        for (var n = _highest + 1; n < nonce; n++) {
          _seen[n % size] = false;
        }
      }
      _highest = nonce;
    }
    _seen[nonce % size] = true;
  }
}
