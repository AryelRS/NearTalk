// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:typed_data';

import 'package:background_spike/protocol.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('packets carry type, session and time in big endian', () {
    final p = packet(req, 7, 1234567890123);
    expect(p.length, 13);
    final v = ByteData.sublistView(p);
    expect(
      [v.getUint8(0), v.getUint32(1), v.getInt64(5)],
      [req, 7, 1234567890123],
    );
    expect(packet(ack, 7).length, 5);
    expect(packet(busy, 7, 2).last, 2); // reason in the last byte
  });

  test('reports round-trip', () {
    expect(readReport(reportPacket({'session': 3, 'ok': true})), {
      'session': 3,
      'ok': true,
    });
  });

  test('config defaults: nsd peer, 5 min interval, muted', () {
    final c = Config.fromArgs({'role': 'rx', 'interval': 'x'});
    expect([c.peer, c.interval, c.listen], ['nsd', 300, false]);
  });
}
