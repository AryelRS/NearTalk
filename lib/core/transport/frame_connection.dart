// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:neartalk/core/crypto/channel.dart';
import 'package:neartalk/core/crypto/sodium.dart';
import 'package:neartalk/core/protocol/control.dart';
import 'package:neartalk/core/protocol/wire.dart';

/// A TCP connection carrying length-prefixed frames (protocol v1 §6.2).
final class FrameConnection {
  FrameConnection(
    this._socket, {
    this.partialFrameLimit = const Duration(seconds: 5),
  }) {
    _socket.setOption(SocketOption.tcpNoDelay, true);
    _socket.done.ignore(); // errors end the stream below
    _socket.listen(
      _onData,
      onError: (Object _) => close(),
      onDone: () {
        _ended = true; // frames already received can still be read
        _wake();
      },
      cancelOnError: true,
    );
  }

  /// The first of [addresses] that accepts within [total], trying one every
  /// [stagger] apart (protocol v1 §4.3, §7.1); the others are closed.
  static Future<FrameConnection?> connectFirst(
    List<InternetAddress> addresses,
    int port, {
    Duration total = const Duration(seconds: 3),
    List<Duration> stagger = const [
      Duration.zero,
      Duration(milliseconds: 300),
      Duration(milliseconds: 700),
      Duration(milliseconds: 1000),
    ],
  }) async {
    if (addresses.isEmpty) return null;
    final winner = Completer<Socket?>();
    // Late sockets find the race over and are destroyed.
    final deadline = Timer(total, () {
      if (!winner.isCompleted) winner.complete(null);
    });
    var failures = 0;
    for (final (i, address) in addresses.indexed) {
      unawaited(
        Future.delayed(stagger[min(i, stagger.length - 1)], () async {
          if (winner.isCompleted) return;
          try {
            // ignore: close_sinks, handed to the winner or destroyed here
            final socket = await Socket.connect(address, port, timeout: total);
            winner.isCompleted ? socket.destroy() : winner.complete(socket);
          } on SocketException {
            if (++failures == addresses.length && !winner.isCompleted) {
              winner.complete(null);
            }
          }
        }),
      );
    }
    // ignore: close_sinks, the FrameConnection below owns and closes it
    final socket = await winner.future;
    deadline.cancel();
    return socket == null ? null : FrameConnection(socket);
  }

  static final _random = Random.secure();

  /// Frames waiting to be read; more than this closes the connection, so an
  /// unauthenticated peer cannot make us queue without bound (T-36).
  static const maxQueuedFrames = 8;

  /// How long an incomplete frame may wait for its rest (§6.2).
  final Duration partialFrameLimit;

  final Socket _socket;
  final _reader = FrameReader();
  final _frames = Queue<Uint8List>();
  Completer<void>? _waiter;
  Timer? _partial;
  Stopwatch? _sinceFrame;
  var _closed = false;
  var _ended = false;

  InternetAddress get remoteAddress => _socket.remoteAddress;

  /// Closed here, or ended by the peer.
  bool get isClosed => _closed || _ended;

  /// The next frame, or null if none arrives within [timeout] or the
  /// connection is closed and drained.
  Future<Uint8List?> next(Duration timeout) async {
    if (_frames.isEmpty && !isClosed) {
      final waiter = _waiter = Completer<void>();
      await waiter.future.timeout(timeout, onTimeout: () {});
    }
    return _frames.isEmpty ? null : _frames.removeFirst();
  }

  void send(List<int> frame) {
    if (!_closed) _socket.add(lengthPrefixed(frame));
  }

  /// Closes after flushing what was already sent (a final `PAIR_ABORT` or
  /// `CLOSE` must arrive), giving up after a second.
  void close() {
    if (_closed) return;
    _closed = true;
    _frames.clear(); // closing here drops unread input
    _partial?.cancel();
    unawaited(
      _socket
          .close()
          .timeout(const Duration(seconds: 1), onTimeout: () => null)
          .then((_) {}, onError: (_) {})
          .whenComplete(_socket.destroy),
    );
    _wake();
  }

  /// Closes without replying 250 ± 50 ms after the last frame arrived, not
  /// after the work it caused, so the timing never says why nor how many
  /// contacts were tried (protocol v1 §7.2).
  Future<void> closeSilently() async {
    final target = Duration(milliseconds: 200 + _random.nextInt(101));
    final remaining = target - (_sinceFrame?.elapsed ?? Duration.zero);
    if (remaining > Duration.zero) await Future<void>.delayed(remaining);
    close();
  }

  void _onData(Uint8List chunk) {
    if (_closed) return; // closing: the socket may still deliver a little
    final frames = _reader.add(chunk);
    if (frames == null) return close(); // length prefix out of range
    _frames.addAll(frames);
    if (frames.isNotEmpty) _sinceFrame = Stopwatch()..start();
    if (_frames.length > maxQueuedFrames) return close();
    if (_reader.hasPartialFrame) {
      _partial ??= Timer(partialFrameLimit, close);
    } else {
      _partial?.cancel();
      _partial = null;
    }
    if (_frames.isNotEmpty) _wake();
  }

  void _wake() {
    final waiter = _waiter;
    _waiter = null;
    if (waiter != null && !waiter.isCompleted) waiter.complete();
  }
}

/// CONTROL frames over a [FrameConnection] with the channel's keys
/// (protocol v1 §5, §6.2, §9).
final class SecureChannel {
  SecureChannel(
    this._connection, {
    required SecretKey sendKey,
    required SecretKey receiveKey,
  }) : _sealer = FrameSealer(sendKey),
       _opener = ControlOpener(receiveKey);

  final FrameConnection _connection;
  final FrameSealer _sealer;
  final ControlOpener _opener;

  bool get isClosed => _connection.isClosed;

  void send(ControlMessage message) {
    if (_connection.isClosed) return;
    _connection.send(
      _sealer.seal(const [protocolVersion, Kind.control], message.encode()),
    );
  }

  /// The next message, skipping ignorable ones, or null once the channel is
  /// closed. A frame that fails authentication closes it silently; an invalid
  /// message closes it with `ERROR` (§12).
  Future<ControlMessage?> receive() async {
    while (true) {
      // Null once closed and drained; protocol deadlines close it sooner.
      final frame = await _connection.next(const Duration(days: 1));
      if (frame == null) break;
      if (frame.length < 2 ||
          frame[0] != protocolVersion ||
          frame[1] != Kind.control) {
        break;
      }
      final plaintext = _opener.open(frame, controlHeaderLength);
      if (plaintext == null) break;
      final decoded = decodeControl(plaintext);
      if (decoded is Valid) return decoded.message;
      if (decoded is Invalid) {
        send(ErrorMessage(decoded.error, decoded.refMsgType));
        break;
      }
      // Ignored: keep reading.
    }
    close();
    return null;
  }

  /// Closes the connection and destroys the keys.
  void close() {
    _connection.close();
    _sealer.destroy();
    _opener.destroy();
  }
}
