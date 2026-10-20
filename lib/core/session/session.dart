// SPDX-License-Identifier: GPL-3.0-or-later
/// Session state machine and PTT control plane (protocol v1 §7, §8, §9).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:neartalk/core/audio/audio_service.dart';
import 'package:neartalk/core/audio/native_audio.dart';
import 'package:neartalk/core/contacts/contacts.dart';
import 'package:neartalk/core/crypto/channel.dart';
import 'package:neartalk/core/crypto/noise.dart';
import 'package:neartalk/core/crypto/sodium.dart';
import 'package:neartalk/core/identity/identity.dart';
import 'package:neartalk/core/policy/policy.dart';
import 'package:neartalk/core/protocol/control.dart';
import 'package:neartalk/core/protocol/wire.dart';
import 'package:neartalk/core/result.dart';
import 'package:neartalk/core/transport/discovery.dart';
import 'package:neartalk/core/transport/frame_connection.dart';
import 'package:neartalk/core/transport/half_open_limits.dart';
import 'package:neartalk/core/transport/handshake_budget.dart';
import 'package:neartalk/core/transport/media_transport.dart';
import 'package:neartalk/core/transport/presence.dart';

/// UI and internal state of PTT transmission (design.md §5, §6).
sealed class SessionState {
  const SessionState();
}

/// No active transmission in either direction.
final class SessionIdle extends SessionState {
  const SessionIdle();

  @override
  String toString() => 'SessionIdle';
}

/// Initiator has sent `TX_REQUEST` and is waiting for `TX_ACCEPT` (§8.1).
final class SessionConnecting extends SessionState {
  const SessionConnecting({required this.contact, required this.sessionId});

  final Contact contact;
  final int sessionId;

  @override
  String toString() =>
      'SessionConnecting(contact: ${contact.alias}, session: $sessionId)';
}

/// Initiator received `TX_ACCEPT` and is transmitting (§8.1).
final class SessionTalking extends SessionState {
  const SessionTalking({
    required this.contact,
    required this.sessionId,
    required this.rxIndex,
    required this.mediaPort,
    required this.remoteAddress,
  });

  final Contact contact;
  final int sessionId;
  final int rxIndex;
  final int mediaPort;
  final InternetAddress remoteAddress;

  @override
  String toString() =>
      'SessionTalking(contact: ${contact.alias}, session: $sessionId)';
}

/// Receiver has accepted a transmission and is receiving (§8.2).
final class SessionReceiving extends SessionState {
  const SessionReceiving({
    required this.contact,
    required this.sessionId,
    required this.notifyOnly,
  });

  final Contact contact;
  final int sessionId;
  final bool notifyOnly;

  @override
  String toString() =>
      'SessionReceiving(contact: ${contact.alias}, session: $sessionId, notifyOnly: $notifyOnly)';
}

/// Receiver received a request resolving to `AskReceiver` (OQ-001, §8.2).
final class SessionAsking extends SessionState {
  const SessionAsking({required this.contact, required this.sessionId});

  final Contact contact;
  final int sessionId;

  @override
  String toString() =>
      'SessionAsking(contact: ${contact.alias}, session: $sessionId)';
}

/// Transmission could not start or was terminated unexpectedly (OQ-003, §8.1).
final class SessionUnavailable extends SessionState {
  const SessionUnavailable({this.contact, this.reason});

  final Contact? contact;
  final String? reason;

  @override
  String toString() =>
      'SessionUnavailable(contact: ${contact?.alias}, reason: $reason)';
}

/// Memory of the last 256 ephemeral keys `e` of session message 1 over 10 min
/// to reject replays without trusting message 1 (ADR-0006 C2, protocol v1 §7.2).
final class EphemeralMemory {
  EphemeralMemory({
    this.capacity = 256,
    this.ttl = const Duration(minutes: 10),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final int capacity;
  final Duration ttl;
  final DateTime Function() _now;

  final _entries = <String, DateTime>{};

  /// Whether [ephemeralKey] came in a message 1 that matched a contact within
  /// [ttl]: seeing it again is a replay.
  bool seen(Uint8List ephemeralKey) {
    _prune();
    return _entries.containsKey(base64.encode(ephemeralKey));
  }

  /// Records [ephemeralKey] of a message 1 that matched a contact. One that
  /// matched nobody is never recorded (protocol v1 §7.2): garbage cannot
  /// flush the memory, nor a copied `e` with a forged tag block the real one.
  void remember(Uint8List ephemeralKey) {
    _prune();
    final keyHex = base64.encode(ephemeralKey);
    if (_entries.containsKey(keyHex)) return;
    if (_entries.length >= capacity) {
      _entries.remove(_entries.keys.first);
    }
    _entries[keyHex] = _now();
  }

  void _prune() {
    final now = _now();
    _entries.removeWhere((_, time) => now.difference(time) > ttl);
  }

  void clear() => _entries.clear();
}

/// Attention quotas per identity (spec §8.2, protocol v1 §8.2).
/// Max 10 per minute and 60 per 10 minutes for requests that prompt or notify.
final class IdentityQuotas {
  IdentityQuotas({DateTime Function()? now}) : _now = now ?? DateTime.now;

  final DateTime Function() _now;
  final _records = <String, List<DateTime>>{};

  bool allow(Uint8List publicKey) {
    final keyHex = base64.encode(publicKey);
    final now = _now();
    final history = _records.putIfAbsent(keyHex, () => []);

    // Prune entries older than 10 minutes
    history.removeWhere((t) => now.difference(t) > const Duration(minutes: 10));

    final countLast10Min = history.length;
    final countLast1Min = history
        .where((t) => now.difference(t) <= const Duration(minutes: 1))
        .length;

    if (countLast1Min >= 10 || countLast10Min >= 60) {
      return false;
    }

    history.add(now);
    return true;
  }

  void clear() => _records.clear();
}

/// Abstract session and transmission manager.
abstract interface class SessionManager implements PresenceManager {
  ValueListenable<SessionState> get sessionState;

  /// Starts a PTT transmission to [contact].
  Future<Result<void>> startTransmission(Contact contact);

  /// Releases / cancels an active outgoing transmission.
  Future<void> stopTransmission();

  /// Accepts an incoming voice request awaiting confirmation (`SessionAsking`).
  Future<void> acceptIncoming(int sessionId);

  /// Rejects an incoming voice request awaiting confirmation (`SessionAsking`).
  Future<void> rejectIncoming(int sessionId);

  /// Plays a notify-only transmission from this instant on, live: «Escuchar»
  /// or unlocking the screen (ADR-0014). Nothing said before comes back.
  Future<void> listenIncoming(int sessionId);
}

/// Production implementation of [SessionManager] over TCP and Noise KK.
///
/// v0.1 runs one transmission at a time (ADR-0015): while one is requested,
/// sent, asked for or received, another is refused. Each direction ends only
/// through [_endOutgoing] or [_endIncoming], which free the microphone, the
/// speaker, the media socket and the media keys (ADR-0005, ADR-0015).
final class LanSessionManager implements SessionManager {
  LanSessionManager({
    required this.identity,
    required this.contacts,
    required this.discovery,
    required this.receiveState,
    AudioService? audioService,
    this.maxTransmissionDuration = const Duration(seconds: 60),
    this.unavailableFeedback = const Duration(seconds: 3),
    this.askTimeout = const Duration(seconds: 10),
    this.channelIdle = const Duration(seconds: 30),
    this.responderIdle = const Duration(seconds: 40),
    this.deviceRecheck = const Duration(seconds: 5),
    this._deviceConditionsProvider,
    Future<ServerSocket> Function(dynamic, int)? bindServer,
    Future<Socket> Function(dynamic, int, {Duration? timeout})? connectSocket,
    Future<RawDatagramSocket> Function(dynamic, int)? bindDatagramSocket,
    DateTime Function()? now,
    Random? random,
  }) : audioService =
           audioService ??
           (NativeAudio.open() != null
               ? PlatformAudioService()
               : MemoryAudioService()),
       _bindServer = bindServer ?? ServerSocket.bind,
       _connectSocket = connectSocket ?? Socket.connect,
       _bindDatagramSocket = bindDatagramSocket ?? RawDatagramSocket.bind,
       _now = now ?? DateTime.now,
       _random = random ?? Random.secure(),
       ephemeralMemory = EphemeralMemory(now: now),
       identityQuotas = IdentityQuotas(now: now);

  final Identity identity;
  final ContactsRepository contacts;
  final PeerDiscovery discovery;
  final ValueListenable<ReceiveState> receiveState;
  final AudioService audioService;

  /// Local limit of one transmission, sent or received (ADR-0015, AS-006).
  final Duration maxTransmissionDuration;

  /// How long «No disponible» stays before the session is idle again, so the
  /// user sees why nothing happened and can simply press again (§8.1).
  final Duration unavailableFeedback;

  /// How long an `AskReceiver` request waits for the user before `TX_REJECT`
  /// (protocol v1 §8.2: 10 s). Tests shorten it.
  final Duration askTimeout;

  /// How long an outgoing channel stays open without messages or a
  /// transmission before `CLOSE(idle)` (protocol v1 §7.4: 30 s). Tests
  /// shorten it.
  final Duration channelIdle;

  /// How long an incoming channel stays open without messages or a
  /// transmission (protocol v1 §7.4: 40 s), so a replayed message 1 does
  /// not keep a channel, and its STATUS updates, for ever. Tests shorten it.
  final Duration responderIdle;

  /// How often the device is read again while it reports a call or the
  /// system's do-not-disturb and a confirmed channel is open: their end
  /// raises no event, and those contacts must see it (TD-025). Tests
  /// shorten it.
  final Duration deviceRecheck;

  final Future<DeviceConditions> Function()? _deviceConditionsProvider;
  final Future<ServerSocket> Function(dynamic, int) _bindServer;
  final Future<Socket> Function(dynamic, int, {Duration? timeout})
  _connectSocket;
  final Future<RawDatagramSocket> Function(dynamic, int) _bindDatagramSocket;
  final DateTime Function() _now;
  final Random _random;

  @visibleForTesting
  final EphemeralMemory ephemeralMemory;

  @visibleForTesting
  final IdentityQuotas identityQuotas;

  // Media parameters of v0.1 (ADR-0008): Opus 24 kbps CBR in 20 ms frames
  // padded to S = 24 * 20 / 8 = 60 bytes (DP-016).
  static const _frameMs = 20;
  static const _bitrateKbps = 24;
  static const _frameBytes = 60;

  static const _responseTimeout = Duration(seconds: 12); // §8.1
  static const _vivacityTimeout = Duration(seconds: 3); // §8.1
  static const _firstStatusTimeout = Duration(seconds: 2); // §11
  static const _mediaSilenceLimit = Duration(seconds: 2); // §8.2
  static const _channelMaxAge = Duration(minutes: 9); // §7.4
  static const _responderLifetime = Duration(minutes: 10); // §7.4
  static const _maxEndpoints = 16; // §7.1, §11
  static const _sweepWidth = 4; // §7.1: NSD instances tried at once
  static const _sweepStart = Duration(milliseconds: 700); // §7.1
  static const _connectBudget = Duration(seconds: 3); // §11
  static const _maxIncomingChannels = 32; // §11
  static const _channelsPerContact = 3; // §7.2: confirmed in 10 s
  static const _channelsWindow = Duration(seconds: 10);
  static const _probeSpacing = Duration(seconds: 30); // §10
  static const _probeJitterMs = 5000; // §10: 0-5 s

  // A round every 35 s: with up to 5 s of jitter, two probes of one contact
  // are never closer than the 30 s of §10, and none is skipped.
  static const _probeRoundEvery = Duration(seconds: 35);

  // The sender's own limit starts later than ours (after TX_ACCEPT travels
  // and its microphone opens), so the receiver waits a little longer and the
  // sender's TX_END(limit), not our TX_STOP, normally ends the transmission.
  static const _receiverLimitGrace = Duration(seconds: 2);

  final _sessionState = ValueNotifier<SessionState>(const SessionIdle());
  final _presence = ValueNotifier<Map<String, StatusState>>(const {});

  @override
  ValueListenable<SessionState> get sessionState => _sessionState;

  @override
  ValueListenable<Map<String, StatusState>> get presence => _presence;

  /// The actual OS listening port, or null if stopped.
  int? get listeningPort => _server?.port;

  ServerSocket? _server;
  var _running = false;
  var _disposed = false;
  var _nextRxIndex = 1;
  Timer? _unavailableTimer;

  /// Our outgoing channels, at most one per contact (protocol v1 §7.2), by
  /// contact public key (base64), and the transmission sent through one of
  /// them, if any.
  final _outChannels = <String, _ManagedChannel>{};
  _Outgoing? _outgoing;

  /// Incoming channels by contact public key (base64), counted from their
  /// first CONTROL; every live one, earlier ones included, for STATUS
  /// updates; and the transmission received through one of them, if any.
  final _inChannels = <String, _ManagedChannel>{};
  final _liveIn = <_ManagedChannel>{};
  _Incoming? _incoming;

  // Before any DH (protocol v1 §7.2, §11, ADR-0006 C2, T-19, T-23).
  late final _halfOpen = HalfOpenLimits<FrameConnection>(
    evict: (connection) => connection.close(),
  );
  late final _handshakeBudget = HandshakeBudget(now: _now);

  /// When each contact's incoming channels were confirmed, for the limit of
  /// 3 every 10 s (§7.2), by contact public key (base64).
  final _confirmedAt = <String, List<DateTime>>{};

  /// What the device reported last, for the STATUS rule 4 (§9.1).
  var _device = const DeviceConditions();
  var _deviceReads = 0;
  var _deviceReadsApplied = 0;

  bool get _isFree => _outgoing == null && _incoming == null;

  @override
  Future<void> start() async {
    if (_running) return;
    _running = true;

    discovery.isNetworkAvailable.addListener(_onNetworkChanged);
    receiveState.addListener(_onLocalPolicyChanged);
    contacts.contacts.addListener(_onLocalPolicyChanged);
    _syncPresenceRounds();
    await _syncServer();
  }

  void _onNetworkChanged() => unawaited(_syncServer());

  /// The receiver's choice wins at any moment (INV-003, protocol v1 §8.2):
  /// going to do-not-disturb or offline, blocking or deleting the sender, or
  /// leaving it out of favorites-only ends its transmission at once.
  void _onLocalPolicyChanged() {
    final incoming = _incoming;
    if (incoming != null) {
      final decision = decideVoice(
        policy: switch (contacts.find(incoming.contact.publicKey)) {
          final contact? when contact.status == PairingStatus.paired =>
            contact.policy,
          _ => null,
        },
        state: receiveState.value,
        device: incoming.device,
      );
      if (decision is RejectVoice) unawaited(_stopIncoming(incoming));
    }
    // OFFLINE says CLOSE(offline) instead (§9.1).
    if (receiveState.value != ReceiveState.offline) _sendStatusUpdates();
    _closeChannelsOfGoneContacts();
    _syncPresenceRounds();
    unawaited(_syncServer());
  }

  var _serverSync = Future<void>.value();

  /// Listens only with a local network and outside OFFLINE, where no session
  /// is accepted (spec §4); going offline also closes the incoming channels
  /// with `CLOSE(offline)` (protocol v1 §9.1). Runs one at a time.
  Future<void> _syncServer() => _serverSync = _serverSync.then((_) async {
    final listen =
        _running &&
        discovery.isNetworkAvailable.value &&
        receiveState.value != ReceiveState.offline;
    if (listen) {
      await _bind();
      return;
    }
    await _unbind();
    if (receiveState.value == ReceiveState.offline) {
      // Every live channel, also those still waiting for their first CONTROL,
      // and ours: OFFLINE neither answers nor calls (spec §4).
      for (final managed in [..._liveIn, ..._outChannels.values]) {
        managed.channel.send(const Close(CloseReason.offline));
        managed.close();
      }
      if (!_disposed) _presence.value = const {};
    }
  });

  /// A deleted contact gets silence, not STATUS (protocol v1 §7.2), and we
  /// stop calling a deleted or blocked one.
  void _closeChannelsOfGoneContacts() {
    for (final key in _presence.value.keys.toList()) {
      final contact = contacts.find(base64.decode(key));
      if (contact == null ||
          contact.status != PairingStatus.paired ||
          contact.policy.blocked) {
        _presence.value = Map.unmodifiable({..._presence.value}..remove(key));
      }
    }
    for (final managed in [..._liveIn]) {
      final contact = contacts.find(managed.contact.publicKey);
      if (contact == null || contact.status == PairingStatus.unpaired) {
        managed.close();
        _forgetPresence(managed.contact);
      }
    }
    for (final managed in [..._outChannels.values]) {
      final contact = contacts.find(managed.contact.publicKey);
      if (contact == null ||
          contact.policy.blocked ||
          contact.status == PairingStatus.unpaired) {
        managed.close();
        _forgetPresence(managed.contact);
      }
    }
  }

  Future<void> _bind() async {
    if (_server != null) return;
    try {
      _server = await _bindServer(InternetAddress.anyIPv4, discovery.ownPort);
      _server?.listen(_handleIncomingConnection);
    } on SocketException {
      // Port in use or network down: the next network change retries.
    }
  }

  Future<void> _unbind() async {
    await _server?.close();
    _server = null;
    // Without a network (or stopped) nobody is reachable; going OFFLINE only
    // closes our door, it does not change what we know of others.
    if (!_disposed && (!_running || !discovery.isNetworkAvailable.value)) {
      _presence.value = const {};
    }
  }

  void _setState(SessionState state) {
    if (_disposed) return;
    _unavailableTimer?.cancel();
    _unavailableTimer = null;
    _sessionState.value = state;
  }

  /// «No disponible» for a moment, then idle (protocol v1 §8.1): never a
  /// state that blocks the next press or the next incoming request.
  void _showUnavailable(Contact? contact, String reason) {
    if (_disposed) return;
    _setState(SessionUnavailable(contact: contact, reason: reason));
    _unavailableTimer = Timer(unavailableFeedback, () {
      if (_sessionState.value is SessionUnavailable) {
        _setState(const SessionIdle());
      }
    });
  }

  void _setPresence(Contact contact, StatusState state) {
    if (_disposed) return;
    if (!_probeable(contacts.find(contact.publicKey))) {
      return;
    }
    final key = base64.encode(contact.publicKey);
    if (_presence.value[key] == state) return;
    _presence.value = Map.unmodifiable({..._presence.value, key: state});
  }

  // ---------------------------------------------------------------------
  // Incoming side: responder of the channel, receiver of the voice (§8.2).

  void _handleIncomingConnection(Socket socket) {
    unawaited(_serveIncoming(socket));
  }

  Future<void> _serveIncoming(Socket socket) async {
    final ip = socket.remoteAddress;
    // Only peers of our own networks (§7.1, T-23, T-29).
    if (!discovery.isLocalAddress(ip)) return socket.destroy();
    final connection = FrameConnection(socket);
    if (!_halfOpen.admit(ip.address, connection)) {
      return connection.close(); // too many from this address
    }
    try {
      final frame = await connection.next(const Duration(seconds: 1));
      if (frame == null ||
          frame.length != handshakeFrameLength[Kind.hsSession1] ||
          frame[0] != protocolVersion ||
          frame[1] != Kind.hsSession1) {
        await connection.closeSilently();
        return;
      }

      final m1 = frame.sublist(2);
      final ephemeralKey = Uint8List.fromList(m1.sublist(0, 32));

      // Budgets and replay check before any DH (ADR-0006 C2, §11).
      final known = contacts.contacts.value.any(
        (c) => c.lastAddress == ip.address,
      );
      if (!_handshakeBudget.allow(ip.address, knownAddress: known) ||
          ephemeralMemory.seen(ephemeralKey)) {
        await connection.closeSilently();
        return;
      }

      Contact? matchedContact;
      Handshake? matchedHandshake;

      // Noise KK against every contact, always all of them: no early exit,
      // so the time taken does not say who called (protocol v1 §7.2).
      for (final candidate in contacts.contacts.value) {
        if (candidate.status == PairingStatus.unpaired) continue;
        final handshake = Handshake.kk(
          initiator: false,
          prologue: sessionPrologue,
          localStatic: identity.privateKey,
          remoteStatic: candidate.publicKey,
        );
        var matched = false;
        try {
          handshake.readMessage(m1);
          matched = true;
        } on CryptoFailure {
          // Not this contact.
        }
        if (matched && matchedHandshake == null) {
          matchedContact = candidate;
          matchedHandshake = handshake;
        } else {
          handshake.abandon();
        }
      }

      if (matchedContact == null || matchedHandshake == null) {
        await connection.closeSilently();
        return;
      }
      // At most 3 confirmed channels of one contact every 10 s (§7.2).
      if (_recentlyConfirmed(matchedContact).length >= _channelsPerContact) {
        matchedHandshake.abandon();
        await connection.closeSilently();
        return;
      }
      ephemeralMemory.remember(ephemeralKey);

      final m2 = matchedHandshake.writeMessage();
      connection.send([protocolVersion, Kind.hsSession2, ...m2]);
      _halfOpen.release(connection);

      final result = matchedHandshake.finish();
      final keys = deriveChannelKeys(result, media: true);
      final channel = SecureChannel(
        connection,
        sendKey: keys.controlR2I,
        receiveKey: keys.controlI2R,
      );

      final managed = _ManagedChannel(
        channel: channel,
        contact: matchedContact,
        createdAt: _now(),
        remoteAddress: socket.remoteAddress,
        remotePort: socket.remotePort,
        mediaKey: keys.mediaI2R,
      );
      // Full: a new channel replaces the oldest one never confirmed (§11).
      if (_liveIn.length >= _maxIncomingChannels) {
        _liveIn
            .where((c) => !c.confirmed && !c.channel.isClosed)
            .firstOrNull
            ?.close();
      }
      _liveIn.add(managed);
      _armResponderIdle(managed);
      managed.lifeTimer = Timer(_responderLifetime, () => _endOfLife(managed));
      final device = await _readDevice();
      // Deleted or revoked while the device answered: silence (§7.2).
      final current = contacts.find(matchedContact.publicKey);
      if (current == null || current.status == PairingStatus.unpaired) {
        managed.close();
        _liveIn.remove(managed);
        return;
      }
      final status = statusStateForContact(
        current,
        receiveState.value,
        device: device,
      );
      channel.send(Status(status));
      managed.sentStatus = status;

      await _runIncomingChannelLoop(managed);
    } catch (_) {
      connection.close();
    } finally {
      _halfOpen.release(connection); // handshake over, either way
    }
  }

  /// When [contact]'s channels were confirmed in the last 10 s (§7.2).
  List<DateTime> _recentlyConfirmed(Contact contact) {
    final key = base64.encode(contact.publicKey);
    final now = _now();
    final times = (_confirmedAt[key] ?? [])
      ..removeWhere((t) => now.difference(t) >= _channelsWindow);
    if (times.isEmpty) {
      _confirmedAt.remove(key);
    } else {
      _confirmedAt[key] = times;
    }
    return times;
  }

  /// Reads the device; if the STATUS rule 4 changed (system do-not-disturb
  /// or a call, §9.1), the confirmed channels hear it (§7.3).
  Future<DeviceConditions> _readDevice() async {
    final provider = _deviceConditionsProvider;
    if (provider == null) return _device;
    final read = ++_deviceReads;
    final DeviceConditions device;
    try {
      device = await provider();
    } catch (_) {
      return _device; // the platform failed: the last known conditions
    }
    // A later read finished first: it is newer than this one.
    if (read < _deviceReadsApplied) return device;
    _deviceReadsApplied = read;
    final changed =
        device.systemDoNotDisturb != _device.systemDoNotDisturb ||
        device.inPhoneCall != _device.inPhoneCall;
    _device = device;
    if (changed && !_disposed) _sendStatusUpdates();
    _armDeviceRecheck();
    return device;
  }

  Timer? _deviceRecheckTimer;

  /// Reads the device again later while rule 4 holds for someone listening.
  void _armDeviceRecheck() {
    final busy = _device.inPhoneCall || _device.systemDoNotDisturb;
    final listening = _liveIn.any((c) => c.confirmed && !c.channel.isClosed);
    if (_disposed || !busy || !listening) return;
    if (_deviceRecheckTimer?.isActive ?? false) return;
    _deviceRecheckTimer = Timer(deviceRecheck, () => unawaited(_readDevice()));
  }

  Future<void> _runIncomingChannelLoop(_ManagedChannel managed) async {
    final contact = managed.contact;
    final key = base64.encode(contact.publicKey);

    try {
      while (true) {
        final msg = await managed.channel.receive();
        if (msg == null) break;
        final current = contacts.find(contact.publicKey);
        if (current == null || current.status == PairingStatus.unpaired) break;
        // Half-pairings authorize completion, never voice (protocol §4.5).
        if (current.status == PairingStatus.pending &&
            msg is! StatusAck &&
            msg is! PairCommit &&
            msg is! PairCommitAck &&
            msg is! Unpair &&
            msg is! Close &&
            msg is! ErrorMessage) {
          managed.channel.send(
            ErrorMessage(ProtocolError.unexpectedMessage, msg.type),
          );
          break;
        }
        // Ignorable: it does not keep the channel alive (§7.4).
        if (msg is! StatusAck) _armResponderIdle(managed);

        // Effects only after the first valid CONTROL, never after message 1
        // alone (protocol v1 §7.2).
        if (!managed.confirmed) {
          managed.confirmed = true;
          (_confirmedAt[key] ??= []).add(_now());
          // Known only once confirmed: a replayed message 1 never is (§11).
          _handshakeBudget.succeeded(managed.remoteAddress.address);
          _armDeviceRecheck(); // it may now be waiting for a call to end
          final previous = _inChannels[key];
          _inChannels[key] = managed;
          previous?.close();
          // Full: the oldest idle channel makes room (§11).
          if (_liveIn.length > _maxIncomingChannels) {
            _liveIn
                .where(
                  (c) =>
                      !identical(c, managed) &&
                      !identical(_incoming?.channel, c) &&
                      !c.channel.isClosed,
                )
                .firstOrNull
                ?.close();
          }
          // What changed while unconfirmed, before answering (§7.3).
          final status = statusStateForContact(
            current,
            receiveState.value,
            device: _device,
          );
          if (status != managed.sentStatus) {
            managed.sentStatus = status;
            managed.channel.send(Status(status));
          }
          // The source port of an incoming connection is ephemeral: learn
          // the address and keep the control port we already knew.
          await contacts.updateEndpoint(
            contact.publicKey,
            address: managed.remoteAddress.address,
            port:
                contacts.find(contact.publicKey)?.lastPort ??
                defaultControlPort,
          );
          // Presence is their STATUS on our own channel (§10): a call from
          // them says nothing of whether they would take ours.
        }

        await _onIncomingMessage(managed, msg);
      }
    } finally {
      managed.close();
      _liveIn.remove(managed);
      if (identical(_inChannels[key], managed)) _inChannels.remove(key);
      final incoming = _incoming;
      if (incoming != null && identical(incoming.channel, managed)) {
        await _endIncoming(incoming);
      }
    }
  }

  /// Protocol v1 §7.4: the responder closes after 40 s without messages,
  /// never under the transmission it carries.
  void _armResponderIdle(_ManagedChannel managed) {
    managed.idleTimer?.cancel();
    managed.idleTimer = Timer(responderIdle, () {
      if (identical(_incoming?.channel, managed)) {
        _armResponderIdle(managed);
        return;
      }
      managed.channel.send(const Close(CloseReason.idle));
      managed.close();
    });
  }

  /// Protocol v1 §7.4: and at 10 min of life, once its transmission ends.
  void _endOfLife(_ManagedChannel managed) {
    if (identical(_incoming?.channel, managed)) {
      managed.lifeTimer = Timer(
        const Duration(seconds: 1),
        () => _endOfLife(managed),
      );
      return;
    }
    managed.channel.send(const Close(CloseReason.lifetime));
    managed.close();
  }

  /// Protocol v1 §7.3: the responder sends STATUS again whenever it changes
  /// while a channel lives, so an open probe channel never shows a stale
  /// presence (a block looks like "unavailable", DP-015). Only to confirmed
  /// channels: a replayed message 1 must not watch the state change (T-41).
  void _sendStatusUpdates() {
    for (final managed in [..._liveIn]) {
      final contact = contacts.find(managed.contact.publicKey);
      if (contact == null || !managed.confirmed || managed.channel.isClosed) {
        continue;
      }
      final status = statusStateForContact(
        contact,
        receiveState.value,
        device: _device,
      );
      if (status == managed.sentStatus) continue;
      managed.sentStatus = status;
      managed.channel.send(Status(status));
    }
  }

  Future<void> _onIncomingMessage(
    _ManagedChannel managed,
    ControlMessage msg,
  ) async {
    switch (msg) {
      case TxRequest(:final sessionId):
        await _onTxRequest(managed, sessionId);
      case TxEnd(:final sessionId, :final frameCount):
        final incoming = _incoming;
        if (incoming != null &&
            identical(incoming.channel, managed) &&
            incoming.sessionId == sessionId) {
          audioService.endPlayback(frameCount);
          await _endIncoming(incoming);
        }
      case Unpair():
        await contacts.markUnpaired(managed.contact.publicKey);
        managed.close();
      case Close():
        managed.close();
      default:
        // Buzz arrives in F2.3; everything else is not for this side.
        break;
    }
  }

  Future<void> _onTxRequest(_ManagedChannel managed, int sessionId) async {
    // Busy: v0.1 receives one transmission at a time (protocol v1 §8.2).
    if (!_isFree) {
      managed.channel.send(TxReject(sessionId));
      return;
    }

    final device = await _readDevice();

    // Decide with the state of now, not the one before reading the device.
    if (!_isFree || managed.channel.isClosed) {
      managed.channel.send(TxReject(sessionId));
      return;
    }
    final current = contacts.find(managed.contact.publicKey);
    final decision = decideVoice(
      policy: current?.status == PairingStatus.paired ? current?.policy : null,
      state: receiveState.value,
      device: device,
    );

    switch (decision) {
      case RejectVoice():
        managed.channel.send(TxReject(sessionId));
      case AcceptVoice():
        await _accept(
          _claim(managed, current, sessionId, device),
          notifyOnly: false,
        );
      case NotifyOnly():
        if (!identityQuotas.allow(managed.contact.publicKey)) {
          managed.channel.send(TxReject(sessionId));
          return;
        }
        await _accept(
          _claim(managed, current, sessionId, device),
          notifyOnly: true,
        );
      case AskReceiver():
        if (!identityQuotas.allow(managed.contact.publicKey)) {
          managed.channel.send(TxReject(sessionId));
          return;
        }
        final incoming = _claim(managed, current, sessionId, device);
        _setState(
          SessionAsking(contact: incoming.contact, sessionId: sessionId),
        );
        incoming.askTimer = Timer(askTimeout, () {
          if (!incoming.accepted) unawaited(_stopIncoming(incoming));
        });
    }
  }

  /// Takes the single incoming slot before any await, so a second request
  /// arriving meanwhile is refused.
  _Incoming _claim(
    _ManagedChannel managed,
    Contact? current,
    int sessionId,
    DeviceConditions device,
  ) => _incoming = _Incoming(
    channel: managed,
    contact: current ?? managed.contact,
    sessionId: sessionId,
    device: device,
    startedAt: _now(),
  );

  Future<void> _accept(_Incoming incoming, {required bool notifyOnly}) async {
    final managed = incoming.channel;
    final sessionId = incoming.sessionId;
    incoming
      ..accepted = true
      ..notifyOnly = notifyOnly;
    incoming.askTimer?.cancel();

    final rxIndex = _nextRxIndex++;
    final mediaPort = discovery.ownPort > 0
        ? discovery.ownPort
        : (listeningPort ?? defaultControlPort);

    final mediaKey = managed.mediaKey;
    if (mediaKey != null) {
      incoming.receiver = MediaReceiver(
        opener: MediaOpener(mediaKey.sub(0, mediaKey.length)),
        expectedRxIndex: rxIndex,
        expectedSessionId: sessionId,
        expectedS: _frameBytes,
        expectedFrameMs: _frameMs,
        onViolationThresholdExceeded: () => unawaited(_stopIncoming(incoming)),
      );
    }

    try {
      final socket = await _bindDatagramSocket(
        InternetAddress.anyIPv4,
        mediaPort,
      );
      incoming.socket = socket;
      incoming.socketSubscription = socket.listen(
        (_) => _drainMedia(incoming, socket),
      );
    } on SocketException {
      // No media can arrive: the silence limit below ends the transmission.
    }

    // Playback opens before TX_ACCEPT so the first frames are not lost: the
    // player drops frames until it runs. Protocol v1 §8.2 asks the reverse
    // (accept first, ADR-0002) and opening blocks this isolate 190-454 ms;
    // TD-017 tracks buffering frames natively so the order can flip.
    if (!notifyOnly && identical(_incoming, incoming)) {
      await audioService.startPlayback(frameMs: _frameMs, fec: true);
    }
    if (!identical(_incoming, incoming)) {
      // Ended while opening the socket or the speaker.
      await incoming.release(audioService);
      return;
    }

    managed.channel.send(
      TxAccept(sessionId: sessionId, rxIndex: rxIndex, mediaPort: mediaPort),
    );
    incoming.lastMediaAt = _now();
    _setState(
      SessionReceiving(
        contact: incoming.contact,
        sessionId: sessionId,
        notifyOnly: notifyOnly,
      ),
    );

    // RX_REPORT every second in every mode, so the sender cannot tell
    // notify-only apart (§8.2, ADR-0014).
    incoming.reportTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _report(incoming),
    );
    incoming.limitTimer = Timer(
      maxTransmissionDuration + _receiverLimitGrace,
      () => unawaited(_stopIncoming(incoming)),
    );
  }

  void _drainMedia(_Incoming incoming, RawDatagramSocket socket) {
    for (Datagram? d; (d = socket.receive()) != null;) {
      final frame = incoming.receiver?.processDatagram(d!.data);
      if (frame == null) continue;
      incoming
        ..packets += 1
        ..firstSeq ??= frame.frameSeq
        ..lastMediaAt = _now();
      final highest = incoming.highestSeq;
      if (highest == null || frame.frameSeq > highest) {
        incoming.highestSeq = frame.frameSeq;
      }
      if (!incoming.notifyOnly && identical(_incoming, incoming)) {
        audioService.pushPlaybackFrame(frame.opus, frame.frameSeq);
      }
    }
  }

  void _report(_Incoming incoming) {
    if (!identical(_incoming, incoming) || incoming.channel.channel.isClosed) {
      return;
    }
    // Protocol v1 §8.2: 2 s without media ends the transmission.
    if (_now().difference(incoming.lastMediaAt) > _mediaSilenceLimit) {
      unawaited(_stopIncoming(incoming));
      return;
    }
    final first = incoming.firstSeq;
    final highest = incoming.highestSeq;
    final expected = first != null && highest != null
        ? highest - first + 1
        : incoming.packets;
    final lost = (expected - incoming.packets).clamp(0, expected);
    final permille = expected > 0
        ? (lost * 1000 ~/ expected).clamp(0, 1000)
        : 0;
    incoming.channel.channel.send(
      RxReport(sessionId: incoming.sessionId, lossPermille: permille),
    );
    // A call or the system's do-not-disturb that starts meanwhile ends it
    // within a second: never louder than the system (OQ-011, T-17, TD-025).
    unawaited(
      _readDevice().then((device) {
        if (device.inPhoneCall || device.systemDoNotDisturb) {
          unawaited(_stopIncoming(incoming));
        }
      }),
    );
  }

  /// Ends an incoming transmission from this side (§8.2): `TX_STOP` once
  /// accepted, `TX_REJECT` while it was still being asked for.
  Future<void> _stopIncoming(_Incoming incoming) async {
    if (!identical(_incoming, incoming)) return;
    incoming.channel.channel.send(
      incoming.accepted
          ? TxStop(incoming.sessionId)
          : TxReject(incoming.sessionId),
    );
    await _endIncoming(incoming);
  }

  /// The single way an incoming transmission ends (ADR-0015).
  Future<void> _endIncoming(_Incoming incoming) async {
    if (!identical(_incoming, incoming)) return;
    _incoming = null;
    _setState(const SessionIdle());
    await incoming.release(audioService);
  }

  @override
  Future<void> acceptIncoming(int sessionId) async {
    final incoming = _incoming;
    if (incoming == null ||
        incoming.accepted ||
        incoming.sessionId != sessionId) {
      return;
    }
    if (incoming.channel.channel.isClosed) {
      await _endIncoming(incoming);
      return;
    }
    await _accept(incoming, notifyOnly: false);
  }

  @override
  Future<void> rejectIncoming(int sessionId) async {
    final incoming = _incoming;
    if (incoming == null ||
        incoming.accepted ||
        incoming.sessionId != sessionId) {
      return;
    }
    await _stopIncoming(incoming);
  }

  @override
  Future<void> listenIncoming(int sessionId) async {
    final incoming = _incoming;
    if (incoming == null ||
        !incoming.accepted ||
        !incoming.notifyOnly ||
        incoming.sessionId != sessionId) {
      return;
    }
    // Frames that arrived until now were dropped undecoded (INV-001).
    await audioService.startPlayback(frameMs: _frameMs, fec: true);
    if (!identical(_incoming, incoming)) {
      await audioService.stopPlayback();
      return;
    }
    incoming.notifyOnly = false;
    _setState(
      SessionReceiving(
        contact: incoming.contact,
        sessionId: sessionId,
        notifyOnly: false,
      ),
    );
  }

  // ---------------------------------------------------------------------
  // Outgoing side: initiator of the channel, sender of the voice (§8.1).

  @override
  Future<Result<void>> startTransmission(Contact contact) async {
    if (!_isFree) return const Err(NetworkFailure());
    if (contacts.find(contact.publicKey)?.status != PairingStatus.paired) {
      return const Err(NetworkFailure());
    }

    final out = _outgoing = _Outgoing(contact, _random.nextInt(0x7fffffff) + 1);
    // Feedback before the network: reaching the peer may take seconds.
    _setState(SessionConnecting(contact: contact, sessionId: out.sessionId));

    final managed = await _outChannelTo(contact);
    if (!identical(_outgoing, out)) {
      // Released while connecting: stopTransmission already went idle.
      return const Err(NetworkFailure());
    }
    if (managed == null) {
      _outgoing = null;
      _showUnavailable(contact, 'unreachable');
      return const Err(NetworkFailure());
    }

    out.channel = managed;
    if (contacts.find(contact.publicKey)?.status != PairingStatus.paired) {
      await _endOutgoing(out, null, closeChannel: true);
      return const Err(NetworkFailure());
    }
    managed.channel.send(
      TxRequest(
        sessionId: out.sessionId,
        frameMs: _frameMs,
        bitrateKbps: _bitrateKbps,
        fec: true,
      ),
    );
    out.responseTimer = Timer(_responseTimeout, () {
      if (!out.talking) {
        // A receiver silent for 12 s likely moved or died: the next press
        // opens a fresh channel instead of waiting on this one again.
        unawaited(
          _endOutgoing(
            out,
            TxEndReason.cancelled,
            unavailable: 'timeout',
            closeChannel: true,
          ),
        );
      }
    });

    await out.answered.future;
    return out.talking && identical(_outgoing, out)
        ? const Ok(null)
        : const Err(NetworkFailure());
  }

  @override
  Future<void> stopTransmission() async {
    final out = _outgoing;
    if (out == null) return;
    await _endOutgoing(
      out,
      out.channel == null
          ? null // TX_REQUEST was never sent
          : (out.talking ? TxEndReason.released : TxEndReason.cancelled),
    );
  }

  /// One listener per outgoing channel for its whole life: transmissions
  /// come and go, the reader stays (two readers would split the frames).
  Future<void> _runOutgoingChannelLoop(_ManagedChannel managed) async {
    try {
      while (true) {
        final msg = await managed.channel.receive();
        if (msg == null) break;
        _armIdle(managed);
        await _onOutgoingMessage(managed, msg);
      }
    } finally {
      managed.close();
      final key = base64.encode(managed.contact.publicKey);
      if (identical(_outChannels[key], managed)) {
        _outChannels.remove(key);
        // Closed for idleness or age, by either side, its last STATUS holds
        // until the next probe instead of flickering. Otherwise (OFFLINE,
        // blocked, gone): without a channel, «No disponible» (§10).
        final routine =
            managed.closeReason == CloseReason.idle ||
            managed.closeReason == CloseReason.lifetime;
        if (!routine) _forgetPresence(managed.contact);
      }
      final out = _outgoing;
      if (out != null && identical(out.channel, managed)) {
        await _endOutgoing(out, null, unavailable: 'closed');
      }
    }
  }

  Future<void> _onOutgoingMessage(
    _ManagedChannel managed,
    ControlMessage msg,
  ) async {
    switch (msg) {
      case Unpair():
        await contacts.markUnpaired(managed.contact.publicKey);
        managed.close();
        return;
      case Status(:final state):
        _setPresence(managed.contact, state);
      case Close(:final reason):
        managed
          ..closeReason = reason
          ..close();
      default:
        break;
    }

    final out = _outgoing;
    if (out == null || !identical(out.channel, managed)) return;
    if (out.talking) _armVivacity(out);

    switch (msg) {
      case TxAccept(:final sessionId, :final rxIndex, :final mediaPort)
          when sessionId == out.sessionId && !out.talking:
        await _beginTalking(out, rxIndex, mediaPort);
      case TxReject(:final sessionId)
          when sessionId == out.sessionId && !out.talking:
        await _endOutgoing(out, null, unavailable: 'rejected');
      case TxStop(:final sessionId) when sessionId == out.sessionId:
        await _endOutgoing(out, null, unavailable: 'stopped');
      case RxReport(:final lossPermille) when out.talking:
        audioService.updatePacketLoss(lossPermille);
      default:
        break;
    }
  }

  Future<void> _beginTalking(_Outgoing out, int rxIndex, int mediaPort) async {
    final managed = out.channel!;
    out
      ..talking = true
      ..responseTimer?.cancel();

    final mediaKey = managed.mediaKey;
    if (mediaKey != null) {
      out.sender = MediaSender(
        sealer: FrameSealer(mediaKey.sub(0, mediaKey.length)),
        rxIndex: rxIndex,
        sessionId: out.sessionId,
      );
    }

    _setState(
      SessionTalking(
        contact: out.contact,
        sessionId: out.sessionId,
        rxIndex: rxIndex,
        mediaPort: mediaPort,
        remoteAddress: managed.remoteAddress,
      ),
    );
    out.limitTimer = Timer(
      maxTransmissionDuration,
      () => unawaited(_endOutgoing(out, TxEndReason.limit)),
    );
    _armVivacity(out);

    try {
      out.socket = await _bindDatagramSocket(InternetAddress.anyIPv4, 0);
    } on SocketException {
      // No media leaves; the receiver's silence limit ends the transmission.
    }
    if (!identical(_outgoing, out)) {
      out.socket?.close();
      return;
    }

    await audioService.startCapture(
      bitrateKbps: _bitrateKbps,
      frameMs: _frameMs,
      fec: true,
      onFrame: (frame, seq) {
        final socket = out.socket;
        final sender = out.sender;
        if (!identical(_outgoing, out) || socket == null || sender == null) {
          return;
        }
        out.framesSent++;
        socket.send(
          sender.sealFrame(frameSeq: seq, opus: frame),
          managed.remoteAddress,
          mediaPort,
        );
      },
    );
    // Released while the microphone was opening: _endOutgoing already
    // stopped it, and the audio service drops a start that a stop overtook.
    // Stopping again here could cut the capture of a newer press.
    if (!identical(_outgoing, out)) return;
    // startTransmission answers once the microphone is live.
    out.answer();
  }

  /// Protocol v1 §8.1: 3 s without any CONTROL from the receiver end the
  /// transmission and close the channel, without waiting for TCP.
  void _armVivacity(_Outgoing out) {
    out.vivacityTimer?.cancel();
    out.vivacityTimer = Timer(_vivacityTimeout, () {
      unawaited(
        _endOutgoing(
          out,
          TxEndReason.error,
          unavailable: 'no_control',
          closeChannel: true,
        ),
      );
    });
  }

  /// The single way an outgoing transmission ends (ADR-0015): `TX_END` with
  /// [reason] when given, then microphone, socket and media key are freed.
  /// With [unavailable] the user sees «No disponible» for a moment.
  Future<void> _endOutgoing(
    _Outgoing out,
    TxEndReason? reason, {
    String? unavailable,
    bool closeChannel = false,
  }) async {
    if (!identical(_outgoing, out)) return;
    _outgoing = null;
    out.cancelTimers();
    // No frame leaves after this point: onFrame checks _outgoing.
    final managed = out.channel;
    if (managed != null && reason != null) {
      managed.channel.send(
        TxEnd(
          sessionId: out.sessionId,
          frameCount: out.framesSent,
          reason: reason,
        ),
      );
    }
    if (closeChannel) managed?.close();
    if (unavailable != null) {
      _showUnavailable(out.contact, unavailable);
    } else {
      _setState(const SessionIdle());
    }
    out.answer();
    if (out.talking) await audioService.stopCapture();
    out.sender?.destroy();
    out.socket?.close();
  }

  /// Connections under way, by contact public key (base64).
  final _connecting = <String, Future<_ManagedChannel?>>{};

  /// Our channel to [contact]: the open one, the one being opened (press,
  /// release and press again while connecting share it, so no channel is
  /// left behind with its keys), or a new one.
  Future<_ManagedChannel?> _outChannelTo(Contact contact) {
    if (contacts.find(contact.publicKey)?.status == PairingStatus.unpaired) {
      return Future.value(null);
    }
    final key = base64.encode(contact.publicKey);
    final existing = _outChannels[key];
    final inUse = existing != null && identical(_outgoing?.channel, existing);
    if (existing != null &&
        !existing.channel.isClosed &&
        (inUse || _now().difference(existing.createdAt) < _channelMaxAge)) {
      return Future.value(existing);
    }
    final pending = _connecting[key];
    if (pending != null) return pending;

    // Too old to start a transmission on (protocol v1 §7.4): a fresh one.
    existing?.close();
    _outChannels.remove(key);
    final connecting = _connectOutChannel(contact);
    _connecting[key] = connecting;
    return connecting.whenComplete(() {
      if (identical(_connecting[key], connecting)) _connecting.remove(key);
    });
  }

  /// Where [contact] may listen, in the order to try (§7.1): its last
  /// address, if any ([lastFirst]), then at most 16 NearTalk instances
  /// announced on the LAN in random order, so fake instances cannot push
  /// the real one out (the handshake tells which one it is).
  ({List<_Endpoint> endpoints, bool lastFirst}) _endpointsOf(Contact contact) {
    final last = InternetAddress.tryParse(contact.lastAddress ?? '');
    final lastPort = contact.lastPort;
    // An address from another network is never called: it would follow the
    // device from Wi-Fi to Wi-Fi (§7.1, T-29).
    final first =
        last != null && lastPort != null && discovery.isLocalAddress(last)
        ? (address: last, port: lastPort)
        : null;
    final announced = [
      for (final peer in discovery.discoveredPeers.value)
        if (first == null ||
            peer.address != first.address ||
            peer.port != first.port)
          (address: peer.address, port: peer.port),
    ]..shuffle(_random);
    return (
      endpoints: [?first, ...announced.take(_maxEndpoints)],
      lastFirst: first != null,
    );
  }

  Future<_ManagedChannel?> _connectOutChannel(Contact contact) async {
    // A press must not hang in «Conectando» behind stalling instances.
    final elapsed = Stopwatch()..start();
    final (:endpoints, :lastFirst) = _endpointsOf(contact);
    final connected = await _firstConnected(
      contact,
      endpoints,
      elapsed,
      lastFirst: lastFirst,
    );
    if (connected != null) {
      final (:managed, :status) = connected;
      await contacts.updateEndpoint(
        contact.publicKey,
        address: managed.remoteAddress.address,
        port: managed.remotePort,
      );
      // Checked after the write: an UNPAIR may have arrived meanwhile.
      final current = contacts.find(contact.publicKey);
      if (current == null || current.status == PairingStatus.unpaired) {
        managed.close();
        return null;
      }
      // Only the winner confirms, so the losers do not spend the
      // receiver's 3 channels every 10 s (§7.2, §7.3).
      managed.channel.send(const StatusAck());
      _setPresence(contact, status);
      // At most one outgoing channel per contact (protocol v1 §7.2).
      final key = base64.encode(contact.publicKey);
      final previous = _outChannels[key];
      if (previous != null && !identical(previous, managed)) {
        previous.close();
      }
      _outChannels[key] = managed;
      _armIdle(managed);
      unawaited(_runOutgoingChannelLoop(managed));
      return managed;
    }
    return null;
  }

  /// The first of [endpoints] that completes the handshake, trying 4 at
  /// once and none after the connection budget (§7.1, §11); a later one
  /// that also completes is closed. With [lastFirst], the last address
  /// goes alone until it fails or 700 ms pass, so a stalling old address
  /// never keeps the announced instances from being tried.
  Future<({_ManagedChannel managed, StatusState status})?> _firstConnected(
    Contact contact,
    List<_Endpoint> endpoints,
    Stopwatch elapsed, {
    required bool lastFirst,
  }) {
    final winner =
        Completer<({_ManagedChannel managed, StatusState status})?>();
    var next = 0;
    var running = 0;
    var holding = lastFirst;
    void launch() {
      while (!(holding && next > 0) &&
          running < _sweepWidth &&
          next < endpoints.length &&
          !winner.isCompleted &&
          elapsed.elapsed <= _connectBudget) {
        final ep = endpoints[next++];
        running++;
        unawaited(
          _tryConnectEndpoint(contact, ep.address, ep.port)
              .then((connected) => connected, onError: (_) => null)
              .then((connected) {
                running--;
                holding = false;
                if (connected != null && !winner.isCompleted) {
                  winner.complete(connected);
                } else {
                  connected?.managed.close();
                  launch();
                }
                if (running == 0 && !winner.isCompleted) {
                  winner.complete(null);
                }
              }),
        );
      }
    }

    final release = Timer(_sweepStart, () {
      holding = false;
      launch();
    });
    unawaited(winner.future.whenComplete(release.cancel));
    launch();
    if (running == 0 && !winner.isCompleted) winner.complete(null);
    return winner.future;
  }

  /// Protocol v1 §7.4: the initiator closes a channel with `CLOSE(idle)`
  /// after 30 s without messages and without a transmission on it.
  void _armIdle(_ManagedChannel managed) {
    managed.idleTimer?.cancel();
    managed.idleTimer = Timer(channelIdle, () {
      if (identical(_outgoing?.channel, managed)) {
        _armIdle(managed);
        return;
      }
      managed.channel.send(const Close(CloseReason.idle));
      managed
        ..closeReason = CloseReason.idle
        ..close();
    });
  }

  /// A channel to [contact] at one endpoint, with the first STATUS.
  Future<({_ManagedChannel managed, StatusState status})?> _tryConnectEndpoint(
    Contact contact,
    InternetAddress address,
    int port,
  ) async {
    // ignore: close_sinks, closed in FrameConnection
    Socket? socket;
    try {
      socket = await _connectSocket(
        address,
        port,
        timeout: const Duration(milliseconds: 1500),
      );
    } catch (_) {
      return null;
    }

    final connection = FrameConnection(socket);
    final handshake = Handshake.kk(
      initiator: true,
      prologue: sessionPrologue,
      localStatic: identity.privateKey,
      remoteStatic: contact.publicKey,
    );

    ChannelKeys? keys;
    SecureChannel? channel;
    try {
      final m1 = handshake.writeMessage();
      connection.send([protocolVersion, Kind.hsSession1, ...m1]);

      final frame2 = await connection.next(const Duration(seconds: 2));
      if (frame2 == null ||
          frame2.length != handshakeFrameLength[Kind.hsSession2] ||
          frame2[0] != protocolVersion ||
          frame2[1] != Kind.hsSession2) {
        handshake.abandon();
        connection.close();
        return null;
      }

      handshake.readMessage(frame2.sublist(2));
      keys = deriveChannelKeys(handshake.finish(), media: true);
      channel = SecureChannel(
        connection,
        sendKey: keys.controlI2R,
        receiveKey: keys.controlR2I,
      );

      // The responder speaks first with STATUS, within 2 s of the handshake
      // (protocol v1 §7.3, §11): a silent peer must not hang «Conectando».
      final first = await channel.receive().timeout(
        _firstStatusTimeout,
        onTimeout: () => null,
      );
      if (first is! Status) {
        channel.close();
        keys.mediaI2R?.destroy();
        return null;
      }
      return (
        managed: _ManagedChannel(
          channel: channel,
          contact: contact,
          createdAt: _now(),
          remoteAddress: address,
          remotePort: port,
          mediaKey: keys.mediaI2R,
        ),
        status: first.state,
      );
    } catch (_) {
      handshake.abandon();
      if (channel != null) {
        channel.close(); // destroys the control keys
      } else {
        connection.close();
        keys?.controlI2R.destroy();
        keys?.controlR2I.destroy();
      }
      keys?.mediaI2R?.destroy();
      return null;
    }
  }

  @override
  Future<StatusState?> probe(Contact contact) async {
    if (!_probeable(contacts.find(contact.publicKey))) return null;
    // OFFLINE neither answers nor calls (spec §4).
    if (receiveState.value == ReceiveState.offline) return null;
    final key = base64.encode(contact.publicKey);
    final open = _outChannels[key];
    // An open channel already carries every STATUS change (§7.3).
    if (open != null && !open.channel.isClosed) return _presence.value[key];
    // A probe or a press is already connecting: its answer is ours too.
    final pending = _connecting[key];
    if (pending != null) {
      await pending;
      return _presence.value[key];
    }
    // At most one probe per contact every 30 s (protocol v1 §10).
    final last = _lastProbe[key];
    if (last != null && _now().difference(last) < _probeSpacing) {
      return _presence.value[key];
    }
    if (!discovery.isNetworkAvailable.value) return null;
    // Nobody to call yet: not a probe, so a peer announced a moment later is
    // probed at once instead of 30 s later.
    if (_endpointsOf(contact).endpoints.isEmpty) {
      _forgetPresence(contact);
      return null;
    }
    _lastProbe[key] = _now();
    final managed = await _outChannelTo(contact);
    if (managed == null) {
      // Without a channel the contact is not available (§10).
      _forgetPresence(contact);
      return null;
    }
    return _presence.value[key];
  }

  /// When each contact was last probed, by public key (base64).
  final _lastProbe = <String, DateTime>{};
  Timer? _presenceRounds;
  final _probeTimers = <Timer>{};
  bool _watching = false;
  bool _listVisible = false;

  @override
  void watchPresence(bool visible) {
    _listVisible = visible;
    _syncPresenceRounds(restart: true);
  }

  /// Protocol v1 §10: rounds only while the list is on screen, never in the
  /// background, and never in OFFLINE (spec §4). A newly discovered peer is
  /// probed without waiting.
  void _syncPresenceRounds({bool restart = false}) {
    final wanted =
        _listVisible && _running && receiveState.value != ReceiveState.offline;
    if (!restart && wanted == (_presenceRounds != null)) return;
    _presenceRounds?.cancel();
    _presenceRounds = null;
    for (final timer in _probeTimers) {
      timer.cancel();
    }
    _probeTimers.clear();
    if (_watching) {
      discovery.discoveredPeers.removeListener(_probeRound);
      _watching = false;
    }
    if (!wanted) return;
    discovery.discoveredPeers.addListener(_probeRound);
    _watching = true;
    _probeRound();
    _presenceRounds = Timer.periodic(_probeRoundEvery, (_) => _probeRound());
  }

  static bool _probeable(Contact? contact) =>
      contact != null &&
      contact.status == PairingStatus.paired &&
      !contact.policy.blocked;

  /// Probes every paired, unblocked contact, each after a random 0–5 s so
  /// the probes never leave in a burst (§10).
  void _probeRound() {
    for (final contact in contacts.contacts.value.where(_probeable)) {
      final delay = Duration(milliseconds: _random.nextInt(_probeJitterMs + 1));
      late final Timer timer;
      timer = Timer(delay, () {
        _probeTimers.remove(timer);
        // Blocked or deleted in the meantime: left alone.
        final current = contacts.find(contact.publicKey);
        if (_probeable(current)) unawaited(probe(current!));
      });
      _probeTimers.add(timer);
    }
  }

  void _forgetPresence(Contact contact) {
    if (_disposed) return;
    final key = base64.encode(contact.publicKey);
    if (!_presence.value.containsKey(key)) return;
    _presence.value = Map.unmodifiable({..._presence.value}..remove(key));
  }

  @override
  Future<void> stop() async {
    if (!_running) return;
    _running = false;

    discovery.isNetworkAvailable.removeListener(_onNetworkChanged);
    receiveState.removeListener(_onLocalPolicyChanged);
    contacts.contacts.removeListener(_onLocalPolicyChanged);
    // Before any await: dispose() lets the owner dispose discovery next.
    _syncPresenceRounds();
    await _unbind();

    final out = _outgoing;
    if (out != null) await stopTransmission();
    final incoming = _incoming;
    if (incoming != null) await _stopIncoming(incoming);

    for (final managed in [..._outChannels.values]) {
      managed.close();
    }
    _outChannels.clear();
    for (final managed in [..._liveIn]) {
      managed.close();
    }
    _inChannels.clear();
    _liveIn.clear();

    _unavailableTimer?.cancel();
    _unavailableTimer = null;
    if (!_disposed) {
      _sessionState.value = const SessionIdle();
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _deviceRecheckTimer?.cancel();
    unawaited(stop());
    unawaited(audioService.dispose());
    _sessionState.dispose();
    _presence.dispose();
  }
}

/// One outgoing transmission, from the press to its end (§8.1).
final class _Outgoing {
  _Outgoing(this.contact, this.sessionId);

  final Contact contact;
  final int sessionId;

  /// Null until the channel is up and `TX_REQUEST` is sent.
  _ManagedChannel? channel;
  var talking = false;
  var framesSent = 0;
  RawDatagramSocket? socket;
  MediaSender? sender;
  Timer? responseTimer;
  Timer? vivacityTimer;
  Timer? limitTimer;

  /// Completes on the receiver's answer or when the transmission ends.
  final answered = Completer<void>();

  void answer() {
    if (!answered.isCompleted) answered.complete();
  }

  void cancelTimers() {
    responseTimer?.cancel();
    vivacityTimer?.cancel();
    limitTimer?.cancel();
  }
}

/// One incoming transmission, from `TX_REQUEST` to its end (§8.2).
final class _Incoming {
  _Incoming({
    required this.channel,
    required this.contact,
    required this.sessionId,
    required this.device,
    required DateTime startedAt,
  }) : lastMediaAt = startedAt;

  final _ManagedChannel channel;
  final Contact contact;
  final int sessionId;

  /// Device conditions the request was decided with; later policy changes
  /// are judged against them (INV-003).
  final DeviceConditions device;

  var accepted = false;
  var notifyOnly = false;
  RawDatagramSocket? socket;
  StreamSubscription<RawSocketEvent>? socketSubscription;
  MediaReceiver? receiver;
  Timer? askTimer;
  Timer? reportTimer;
  Timer? limitTimer;
  var packets = 0;
  int? firstSeq;
  int? highestSeq;
  DateTime lastMediaAt;

  /// Frees speaker, socket and media key (ADR-0005).
  Future<void> release(AudioService audio) async {
    askTimer?.cancel();
    reportTimer?.cancel();
    limitTimer?.cancel();
    if (accepted && !notifyOnly) await audio.stopPlayback();
    receiver?.destroy();
    receiver = null;
    await socketSubscription?.cancel();
    socket?.close();
  }
}

typedef _Endpoint = ({InternetAddress address, int port});

final class _ManagedChannel {
  _ManagedChannel({
    required this.channel,
    required this.contact,
    required this.createdAt,
    required this.remoteAddress,
    required this.remotePort,
    this.mediaKey,
  });

  final SecureChannel channel;
  final Contact contact;
  final DateTime createdAt;
  final InternetAddress remoteAddress;
  final int remotePort;
  final SecretKey? mediaKey;

  /// Initiator side: closes the channel after 30 s of silence (§7.4).
  Timer? idleTimer;

  /// Responder side: closes the channel at 10 min of life (§7.4).
  Timer? lifeTimer;

  /// Initiator side: why it ended, when a CLOSE said so (ours or theirs).
  CloseReason? closeReason;

  /// Responder side: the initiator sent its first valid CONTROL (§7.3).
  var confirmed = false;

  /// Responder side: the last STATUS sent, to send it again only on change.
  StatusState? sentStatus;

  void close() {
    idleTimer?.cancel();
    lifeTimer?.cancel();
    channel.close();
    mediaKey?.destroy();
  }
}

/// In-memory test double for [SessionManager].
final class MemorySessionManager implements SessionManager {
  MemorySessionManager({
    SessionState initialState = const SessionIdle(),
    Map<String, StatusState> initialPresence = const {},
  }) : _sessionState = ValueNotifier<SessionState>(initialState),
       _presence = ValueNotifier<Map<String, StatusState>>(initialPresence);

  final ValueNotifier<SessionState> _sessionState;
  final ValueNotifier<Map<String, StatusState>> _presence;

  @override
  ValueListenable<SessionState> get sessionState => _sessionState;

  @override
  ValueListenable<Map<String, StatusState>> get presence => _presence;

  void setSessionState(SessionState state) => _sessionState.value = state;

  void setPresence(Map<String, StatusState> presence) =>
      _presence.value = Map.unmodifiable(presence);

  void setContactPresence(Uint8List publicKey, StatusState state) {
    final keyHex = base64.encode(publicKey);
    final updated = Map<String, StatusState>.from(_presence.value);
    updated[keyHex] = state;
    _presence.value = Map.unmodifiable(updated);
  }

  @override
  Future<Result<void>> startTransmission(Contact contact) async {
    _sessionState.value = SessionTalking(
      contact: contact,
      sessionId: 42,
      rxIndex: 1,
      mediaPort: 47110,
      remoteAddress: InternetAddress.loopbackIPv4,
    );
    return const Ok(null);
  }

  @override
  Future<void> stopTransmission() async {
    _sessionState.value = const SessionIdle();
  }

  @override
  Future<void> acceptIncoming(int sessionId) async {
    final state = _sessionState.value;
    if (state is SessionAsking) {
      _sessionState.value = SessionReceiving(
        contact: state.contact,
        sessionId: sessionId,
        notifyOnly: false,
      );
    }
  }

  @override
  Future<void> rejectIncoming(int sessionId) async {
    _sessionState.value = const SessionIdle();
  }

  @override
  Future<void> listenIncoming(int sessionId) async {
    final state = _sessionState.value;
    if (state is SessionReceiving && state.notifyOnly) {
      _sessionState.value = SessionReceiving(
        contact: state.contact,
        sessionId: sessionId,
        notifyOnly: false,
      );
    }
  }

  @override
  Future<StatusState?> probe(Contact contact) async {
    final keyHex = base64.encode(contact.publicKey);
    return _presence.value[keyHex];
  }

  /// Whether the app asked to watch presence (the list is on screen).
  var watchingPresence = false;

  @override
  void watchPresence(bool visible) => watchingPresence = visible;

  @override
  Future<void> start() async {}

  @override
  Future<void> stop() async {
    _sessionState.value = const SessionIdle();
  }

  @override
  void dispose() {
    _sessionState.dispose();
    _presence.dispose();
  }
}
