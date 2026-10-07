// SPDX-License-Identifier: GPL-3.0-or-later
// F0.4 spike: the sender stays in the foreground with the screen on and asks
// the (sleeping) receiver for a short session every `interval` seconds.
import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:background_spike/native.dart';
import 'package:background_spike/protocol.dart';
import 'package:flutter/services.dart';

class Sender {
  Sender(this._bg, this._emit);

  final MethodChannel _bg;
  final void Function(Map<String, Object?>) _emit;
  final _n = Native.open();
  final _resolved = StreamController<(String, String)>.broadcast();

  /// Forwarded NSD events (`resolved` name and host).
  void onNsd(Map<Object?, Object?> e) {
    if (e['event'] == 'resolved' && e['host'] != null) {
      _resolved.add(('${e['name']}', '${e['host']}'));
    }
  }

  Future<void> run(Config c) async {
    final sock = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    final replies = StreamController<Uint8List>.broadcast();
    sock.listen((_) {
      for (Datagram? d; (d = sock.receive()) != null;) {
        replies.add(d!.data);
      }
    });
    for (var i = 1; i <= c.count; i++) {
      _emit({
        'event': 'sender_session',
        ...await _session(i, c, sock, replies),
      });
      if (i < c.count) {
        await Future<void>.delayed(Duration(seconds: c.interval));
      }
    }
    _emit({'event': 'sender_done'});
  }

  Future<Map<String, Object?>> _session(
    int id,
    Config c,
    RawDatagramSocket sock,
    StreamController<Uint8List> replies,
  ) async {
    final out = <String, Object?>{'session': id};
    var host = c.peer;
    if (c.peer == 'nsd') {
      // Is the sleeping receiver still discoverable?
      final t0 = _n.nowNs();
      await _bg.invokeMethod<void>('nsdDiscover', true);
      try {
        final r = await _resolved.stream
            .firstWhere((r) => r.$1.startsWith('nt-'))
            .timeout(const Duration(seconds: 15));
        host = r.$2;
        out['nsd_ms'] = (_n.nowNs() - t0) / 1e6;
      } on TimeoutException {
        out['nsd_ms'] = null;
        out['result'] = 'not discovered';
        return out;
      } finally {
        await _bg.invokeMethod<void>('nsdDiscover', false);
      }
    }
    // As on a PTT press, capture starts right away, in parallel with the
    // request; frames are dropped until the receiver accepts.
    final fromWorker = ReceivePort();
    final messages = fromWorker.asBroadcastStream();
    await Isolate.spawn(captureWorker, (fromWorker.sendPort, host, c.seconds));
    final toWorker = await messages.first as SendPort;
    final peer = InternetAddress(host);
    final answer = replies.stream
        .where((b) => b.length >= 5 && (b[0] == ack || b[0] == busy))
        .where((b) => ByteData.sublistView(b).getUint32(1) == id)
        .first;
    final tFirst = _n.nowNs();
    var attempts = 0;
    Uint8List? reply;
    unawaited(answer.then((b) => reply = b));
    // Repeat the request every 250 ms for up to 10 s: the first packets may
    // only wake the receiver up.
    while (reply == null && attempts < 40) {
      sock.send(packet(req, id, tFirst), peer, receiverPort);
      attempts++;
      await Future.any([
        answer,
        Future<void>.delayed(const Duration(milliseconds: 250)),
      ]);
    }
    out['request_attempts'] = attempts;
    final r = reply;
    if (r == null) {
      toWorker.send(false);
      fromWorker.close();
      out['result'] = 'no answer';
      return out;
    }
    out['first_request_to_answer_ms'] = (_n.nowNs() - tFirst) / 1e6;
    if (r[0] == busy) {
      toWorker.send(false);
      fromWorker.close();
      out['result'] = 'refused';
      out['reason'] = r.length > 5 ? r[r.length - 1] : null;
      return out;
    }
    out['result'] = 'accepted';
    final rep = replies.stream
        .where((b) => b.isNotEmpty && b[0] == report)
        .first
        .timeout(Duration(seconds: c.seconds + 10));
    toWorker.send(true);
    final (dropped, sent) =
        await messages.firstWhere((m) => m is (int, int)) as (int, int);
    fromWorker.close();
    out['frames_before_answer'] = dropped;
    out['packets_sent'] = sent;
    try {
      out['receiver'] = readReport(await rep);
    } on TimeoutException {
      out['receiver'] = null;
    }
    return out;
  }
}

/// Captures from the moment the session is requested and, once the main
/// isolate says go, streams a quiet test tone (-30 dBFS) for [seconds]. Runs
/// in its own isolate because `nt_tx_pop` blocks (ADR-0008). Replies with
/// `(frames dropped before the answer, packets sent)`.
Future<void> captureWorker((SendPort, String, int) args) async {
  final (reply, host, seconds) = args;
  final commands = ReceivePort();
  bool? go;
  commands.listen((m) => go = m as bool);
  reply.send(commands.sendPort);
  final n = Native.open();
  final sock = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
  final peer = InternetAddress(host);
  var dropped = 0, sent = 0, last = 0;
  if (n.txStart(24000, 1, 10, 3, 1) == 0) {
    while (go == null) {
      if (n.txPop(20) > 0) dropped++;
      await Future<void>.delayed(Duration.zero); // let the go message in
    }
    if (go == true) {
      final pkt = Uint8List(13 + maxPacket);
      final hdr = ByteData.sublistView(pkt)..setUint8(0, audio);
      final t0 = n.nowNs();
      while (n.nowNs() - t0 < seconds * 1000000000) {
        final len = n.txPop(100);
        if (len == 0) continue;
        final meta = n.txMeta();
        hdr
          ..setUint32(1, meta[0])
          ..setInt64(5, meta[1]);
        pkt.setRange(13, 13 + len, n.txData);
        sock.send(Uint8List.sublistView(pkt, 0, 13 + len), peer, receiverPort);
        sent++;
        last = meta[0];
      }
    }
  }
  n.txStop();
  if (go == true) {
    for (var i = 0; i < 5; i++) {
      sock.send(packet(end, last), peer, receiverPort);
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }
  sock.close();
  commands.close();
  reply.send((dropped, sent));
}
