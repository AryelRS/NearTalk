// SPDX-License-Identifier: GPL-3.0-or-later
/// Mutual QR pairing (protocol v1 §4.3–§4.5, ADR-0006, DP-006).
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:neartalk/core/contacts/contacts.dart';
import 'package:neartalk/core/crypto/channel.dart';
import 'package:neartalk/core/crypto/noise.dart';
import 'package:neartalk/core/crypto/sodium.dart';
import 'package:neartalk/core/identity/identity.dart';
import 'package:neartalk/core/platform/device.dart';
import 'package:neartalk/core/policy/policy.dart';
import 'package:neartalk/core/protocol/control.dart';
import 'package:neartalk/core/protocol/qr.dart';
import 'package:neartalk/core/protocol/wire.dart';
import 'package:neartalk/core/result.dart';
import 'package:neartalk/core/transport/frame_connection.dart';

/// What the pairing screens show.
sealed class PairingState {
  const PairingState();
}

final class Preparing extends PairingState {
  const Preparing();
}

/// The inviter shows [qrText] for [lifetime], measured on its monotonic
/// clock (§4.3).
final class Inviting extends PairingState {
  const Inviting(this.qrText, this.lifetime);
  final String qrText;
  final Duration lifetime;
}

final class Connecting extends PairingState {
  const Connecting();
}

/// Both screens show the 15-digit [sas]; the person compares all of it with
/// the other screen (§4.4). [repairing] when the peer is already a contact.
final class Verifying extends PairingState {
  const Verifying({
    required this.sas,
    required this.peerName,
    required this.repairing,
  });
  final String sas;
  final String peerName;
  final bool repairing;
}

/// Confirmed here; waiting for the other person.
final class AwaitingPeer extends PairingState {
  const AwaitingPeer();
}

final class Paired extends PairingState {
  const Paired(this.contact);
  final Contact contact;
}

/// The peer is a blocked contact: nothing is shown to it and the channel
/// lapses like an unconfirmed pairing (§4.5, DP-015).
final class PeerBlocked extends PairingState {
  const PeerBlocked();
}

enum PairingFailure {
  expired,
  cancelled,
  peerCancelled,
  timeout,
  unreachable,
  otherDevice,
  deviceIdCollision,
  tooManyPending,
  storage,
  protocol,

  /// A pending pairing was saved and will complete on the next contact (§4.5).
  incomplete,
}

final class Failed extends PairingState {
  const Failed(this.reason);
  final PairingFailure reason;
}

/// Step limits of §11; shorter in tests.
@immutable
final class PairingTimeouts {
  const PairingTimeouts({
    this.qr = const Duration(seconds: 120),
    this.firstFrame = const Duration(seconds: 1),
    this.handshake = const Duration(seconds: 3),
    this.hello = const Duration(seconds: 3),
    this.sas = const Duration(minutes: 2),
    this.commit = const Duration(seconds: 10),
  });
  final Duration qr, firstFrame, handshake, hello, sas, commit;
}

/// What both sides need to pair.
@immutable
final class PairingContext {
  const PairingContext({
    required this.identity,
    required this.contacts,
    required this.displayName,
    required this.networks,
    this.timeouts = const PairingTimeouts(),
  });
  final Identity identity;
  final ContactsRepository contacts;
  final String displayName;
  final List<LocalNetwork> networks;
  final PairingTimeouts timeouts;
}

/// Common surface of both sides for the screens.
sealed class Pairing {
  Pairing(this._context);

  final PairingContext _context;
  final _state = ValueNotifier<PairingState>(const Preparing());
  _Conversation? _conversation;

  ValueListenable<PairingState> get state => _state;

  /// The person confirmed that all 15 digits match.
  void confirm() => _conversation?.confirm();

  /// The person cancelled: aborts the pairing and forgets its `pending`.
  void cancel() {
    final conversation = _conversation;
    if (conversation != null) return conversation.cancel();
    _finish(const Failed(PairingFailure.cancelled));
  }

  /// Leaves the flow: cancels anything not finished.
  void dispose() {
    if (_state.value is! Paired && _state.value is! Failed) cancel();
  }

  void _finish(PairingState end) {
    if (_state.value is Paired || _state.value is Failed) return;
    _state.value = end;
    _onFinished();
  }

  void _onFinished() {}
}

/// The inviter: shows a QR and pairs with the device that scans it (§4.3).
final class PairingHost extends Pairing {
  PairingHost(super.context, {this.port = 47110});

  /// Preferred control port; an ephemeral one if it is taken (§7.1).
  final int port;

  final _otherDevice = ValueNotifier(false);
  ServerSocket? _server;
  SecretKey? _psk;
  Uint8List? _prologue;
  Timer? _expiry;
  var _verified = 0;
  final _seenEphemerals = <String>{};
  final _halfOpen = <InternetAddress, int>{};

  /// Another device used the QR (T-31): shown as a warning.
  ValueListenable<bool> get otherDeviceTried => _otherDevice;

  Future<void> start() async {
    final addresses = [
      for (final n in _context.networks)
        if (isLocalIPv4(n.address)) n.address,
    ].take(4).toList();
    if (addresses.isEmpty) {
      return _finish(const Failed(PairingFailure.unreachable));
    }
    ServerSocket server;
    try {
      server = await ServerSocket.bind(InternetAddress.anyIPv4, port);
    } on SocketException {
      server = await ServerSocket.bind(InternetAddress.anyIPv4, 0);
    }
    _listen(server, addresses);
  }

  void _listen(ServerSocket server, List<InternetAddress> addresses) {
    _server = server;
    final psk = _psk = SecretKey.random();
    final invite = encodeInvite(
      deviceId: _context.identity.deviceId,
      inviterKey: _context.identity.publicKey,
      psk: psk,
      port: server.port,
      addresses: addresses,
      expiresIn: _context.timeouts.qr.inSeconds.clamp(30, 300),
    );
    _prologue = invite.prologue;
    _expiry = Timer(_context.timeouts.qr, () {
      cancelQr();
      if (_conversation == null) _finish(const Failed(PairingFailure.expired));
    });
    server.listen(_accept);
    _state.value = Inviting(invite.text, _context.timeouts.qr);
  }

  /// Stops accepting new message 1 (screen left, app in the background or
  /// expired); a pairing past `PAIR_HELLO` goes on (§4.3).
  void cancelQr() {
    _expiry?.cancel();
    unawaited(_server?.close());
    _server = null;
    _psk?.destroy();
  }

  @override
  void _onFinished() {
    cancelQr();
  }

  Future<void> _accept(Socket socket) async {
    final ip = socket.remoteAddress;
    final total = _halfOpen.values.fold(0, (a, b) => a + b);
    if (total >= 8 || (_halfOpen[ip] ?? 0) >= 2) return socket.destroy();
    _halfOpen[ip] = (_halfOpen[ip] ?? 0) + 1;
    final connection = FrameConnection(socket);
    _Conversation? conversation;
    try {
      conversation = await _handshake(connection);
    } finally {
      _halfOpen[ip] = _halfOpen[ip]! - 1; // handshake over, either way
    }
    if (conversation == null) return;
    await conversation.run();
    // Failed before PAIR_HELLO: the QR may still serve another try.
    if (_conversation == conversation &&
        !conversation.helloExchanged &&
        _psk?.isDestroyed == false) {
      _conversation = null;
    }
  }

  /// The conversation of a verified message 1, or null after closing.
  Future<_Conversation?> _handshake(FrameConnection connection) async {
    final t = _context.timeouts;
    final frame = await connection.next(t.firstFrame);
    final psk = _psk;
    if (frame == null) {
      connection.close();
      return null;
    }
    if (psk == null ||
        psk.isDestroyed ||
        frame.length != handshakeFrameLength[Kind.hsPair1] ||
        frame[0] != protocolVersion ||
        frame[1] != Kind.hsPair1) {
      await connection.closeSilently();
      return null;
    }
    final message = Uint8List.sublistView(frame, 2);
    final ephemeral = String.fromCharCodes(message.take(keyLength));
    if (_seenEphemerals.contains(ephemeral)) {
      await connection.closeSilently();
      return null;
    }
    final handshake = Handshake.pairingInviter(
      prologue: _prologue!,
      localStatic: _context.identity.privateKey,
      psk: psk,
    );
    try {
      handshake.readMessage(message);
    } on CryptoFailure {
      await connection.closeSilently(); // counts only for its IP
      return null;
    }
    _seenEphemerals.add(ephemeral);
    if (++_verified > 5 || _conversation != null) {
      // T-31: someone else has this QR.
      handshake.abandon();
      _otherDevice.value = true;
      final current = _conversation;
      if (_verified > 5) cancelQr();
      if (current != null && current.helloExchanged) {
        cancelQr();
        current.fail(PairingFailure.otherDevice);
      }
      await connection.closeSilently();
      return null;
    }
    connection.send([
      protocolVersion,
      Kind.hsPair2,
      ...handshake.writeMessage(),
    ]);
    final result = handshake.finish();
    final peer = result.remoteStatic;
    final h = result.handshakeHash;
    final keys = deriveChannelKeys(result, media: false);
    return _conversation = _Conversation(
      this,
      SecureChannel(
        connection,
        sendKey: keys.controlR2I,
        receiveKey: keys.controlI2R,
      ),
      h: h,
      peerKey: peer,
    );
  }
}

/// The invitee: connects to the inviter of a scanned QR (§4.3).
final class PairingGuest extends Pairing {
  PairingGuest(super.context, this.invite);

  final PairingInvite invite;

  /// Whether the QR's key is a blocked contact: the UI warns before
  /// connecting (§4.2).
  bool get inviterBlocked =>
      _context.contacts.find(invite.inviterKey)?.policy.blocked ?? false;

  Future<void> start() async {
    _state.value = const Connecting();
    final t = _context.timeouts;
    final targets = [
      for (final a in invite.addresses)
        if (inLocalSubnet(a, _context.networks)) a,
    ];
    final watch = Stopwatch()..start();
    final connection = await FrameConnection.connectFirst(
      targets,
      invite.port,
      total: t.handshake,
    );
    if (connection == null) {
      invite.psk.destroy();
      return _finish(const Failed(PairingFailure.unreachable));
    }
    final handshake = Handshake.pairingInvitee(
      prologue: invite.prologue,
      localStatic: _context.identity.privateKey,
      inviterStatic: invite.inviterKey,
      psk: invite.psk,
    );
    try {
      connection.send([
        protocolVersion,
        Kind.hsPair1,
        ...handshake.writeMessage(),
      ]);
      final left = t.handshake - watch.elapsed;
      final frame = await connection.next(
        left.isNegative ? Duration.zero : left,
      );
      // A null frame: the inviter stayed silent (wrong psk, expired QR...).
      if (frame == null ||
          frame.length != handshakeFrameLength[Kind.hsPair2] ||
          frame[0] != protocolVersion ||
          frame[1] != Kind.hsPair2) {
        throw const CryptoFailure();
      }
      handshake.readMessage(Uint8List.sublistView(frame, 2));
    } on CryptoFailure {
      handshake.abandon();
      connection.close();
      return _finish(const Failed(PairingFailure.unreachable));
    } finally {
      invite.psk.destroy();
    }
    final result = handshake.finish();
    final h = result.handshakeHash;
    final peer = result.remoteStatic;
    final keys = deriveChannelKeys(result, media: false);
    final conversation = _conversation = _Conversation(
      this,
      SecureChannel(
        connection,
        sendKey: keys.controlI2R,
        receiveKey: keys.controlR2I,
      ),
      h: h,
      peerKey: peer,
      expectedDeviceId: invite.deviceId,
    );
    await conversation.run();
  }
}

/// The exchange after the handshake, the same on both sides (§4.5).
final class _Conversation {
  _Conversation(
    this._owner,
    this._channel, {
    required this._h,
    required this.peerKey,
    this.expectedDeviceId,
  });

  final Pairing _owner;
  final SecureChannel _channel;
  final Uint8List _h;
  final Uint8List peerKey;
  final Uint8List? expectedDeviceId;

  PairingContext get _context => _owner._context;
  ContactsRepository get _contacts => _context.contacts;

  Timer? _deadline;
  Uint8List? _peerDeviceId;
  String _peerName = '';
  Contact? _existing;
  var _blocked = false;
  var _confirmed = false;
  var _peerConfirmed = false;
  var _persisted = false;
  var _commitSent = false;
  Future<void>? _committing;
  var _commitReceived = false;
  var _ackReceived = false;
  var _paired = false;
  var _done = false;

  bool get helloExchanged => _peerDeviceId != null;

  Future<void> run() async {
    _channel.send(
      PairHello(
        deviceId: _context.identity.deviceId,
        name: _context.displayName,
      ),
    );
    _arm(_context.timeouts.hello);
    while (true) {
      final message = await _channel.receive();
      if (message == null) break;
      await _onMessage(message);
      if (_done) break;
    }
    _deadline?.cancel();
    if (!_done) _lost();
  }

  void confirm() {
    if (_done || _blocked || _confirmed || !helloExchanged) return;
    _confirmed = true;
    _channel.send(PairConfirm(_h));
    _owner._state.value = const AwaitingPeer();
    if (_peerConfirmed) _committing = _commit();
  }

  void cancel() {
    if (_done) return;
    if (!_blocked) _channel.send(const PairAbort());
    unawaited(_end(const Failed(PairingFailure.cancelled), forget: true));
  }

  void fail(PairingFailure reason) {
    if (_done) return;
    _channel.send(const PairAbort());
    unawaited(_end(Failed(reason), forget: true));
  }

  Future<void> _onMessage(ControlMessage message) async {
    if (_blocked) return; // nothing reaches a blocked peer (DP-015)
    if (message is PairingHash && !listEquals(message.h, _h)) {
      // Another pairing's h: abort and forget our pending (§4.5).
      return _end(const Failed(PairingFailure.protocol), forget: true);
    }
    switch (message) {
      case PairHello(:final deviceId, :final name) when !helloExchanged:
        _onHello(deviceId, name);
      case PairConfirm() when helloExchanged && !_peerConfirmed:
        _peerConfirmed = true;
        if (_confirmed) await (_committing = _commit());
      case PairCommit() when _confirmed && _peerConfirmed:
        await _committing; // our own commit may still be persisting
        if (!_commitSent) return;
        _commitReceived = true;
        await _markPaired(ackReceived: _ackReceived);
        _channel.send(PairCommitAck(_h));
        _maybeDone();
      case PairCommitAck() when _commitSent:
        _ackReceived = true;
        await _markPaired(ackReceived: true);
        _maybeDone();
      case PairAbort():
        await _end(const Failed(PairingFailure.peerCancelled), forget: true);
      case Close():
        _channel.close(); // the loop ends and _lost decides
      case ErrorMessage():
        await _end(const Failed(PairingFailure.protocol), forget: true);
      default:
        _channel.send(
          ErrorMessage(ProtocolError.unexpectedMessage, message.type),
        );
        await _end(const Failed(PairingFailure.protocol), forget: true);
    }
  }

  void _onHello(Uint8List deviceId, String name) {
    _peerDeviceId = deviceId;
    _peerName = sanitizeName(name);
    final expected = expectedDeviceId;
    if (expected != null && !listEquals(deviceId, expected)) {
      return fail(PairingFailure.protocol); // not the device of the QR
    }
    final existing = _existing = _contacts.find(peerKey);
    if (existing != null && existing.policy.blocked) {
      // No SAS and nothing sent: the channel lapses with the SAS deadline.
      _blocked = true;
      _owner._state.value = const PeerBlocked();
      _arm(_context.timeouts.sas);
      return;
    }
    final collision = _contacts.contacts.value.any(
      (c) =>
          listEquals(c.deviceId, deviceId) && !listEquals(c.publicKey, peerKey),
    );
    if (collision) return fail(PairingFailure.deviceIdCollision);
    _owner._state.value = Verifying(
      sas: safetyNumber(_h),
      peerName: _peerName,
      repairing: existing != null,
    );
    _arm(_context.timeouts.sas);
  }

  /// Both confirmed: persist `pending` with `ack_h`, then `PAIR_COMMIT` (§4.5).
  Future<void> _commit() async {
    final existing = _existing;
    if (existing == null &&
        _contacts.pendingCount >= ContactsRepository.maxPending) {
      return fail(PairingFailure.tooManyPending);
    }
    // Re-pairing an already mutual contact keeps it paired (and usable): the
    // static keys, and so its sessions, do not change.
    final contact = Contact(
      publicKey: peerKey,
      deviceId: _peerDeviceId!,
      alias: _peerName,
      pairingHash: _h,
      status: existing?.status == PairingStatus.paired
          ? PairingStatus.paired
          : PairingStatus.pending,
      since: DateTime.now(),
      awaitingAck: true,
      policy: existing?.policy ?? const ContactPolicy(),
    );
    if (await _contacts.save(contact) is Err) {
      return fail(PairingFailure.storage);
    }
    if (_done) return;
    _persisted = true;
    _commitSent = true;
    _channel.send(PairCommit(_h));
    _arm(_context.timeouts.commit);
  }

  Future<void> _markPaired({required bool ackReceived}) async {
    final current = _contacts.find(peerKey);
    if (current == null) return;
    _paired = true;
    await _contacts.save(
      current.copyWith(status: PairingStatus.paired, awaitingAck: !ackReceived),
    );
  }

  void _maybeDone() {
    if (!_commitReceived || !_ackReceived) return;
    _channel.send(const Close(CloseReason.done));
    unawaited(_end(Paired(_contacts.find(peerKey)!), forget: false));
  }

  /// The channel ended or a step timed out.
  void _lost() {
    if (_paired) {
      // Our ACK or theirs may be lost: ack_h completes it later (§4.5).
      unawaited(_end(Paired(_contacts.find(peerKey)!), forget: false));
    } else if (_persisted) {
      unawaited(_end(const Failed(PairingFailure.incomplete), forget: false));
    } else {
      unawaited(_end(const Failed(PairingFailure.timeout), forget: false));
    }
  }

  void _arm(Duration limit) {
    _deadline?.cancel();
    _deadline = Timer(limit, () {
      if (_done) return;
      _channel.close(); // run() sees the end and calls _lost
    });
  }

  /// Ends once; [forget] deletes a `pending` this pairing persisted (§4.5).
  Future<void> _end(PairingState end, {required bool forget}) async {
    if (_done) return;
    _done = true;
    _deadline?.cancel();
    _channel.close();
    if (forget && _persisted && !_paired && _existing == null) {
      await _contacts.remove(peerKey);
    }
    _owner._finish(end);
  }
}
