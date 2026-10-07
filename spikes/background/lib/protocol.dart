// SPDX-License-Identifier: GPL-3.0-or-later
// F0.4 spike: tiny plaintext session protocol over UDP (the spike measures
// background behaviour, not security; product traffic uses ADR-0006).
//   R session t_send     request a session (sender -> receiver, repeated)
//   K session            accepted, playback is running
//   B session reason     refused (busy, audio focus or call)
//   A seq cap data       Opus packet (as in the F0.3 spike)
//   E last_seq           end of stream
//   S json               receiver's report for the session
import 'dart:convert';
import 'dart:typed_data';

const receiverPort = 47100;

const req = 0x52, ack = 0x4B, busy = 0x42, audio = 0x41, end = 0x45;
const report = 0x53;

Uint8List packet(int type, [int? a, int? b]) {
  final d = ByteData(13)..setUint8(0, type);
  if (a != null) d.setUint32(1, a);
  if (b != null) d.setInt64(5, b);
  return d.buffer.asUint8List(0, a == null ? 1 : (b == null ? 5 : 13));
}

Uint8List reportPacket(Map<String, Object?> json) =>
    Uint8List.fromList([report, ...utf8.encode(jsonEncode(json))]);

Map<String, Object?> readReport(Uint8List b) =>
    (jsonDecode(utf8.decode(b.sublist(1))) as Map).cast<String, Object?>();

/// Launch arguments (`am start --es key value`), see run.sh.
class Config {
  Config.fromArgs(Map<String, Object?> a)
    : role = '${a['role'] ?? ''}',
      peer = '${a['peer'] ?? 'nsd'}',
      interval = _int(a, 'interval', 300),
      count = _int(a, 'count', 6),
      seconds = _int(a, 'seconds', 3),
      listen = _int(a, 'listen', 0) == 1,
      multicastLock = _int(a, 'multicast', 0) == 1;

  final String role, peer;
  final int interval, count, seconds;
  final bool listen, multicastLock;

  static int _int(Map<String, Object?> a, String k, int d) =>
      int.tryParse('${a[k] ?? ''}') ?? d;
}
