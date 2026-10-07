// SPDX-License-Identifier: GPL-3.0-or-later
// F0.4 spike: the receiver lives in the app-scoped engine's main isolate, with
// or without an Activity. It wakes on a session request, plays the stream
// (muted unless listen=1, docs/testing.md §7.3) and reports how long the
// request took to become audio.
import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:background_spike/native.dart';
import 'package:background_spike/protocol.dart';
import 'package:flutter/services.dart';

class Receiver {
  Receiver(this._bg, this._emit);

  final MethodChannel _bg;
  final void Function(Map<String, Object?>) _emit;
  final _n = Native.open();
  RawDatagramSocket? _sock;
  final String name =
      'nt-${Random.secure().nextInt(1 << 32).toRadixString(16).padLeft(8, '0')}';

  int? _session; // accepted session
  int? _pending; // session whose request is being handled
  late InternetAddress _from;
  late int _fromPort;
  int _tReq = 0, _tPower = 0, _tFocus = 0, _tAck = 0, _stray = 0;
  int _lastAudio = 0;
  Map<String, Object?> _powerAtReq = {};
  Timer? _watchdog;

  bool get running => _sock != null;

  Future<void> start({required bool restarted, required bool listen}) async {
    if (running) return;
    _listen = listen;
    final sock = await RawDatagramSocket.bind(
      InternetAddress.anyIPv4,
      receiverPort,
      reuseAddress: true,
    );
    _sock = sock;
    sock.listen((_) {
      for (Datagram? d; (d = sock.receive()) != null;) {
        _onDatagram(d!);
      }
    });
    await _bg.invokeMethod<void>('nsdRegister', {
      'name': name,
      'port': receiverPort,
    });
    _emit({'event': 'receiver_ready', 'name': name, 'restarted': restarted});
  }

  bool _listen = false;

  void _onDatagram(Datagram d) {
    final b = d.data;
    if (b.isEmpty) return;
    final v = ByteData.sublistView(b);
    switch (b[0]) {
      case req when b.length >= 5:
        unawaited(_onRequest(v.getUint32(1), d.address, d.port));
      case audio when b.length > 13:
        if (_session == null) {
          _stray++; // e.g. a stream that was running before a process restart
          return;
        }
        _lastAudio = _n.nowNs();
        final len = b.length - 13;
        _n.rxBuffer.setRange(0, len, b, 13);
        _n.rxPush(v.getUint32(1), v.getInt64(5), len);
      case end when b.length >= 5 && _session != null:
        _n.rxEnd(v.getUint32(1));
        Timer(const Duration(milliseconds: 400), _finish);
    }
  }

  Future<void> _onRequest(int id, InternetAddress from, int port) async {
    if (id == _session) {
      _send(packet(ack, id), from, port); // our ACK was lost
      return;
    }
    if (id == _pending) return;
    if (_session != null || _pending != null) {
      _send(packet(busy, id, 1), from, port);
      return;
    }
    _pending = id;
    _tReq = _n.nowNs();
    _powerAtReq = (await _bg.invokeMapMethod<String, Object?>('power'))!;
    _tPower = _n.nowNs();
    final focus = (await _bg.invokeMapMethod<String, Object?>('requestFocus'))!;
    _tFocus = _n.nowNs();
    final mode = focus['mode']! as int;
    // ADR-0009: refuse during another call or without focus.
    if (focus['granted'] != true || mode == 2 || mode == 3) {
      await _bg.invokeMethod<void>('abandonFocus');
      _pending = null;
      _send(packet(busy, id, 2), from, port);
      _emit({'event': 'refused', 'session': id, 'focus': focus});
      return;
    }
    final err = _n.rxStart(2, 1, _listen ? 0 : 1, 1, 1);
    if (err != 0) {
      _n.rxStop();
      await _bg.invokeMethod<void>('abandonFocus');
      _pending = null;
      _send(packet(busy, id, 3), from, port);
      _emit({'event': 'error', 'where': 'nt_rx_start', 'code': err});
      return;
    }
    _session = id;
    _pending = null;
    _from = from;
    _fromPort = port;
    _tAck = _n.nowNs();
    _lastAudio = _tAck;
    _send(packet(ack, id), from, port);
    // Abort if the stream never comes or stops without an end marker.
    _watchdog = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_n.nowNs() - _lastAudio > 5000000000) _finish();
    });
  }

  void _finish() {
    final id = _session;
    if (id == null) return;
    _watchdog?.cancel();
    _session = null;
    final st = _n.rxStop();
    unawaited(_bg.invokeMethod<void>('abandonFocus'));
    final t = _n.rxLatency(st[13]);
    final firstPlay = st[13] > 0 ? t[2] : 0;
    final result = {
      'session': id,
      'power_at_request': _powerAtReq,
      'request_to_ack_ms': (_tAck - _tReq) / 1e6,
      'power_query_ms': (_tPower - _tReq) / 1e6,
      'focus_ms': (_tFocus - _tPower) / 1e6,
      'stream_open_ms': (_tAck - _tFocus) / 1e6,
      'ack_to_first_play_ms': firstPlay == 0 ? null : (firstPlay - _tAck) / 1e6,
      'request_to_first_play_ms': firstPlay == 0
          ? null
          : (firstPlay - _tReq) / 1e6,
      'played': st[1],
      'plc': st[3],
      'late': st[4],
      'stray_audio_packets': _stray,
    };
    _send(reportPacket(result), _from, _fromPort);
    _emit({'event': 'session', ...result});
  }

  void _send(Uint8List p, InternetAddress to, int port) =>
      _sock?.send(p, to, port);
}
