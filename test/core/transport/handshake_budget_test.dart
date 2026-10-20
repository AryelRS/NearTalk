// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/core/transport/handshake_budget.dart';

void main() {
  var now = DateTime.utc(2026, 10, 19);
  HandshakeBudget budget() => HandshakeBudget(now: () => now);
  setUp(() => now = DateTime.utc(2026, 10, 19));

  test('an unknown address gets 5 every 10 s', () {
    final b = budget();
    for (var i = 0; i < 5; i++) {
      expect(b.allow('a'), isTrue);
    }
    expect(b.allow('a'), isFalse);
    expect(b.allow('b'), isTrue, reason: 'per address');
    now = now.add(const Duration(seconds: 10));
    expect(b.allow('a'), isTrue, reason: 'the window slides');
  });

  test('unknown addresses share 100 every 10 s; known ones are apart', () {
    final b = budget();
    for (var ip = 0; ip < 20; ip++) {
      for (var i = 0; i < 5; i++) {
        expect(b.allow('u$ip'), isTrue);
      }
    }
    expect(b.allow('u20'), isFalse, reason: 'the total is spent');
    expect(b.allow('contact', knownAddress: true), isTrue);
  });

  test('a known address gets 30 every 10 s', () {
    final b = budget();
    for (var i = 0; i < 30; i++) {
      expect(b.allow('k', knownAddress: true), isTrue);
    }
    expect(b.allow('k', knownAddress: true), isFalse);
  });

  test('a completed handshake makes the address known for 10 min', () {
    final b = budget();
    for (var i = 0; i < 5; i++) {
      b.allow('a');
    }
    expect(b.allow('a'), isFalse);
    b.succeeded('a');
    expect(b.allow('a'), isTrue, reason: 'now in the known budget');
    now = now.add(const Duration(minutes: 10));
    for (var i = 0; i < 5; i++) {
      expect(b.allow('a'), isTrue);
    }
    expect(b.allow('a'), isFalse, reason: 'unknown again');
  });
}
