// SPDX-License-Identifier: GPL-3.0-or-later
// F0.3 spike: dart:ffi bindings to android/app/src/main/cpp/ntaudio.c.
import 'dart:ffi';
import 'dart:typed_data';

const maxPacket = 400;

class Native {
  Native._(DynamicLibrary lib)
    : nowNs = lib.lookupFunction<Int64 Function(), int Function()>(
        'nt_now_ns',
        isLeaf: true,
      ),
      txStart = lib
          .lookupFunction<
            Int32 Function(Int32, Int32, Int32, Int32, Int32),
            int Function(int, int, int, int, int)
          >('nt_tx_start'),
      // Blocks: must not be a leaf call, or it would hold up GC in the other
      // isolates of the group (the UI included).
      txPop = lib.lookupFunction<Int32 Function(Int32), int Function(int)>(
        'nt_tx_pop',
      ),
      rxStart = lib
          .lookupFunction<
            Int32 Function(Int32, Int32, Int32, Int32, Int32),
            int Function(int, int, int, int, int)
          >('nt_rx_start'),
      rxPush = lib
          .lookupFunction<
            Void Function(Uint32, Int64, Int32),
            void Function(int, int, int)
          >('nt_rx_push', isLeaf: true),
      rxEnd = lib.lookupFunction<Void Function(Uint32), void Function(int)>(
        'nt_rx_end',
        isLeaf: true,
      ),
      txData = _bytes(lib, 'nt_tx_data').asTypedList(maxPacket),
      rxBuffer = _bytes(lib, 'nt_rx_buffer').asTypedList(maxPacket),
      _txMeta = lib.lookupFunction<_LongsFn, _LongsFn>(
        'nt_tx_meta',
        isLeaf: true,
      ),
      _txStop = lib.lookupFunction<_LongsFn, _LongsFn>('nt_tx_stop'),
      _rxStop = lib.lookupFunction<_LongsFn, _LongsFn>('nt_rx_stop'),
      _rxLatency = _longs(lib, 'nt_rx_latency');

  factory Native.open() => Native._(DynamicLibrary.open('libntaudio.so'));

  final int Function() nowNs;
  final int Function(
    int bitrate,
    int fec,
    int lossPct,
    int complexity,
    int tone,
  )
  txStart;
  final int Function(int timeoutMs) txPop;
  final int Function(
    int targetFrames,
    int fec,
    int mute,
    int media,
    int adaptive,
  )
  rxStart;
  final void Function(int seq, int captureNs, int len) rxPush;
  final void Function(int lastSeq) rxEnd;

  /// Last packet returned by [txPop] (a view on native memory).
  final Uint8List txData;

  /// Where the next packet for [rxPush] must be written.
  final Uint8List rxBuffer;

  final _LongsFn _txMeta;
  final _LongsFn _txStop;
  final _LongsFn _rxStop;
  final Pointer<Int64> _rxLatency;

  /// `[seq, capture_ns, ready_ns]` of the last popped packet.
  Int64List txMeta() => _txMeta().asTypedList(3);

  /// See `nt_tx_stop` in ntaudio.c for the meaning of each value.
  List<int> txStop() => List.of(_txStop().asTypedList(14));

  /// See `nt_rx_stop` in ntaudio.c for the meaning of each value.
  List<int> rxStop() => List.of(_rxStop().asTypedList(23));

  /// `[capture_ns, arrival_ns, play_ns]` triples of the last receive session.
  Int64List rxLatency(int count) =>
      Int64List.fromList(_rxLatency.asTypedList(3 * count));

  static Pointer<Uint8> _bytes(DynamicLibrary lib, String name) =>
      lib.lookupFunction<Pointer<Uint8> Function(), Pointer<Uint8> Function()>(
        name,
      )();

  static Pointer<Int64> _longs(DynamicLibrary lib, String name) =>
      lib.lookupFunction<_LongsFn, _LongsFn>(name)();
}

typedef _LongsFn = Pointer<Int64> Function();
