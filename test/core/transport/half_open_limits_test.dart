// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/core/transport/half_open_limits.dart';

void main() {
  test('two per address; the third from one address is refused', () {
    final evicted = <String>[];
    final limits = HalfOpenLimits<String>(evict: evicted.add);
    expect(limits.admit('a', 'a1'), isTrue);
    expect(limits.admit('a', 'a2'), isTrue);
    expect(limits.admit('a', 'a3'), isFalse);
    expect(limits.admit('b', 'b1'), isTrue);
    expect(evicted, isEmpty);
  });

  test('at the total, the oldest of the address with most is evicted', () {
    final evicted = <String>[];
    final limits = HalfOpenLimits<String>(evict: evicted.add);
    // a, a, b, b, c, c, d, d: all eight slots, two each.
    for (final ip in ['a', 'b', 'c', 'd']) {
      expect(limits.admit(ip, '${ip}1'), isTrue);
    }
    for (final ip in ['a', 'b', 'c', 'd']) {
      expect(limits.admit(ip, '${ip}2'), isTrue);
    }
    expect(limits.openCount, 8);
    // A new address is admitted: the oldest connection of a tied address goes.
    expect(limits.admit('e', 'e1'), isTrue);
    expect(evicted, ['a1']);
    expect(limits.openCount, 8);
  });

  test('a flood from few addresses cannot keep every slot', () {
    final evicted = <String>[];
    final limits = HalfOpenLimits<String>(evict: evicted.add);
    var n = 0;
    // Four addresses with two connections each fill all eight slots.
    for (final ip in ['a', 'b', 'c', 'd']) {
      limits
        ..admit(ip, '$ip${n++}')
        ..admit(ip, '$ip${n++}');
    }
    // A legitimate peer still gets in, by evicting one of the flooders.
    expect(limits.admit('friend', 'friend0'), isTrue);
    expect(evicted, hasLength(1));
  });

  test('release frees the slot', () {
    final limits = HalfOpenLimits<String>(evict: (_) {});
    limits
      ..admit('a', 'a1')
      ..admit('a', 'a2');
    expect(limits.admit('a', 'a3'), isFalse);
    limits.release('a1');
    expect(limits.admit('a', 'a3'), isTrue);
    expect(limits.openCount, 2);
  });
}
