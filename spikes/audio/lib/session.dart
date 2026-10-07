// SPDX-License-Identifier: GPL-3.0-or-later
// F0.3 spike: one-way live voice between two devices, run in a worker isolate.
//
// UDP datagrams (port 47000), all plaintext: the spike measures audio, not
// security (product traffic always goes through ADR-0006's secure channel).
//   P t1           ping (receiver -> sender) to align the two clocks
//   Q t1 t2        pong
//   G              go: the receiver is ready, start capturing
//   A seq cap data Opus packet; cap = capture time on the sender's clock
//   E last_seq     end of stream
import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:audio_spike/native.dart';
import 'package:audio_spike/stats.dart';

const udpPort = 47000;
const _header = 13; // A + seq (4) + capture_ns (8)

/// Launch arguments (`am start --es key value`), see run.sh.
class Config {
  Config.fromArgs(Map<String, Object?> a)
    : role = '${a['role'] ?? ''}',
      peer = '${a['peer'] ?? ''}',
      seconds = _int(a, 'seconds', 20),
      bitrate = _int(a, 'bitrate', 24000),
      fec = _int(a, 'fec', 1) == 1,
      loss = _int(a, 'loss', 0),
      jb = _int(a, 'jb', 3),
      complexity = _int(a, 'complexity', 5),
      sessions = _int(a, 'sessions', 1),
      media = _int(a, 'media', 0) == 1,
      tone = _int(a, 'tone', 0) == 1,
      mute = _int(a, 'mute', 1) == 1,
      adaptive = _int(a, 'adaptive', 1) == 1;

  final String role, peer;
  final int seconds, bitrate, loss, jb, complexity, sessions;
  final bool fec, media, tone, mute, adaptive;

  Map<String, Object?> toJson() => {
    'role': role,
    'seconds': seconds,
    'bitrate': bitrate,
    'fec': fec,
    'loss_pct': loss,
    'jitter_buffer_ms': jb * 20,
    'jitter_buffer': adaptive ? 'adaptive' : 'fixed',
    'complexity': complexity,
    'sessions': sessions,
    'playback_usage': media ? 'media' : 'voice_communication',
    'source': tone ? 'tone_440hz' : 'microphone',
    'muted': mute,
  };

  static int _int(Map<String, Object?> a, String k, int d) =>
      int.tryParse('${a[k] ?? ''}') ?? d;
}

/// Captures, encodes and sends for [Config.seconds] once the receiver says go.
Future<Map<String, Object?>> runSender(Config c) async {
  final n = Native.open();
  final sock = await RawDatagramSocket.bind(InternetAddress.anyIPv4, udpPort);
  final peer = InternetAddress(c.peer);
  final go = Completer<void>();
  final sub = sock.listen((event) {
    for (Datagram? d; (d = sock.receive()) != null;) {
      final b = d!.data;
      if (b.length >= 9 && b[0] == 0x50) {
        final pong = ByteData(17)
          ..setUint8(0, 0x51)
          ..setInt64(1, ByteData.sublistView(b).getInt64(1))
          ..setInt64(9, n.nowNs());
        sock.send(pong.buffer.asUint8List(), d.address, d.port);
      } else if (b.isNotEmpty && b[0] == 0x47 && !go.isCompleted) {
        go.complete();
      }
    }
  });
  try {
    await go.future.timeout(const Duration(seconds: 90));
  } on TimeoutException {
    await sub.cancel();
    sock.close();
    return {'error': 'no go from ${c.peer}'};
  }

  final err = n.txStart(
    c.bitrate,
    c.fec ? 1 : 0,
    c.loss,
    c.complexity,
    c.tone ? 1 : 0,
  );
  if (err != 0) {
    n.txStop();
    await sub.cancel();
    sock.close();
    return {'error': 'nt_tx_start $err'};
  }
  final cpu0 = cpuTicks();
  final t0 = n.nowNs();
  final handoff = <double>[];
  final pkt = Uint8List(_header + maxPacket);
  final hdr = ByteData.sublistView(pkt)..setUint8(0, 0x41);
  var sent = 0, sendFailures = 0, bytes = 0, lastSeq = -1;
  // Blocking loop: this isolate does nothing else while streaming.
  while (n.nowNs() - t0 < c.seconds * 1000000000) {
    final len = n.txPop(100);
    if (len == 0) continue;
    final meta = n.txMeta();
    handoff.add((n.nowNs() - meta[2]) / 1e6);
    hdr
      ..setUint32(1, meta[0])
      ..setInt64(5, meta[1]);
    pkt.setRange(_header, _header + len, n.txData);
    if (sock.send(
          Uint8List.sublistView(pkt, 0, _header + len),
          peer,
          udpPort,
        ) ==
        0) {
      sendFailures++;
    }
    sent++;
    bytes += len;
    lastSeq = meta[0];
  }
  final wall = n.nowNs() - t0;
  final cpu = cpuTicks() - cpu0;
  final st = n.txStop();
  pkt.fillRange(0, pkt.length, 0);

  final endMsg =
      (ByteData(5)
            ..setUint8(0, 0x45)
            ..setUint32(1, lastSeq < 0 ? 0 : lastSeq))
          .buffer
          .asUint8List();
  for (var i = 0; i < 5; i++) {
    sock.send(endMsg, peer, udpPort);
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
  // Keep answering pings for the receiver's closing clock sync.
  await Future<void>.delayed(const Duration(seconds: 4));
  await sub.cancel();
  sock.close();
  return {
    'packets_sent': sent,
    'send_failures': sendFailures,
    'kbps': sent == 0 ? 0 : (bytes * 8 / (sent * 0.02) / 1000).round(),
    'encoded': st[0],
    'capture_queue_drops': st[1],
    'no_timestamp': st[2],
    'encode_ms_avg': st[0] == 0 ? 0 : st[3] / st[0] / 1e6,
    'capture_xruns': st[4],
    'mic_level': level(st[11], st[12]),
    'capture_stream': {
      'rate': st[5],
      'burst': st[6],
      'buffer': st[7],
      'preset': st[8],
      'sharing': st[9],
      'performance': st[10],
    },
    'handoff_ms': summarize(handoff),
    'cpu_pct_one_core': cpuPercent(cpu, wall),
  };
}

/// Aligns clocks with the sender, plays its stream and measures latency.
Future<Map<String, Object?>> runReceiver(Config c) async {
  final n = Native.open();
  final sock = await RawDatagramSocket.bind(InternetAddress.anyIPv4, udpPort);
  final peer = InternetAddress(c.peer);
  final rng = Random(42); // same loss pattern in every run
  final syncStart = <(int, int)>[], syncEnd = <(int, int)>[];
  var syncTarget = syncStart;
  final firstAudio = Completer<void>(), ended = Completer<void>();
  var dropped = 0;
  final sub = sock.listen((event) {
    for (Datagram? d; (d = sock.receive()) != null;) {
      final b = d!.data;
      if (b.isEmpty) continue;
      final v = ByteData.sublistView(b);
      switch (b[0]) {
        case 0x51 when b.length >= 17:
          final t3 = n.nowNs(), t1 = v.getInt64(1), t2 = v.getInt64(9);
          // (round trip, receiver clock - sender clock)
          syncTarget.add((t3 - t1, (t1 + t3) ~/ 2 - t2));
        case 0x41 when b.length > _header:
          if (!firstAudio.isCompleted) firstAudio.complete();
          if (c.loss > 0 && rng.nextInt(100) < c.loss) {
            dropped++;
            break;
          }
          final len = b.length - _header;
          n.rxBuffer.setRange(0, len, b, _header);
          n.rxPush(v.getUint32(1), v.getInt64(5), len);
        case 0x45 when b.length >= 5:
          n.rxEnd(v.getUint32(1));
          if (!ended.isCompleted) ended.complete();
      }
    }
  });

  Future<void> sync(List<(int, int)> into, int count) async {
    syncTarget = into;
    for (var i = 0; i < 600 && into.length < count; i++) {
      final ping = ByteData(9)
        ..setUint8(0, 0x50)
        ..setInt64(1, n.nowNs());
      sock.send(ping.buffer.asUint8List(), peer, udpPort);
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  }

  Future<Map<String, Object?>> fail(String error) async {
    await sub.cancel();
    sock.close();
    return {'error': error};
  }

  await sync(syncStart, 50);
  if (syncStart.length < 50) return fail('no pongs from ${c.peer}');
  final err = n.rxStart(
    c.jb,
    c.fec ? 1 : 0,
    c.mute ? 1 : 0,
    c.media ? 1 : 0,
    c.adaptive ? 1 : 0,
  );
  if (err != 0) {
    n.rxStop();
    return fail('nt_rx_start $err');
  }
  final cpu0 = cpuTicks();
  final t0 = n.nowNs();
  final go = Uint8List.fromList([0x47]);
  for (var i = 0; i < 150 && !firstAudio.isCompleted; i++) {
    sock.send(go, peer, udpPort);
    await Future.any([
      firstAudio.future,
      Future<void>.delayed(const Duration(milliseconds: 200)),
    ]);
  }
  if (!firstAudio.isCompleted) {
    n.rxStop();
    return fail('no audio from ${c.peer}');
  }
  await ended.future.timeout(
    Duration(seconds: c.seconds + 15),
    onTimeout: () {},
  );
  // Let the jitter buffer drain.
  await Future<void>.delayed(Duration(milliseconds: c.jb * 20 + 300));
  final wall = n.nowNs() - t0;
  final cpu = cpuTicks() - cpu0;
  final st = n.rxStop();
  await sync(syncEnd, 30);
  await sub.cancel();
  sock.close();

  (int, int) best(List<(int, int)> s) =>
      s.reduce((a, b) => a.$1 <= b.$1 ? a : b);
  final start = best(syncStart);
  final end = syncEnd.isEmpty ? start : best(syncEnd);
  final offset = (start.$2 + end.$2) ~/ 2;
  return {
    'clock': {
      'rtt_ms': start.$1 / 1e6,
      'offset_change_ms': (end.$2 - start.$2) / 1e6,
    },
    ...latencyBreakdown(n.rxLatency(st[13]), offset),
    'received': st[0],
    'dropped_by_loss_sim': dropped,
    'played': st[1],
    'fec_frames': st[2],
    'plc_frames': st[3],
    'plc_underruns': st[15],
    'late': st[4],
    'duplicates': st[5],
    'too_far_ahead': st[6],
    'decode_ms_avg': st[8] == 0 ? 0 : st[7] / st[8] / 1e6,
    'playback_xruns': st[9],
    'jb_trimmed': st[19],
    'jb_inserted': st[20],
    'jb_target_max_ms': st[21] * 20,
    'jb_target_end_ms': st[22] * 20,
    'decoded_level': level(st[17], st[18]),
    'playback_stream': {
      'rate': st[10],
      'burst': st[11],
      'buffer': st[12],
      'sharing': st[14],
      'performance': st[16],
    },
    'cpu_pct_one_core': cpuPercent(cpu, wall),
  };
}

/// Capture -> encode -> decode -> (muted) playback on one device, [sessions]
/// times: local latency without the network, and many start/stop cycles for
/// the zero-persistence check.
Future<Map<String, Object?>> runLoopback(Config c) async {
  final n = Native.open();
  final rng = Random(42);
  final latency = <int>[], handoff = <double>[];
  var txStream = <int>[], rxStream = <int>[];
  var played = 0, fec = 0, plc = 0, xruns = 0, errors = 0;
  final cpu0 = cpuTicks();
  final t0 = n.nowNs();
  for (var s = 0; s < c.sessions; s++) {
    if (n.rxStart(
              c.jb,
              c.fec ? 1 : 0,
              1,
              c.media ? 1 : 0,
              c.adaptive ? 1 : 0,
            ) !=
            0 ||
        n.txStart(
              c.bitrate,
              c.fec ? 1 : 0,
              c.loss,
              c.complexity,
              c.tone ? 1 : 0,
            ) !=
            0) {
      errors++;
      n.txStop();
      n.rxStop();
      continue;
    }
    final start = n.nowNs();
    var lastSeq = 0;
    while (n.nowNs() - start < c.seconds * 1000000000) {
      final len = n.txPop(100);
      if (len == 0) continue;
      final meta = n.txMeta();
      handoff.add((n.nowNs() - meta[2]) / 1e6);
      lastSeq = meta[0];
      if (c.loss > 0 && rng.nextInt(100) < c.loss) continue;
      n.rxBuffer.setRange(0, len, n.txData);
      n.rxPush(meta[0], meta[1], len);
    }
    txStream = n.txStop();
    xruns += txStream[4];
    n.rxEnd(lastSeq);
    await Future<void>.delayed(Duration(milliseconds: c.jb * 20 + 200));
    final st = rxStream = n.rxStop();
    played += st[1];
    fec += st[2];
    plc += st[3];
    xruns += st[9];
    latency.addAll(n.rxLatency(st[13]));
  }
  return {
    'sessions_ok': c.sessions - errors,
    ...latencyBreakdown(Int64List.fromList(latency), 0),
    'handoff_ms': summarize(handoff),
    'played': played,
    'fec_frames': fec,
    'plc_frames': plc,
    'xruns': xruns,
    if (txStream.isNotEmpty)
      'capture_stream': {
        'rate': txStream[5],
        'burst': txStream[6],
        'buffer': txStream[7],
        'preset': txStream[8],
        'sharing': txStream[9],
        'performance': txStream[10],
      },
    if (rxStream.isNotEmpty)
      'playback_stream': {
        'rate': rxStream[10],
        'burst': rxStream[11],
        'buffer': rxStream[12],
        'sharing': rxStream[14],
        'performance': rxStream[16],
      },
    'cpu_pct_one_core': cpuPercent(cpuTicks() - cpu0, n.nowNs() - t0),
  };
}

/// Splits `[capture, arrival, play]` triples (capture on the sender's clock,
/// [offset] = receiver clock - sender clock) into the end-to-end latency and
/// its two halves: up to the packet's arrival (microphone, 20 ms frame,
/// encoding, network) and from arrival to the speaker (jitter buffer, output).
Map<String, Object?> latencyBreakdown(Int64List t, int offset) {
  final total = <double>[], toArrival = <double>[], toPlay = <double>[];
  for (var i = 0; i + 2 < t.length; i += 3) {
    final capture = t[i] + offset;
    total.add((t[i + 2] - capture) / 1e6);
    toArrival.add((t[i + 1] - capture) / 1e6);
    toPlay.add((t[i + 2] - t[i + 1]) / 1e6);
  }
  return {
    'mouth_to_ear_ms': summarize(total),
    // Once the adaptive buffer has trimmed any start-up backlog.
    'mouth_to_ear_after_2s_ms': summarize(total.skip(100).toList()),
    'capture_to_arrival_ms': summarize(toArrival),
    'arrival_to_play_ms': summarize(toPlay),
  };
}

/// Peak and RMS in dBFS from a peak sample and a mean square.
Map<String, Object?> level(int peak, int meanSquare) {
  double db(double v) =>
      v <= 0 ? -120 : (200 * log(v / 32768) / ln10).round() / 10;
  return {'peak_dbfs': db(peak.toDouble()), 'rms_dbfs': db(sqrt(meanSquare))};
}
