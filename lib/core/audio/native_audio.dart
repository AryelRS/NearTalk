// SPDX-License-Identifier: GPL-3.0-or-later
/// dart:ffi bindings to libntaudio.so (android/app/src/main/cpp/ntaudio.c).
library;

import 'dart:ffi';
import 'dart:io' show Platform;
import 'dart:typed_data';

const maxAudioPacket = 400;

final class NativeAudio {
  NativeAudio._(DynamicLibrary lib)
    : nowNs = lib.lookupFunction<Int64 Function(), int Function()>(
        'nt_now_ns',
        isLeaf: true,
      ),
      txStart = lib
          .lookupFunction<
            Int32 Function(Int32, Int32, Int32, Int32, Int32, Int32),
            int Function(int, int, int, int, int, int)
          >('nt_tx_start'),
      txSetLossPerc = lib
          .lookupFunction<Void Function(Int32), void Function(int)>(
            'nt_tx_set_loss_perc',
            isLeaf: true,
          ),
      // Blocks on condition variable: must NOT be a leaf call (R-002)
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
      rxMeanSquare = lib.lookupFunction<Int64 Function(), int Function()>(
        'nt_rx_mean_square',
        isLeaf: true,
      ),
      txData = _bytes(lib, 'nt_tx_data').asTypedList(maxAudioPacket),
      rxBuffer = _bytes(lib, 'nt_rx_buffer').asTypedList(maxAudioPacket),
      _txMeta = lib.lookupFunction<_LongsFn, _LongsFn>(
        'nt_tx_meta',
        isLeaf: true,
      ),
      _txStop = lib.lookupFunction<_LongsFn, _LongsFn>('nt_tx_stop'),
      _rxStop = lib.lookupFunction<_LongsFn, _LongsFn>('nt_rx_stop');

  /// Attempts to open libntaudio.so. Returns null if not on Android or if library load fails.
  static NativeAudio? open() {
    if (!Platform.isAndroid) return null;
    try {
      final lib = DynamicLibrary.open('libntaudio.so');
      return NativeAudio._(lib);
    } catch (_) {
      return null;
    }
  }

  final int Function() nowNs;
  final int Function(
    int bitrate,
    int fec,
    int lossPct,
    int complexity,
    int targetSize,
    int tone,
  )
  txStart;
  final void Function(int lossPct) txSetLossPerc;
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
  final int Function() rxMeanSquare;

  final Uint8List txData;
  final Uint8List rxBuffer;

  final _LongsFn _txMeta;
  final _LongsFn _txStop;
  final _LongsFn _rxStop;

  Int64List txMeta() => _txMeta().asTypedList(4);
  List<int> txStop() => List.of(_txStop().asTypedList(14));
  List<int> rxStop() => List.of(_rxStop().asTypedList(23));

  static Pointer<Uint8> _bytes(DynamicLibrary lib, String name) =>
      lib.lookupFunction<Pointer<Uint8> Function(), Pointer<Uint8> Function()>(
        name,
      )();
}

typedef _LongsFn = Pointer<Int64> Function();
