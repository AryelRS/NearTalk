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

  /// Returns true if [ephemeralKey] was already recorded within [ttl].
  /// Otherwise records it and returns false.
  bool checkAndRemember(Uint8List ephemeralKey) {
    _prune();
    final keyHex = base64.encode(ephemeralKey);
    if (_entries.containsKey(keyHex)) {
      return true;
    }
    if (_entries.length >= capacity) {
      _entries.remove(_entries.keys.first);
    }
    _entries[keyHex] = _now();
    return false;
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
}

/// Production implementation of [SessionManager] over TCP and Noise KK.
final class LanSessionManager implements SessionManager {
  LanSessionManager({
    required this.identity,
    required this.contacts,
    required this.discovery,
    required this.receiveState,
    AudioService? audioService,
    this.maxTransmissionDuration = const Duration(seconds: 60),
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
  final Duration maxTransmissionDuration;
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

  // Active outgoing channel if any
  _ManagedChannel? _activeOutChannel;

  // Active incoming channels by remote contact pubKey hex
  final _inChannels = <String, _ManagedChannel>{};

  // Timers for active transmission
  Timer? _maxDurationTimer;
  Timer? _vivacityTimer;
  Timer? _askingTimer;
  Timer? _rxReportTimer;

  // UDP Media resources (protocol v1 §6.3, ADR-0008, ADR-0015)
  RawDatagramSocket? _mediaSocket;
  StreamSubscription<RawSocketEvent>? _mediaSocketSub;
  MediaSender? _mediaSender;
  MediaReceiver? _mediaReceiver;
  var _framesSent = 0;
  var _rxPacketsReceived = 0;
  int? _rxFirstSeq;
  int? _rxHighestSeq;

  int? _activeSessionId;
  Contact? _activeContact;

  @override
  Future<void> start() async {
    if (_running) return;
    _running = true;

    if (discovery.isNetworkAvailable.value) {
      await _bind();
    }

    discovery.isNetworkAvailable.addListener(_onNetworkChanged);
  }

  void _onNetworkChanged() {
    if (!_running) return;
    if (discovery.isNetworkAvailable.value) {
      unawaited(_bind());
    } else {
      unawaited(_unbind());
    }
  }

  Future<void> _bind() async {
    if (_server != null) return;
    try {
      _server = await _bindServer(InternetAddress.anyIPv4, discovery.ownPort);
      _server?.listen(_handleIncomingConnection);
    } catch (_) {
      // Port in use or network down
    }
  }

  Future<void> _unbind() async {
    await _server?.close();
    _server = null;
    if (!_disposed) {
      _presence.value = const {};
    }
  }

  void _handleIncomingConnection(Socket socket) {
    unawaited(_serveIncoming(socket));
  }

  Future<void> _serveIncoming(Socket socket) async {
    final connection = FrameConnection(socket);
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

      // Replay check before DH (ADR-0006 C2)
      if (ephemeralMemory.checkAndRemember(ephemeralKey)) {
        await connection.closeSilently();
        return;
      }

      Contact? matchedContact;
      Handshake? matchedHandshake;

      // Noise KK: test all known contacts (protocol v1 §7.2)
      for (final candidate in contacts.contacts.value) {
        final handshake = Handshake.kk(
          initiator: false,
          prologue: sessionPrologue,
          localStatic: identity.privateKey,
          remoteStatic: candidate.publicKey,
        );
        try {
          handshake.readMessage(m1);
          matchedContact = candidate;
          matchedHandshake = handshake;
          break;
        } on CryptoFailure {
          handshake.abandon();
        }
      }

      if (matchedContact == null || matchedHandshake == null) {
        await connection.closeSilently();
        return;
      }

      final m2 = matchedHandshake.writeMessage();
      connection.send([protocolVersion, Kind.hsSession2, ...m2]);

      final result = matchedHandshake.finish();
      final keys = deriveChannelKeys(result, media: true);
      final channel = SecureChannel(
        connection,
        sendKey: keys.controlR2I,
        receiveKey: keys.controlI2R,
      );

      final initialStatus = Status(
        statusStateForContact(matchedContact, receiveState.value),
      );
      channel.send(initialStatus);

      final contactKeyHex = base64.encode(matchedContact.publicKey);
      final managed = _ManagedChannel(
        channel: channel,
        contact: matchedContact,
        createdAt: _now(),
        remoteAddress: socket.remoteAddress,
        remotePort: socket.remotePort,
        mediaKey: keys.mediaI2R,
      );

      _inChannels[contactKeyHex]?.close();
      _inChannels[contactKeyHex] = managed;

      // Listen for control frames from initiator
      await _runIncomingChannelLoop(managed);
    } catch (_) {
      connection.close();
    }
  }

  Future<void> _runIncomingChannelLoop(_ManagedChannel managed) async {
    final contact = managed.contact;
    final contactKeyHex = base64.encode(contact.publicKey);
    var authenticatedEndpoint = false;

    try {
      while (!managed.channel.isClosed) {
        final msg = await managed.channel.receive();
        if (msg == null) break;

        if (!authenticatedEndpoint) {
          authenticatedEndpoint = true;
          await contacts.updateEndpoint(
            contact.publicKey,
            address: managed.remoteAddress.address,
            port: managed.remotePort,
          );
          final updated = Map<String, StatusState>.from(_presence.value);
          updated[contactKeyHex] = StatusState.available;
          _presence.value = Map.unmodifiable(updated);
        }

        await _handleIncomingControlMessage(managed, msg);
      }
    } finally {
      managed.close();
      if (_inChannels[contactKeyHex] == managed) {
        _inChannels.remove(contactKeyHex);
      }
    }
  }

  Future<void> _handleIncomingControlMessage(
    _ManagedChannel managed,
    ControlMessage msg,
  ) async {
    switch (msg) {
      case TxRequest(:final sessionId):
        await _handleIncomingTxRequest(managed, sessionId);
      case TxEnd(:final sessionId, :final frameCount):
        if (_activeSessionId == sessionId) {
          audioService.endPlayback(frameCount);
          await _endIncomingTransmission();
        }
      case TxStop(:final sessionId):
        if (_activeSessionId == sessionId) {
          await _endIncomingTransmission();
        }
      case Buzz():
        // Handled silently or buzz event in F2
        break;
      case Unpair():
        await contacts.remove(managed.contact.publicKey);
        managed.close();
      case Close():
        managed.close();
      default:
        break;
    }
  }

  Future<void> _handleIncomingTxRequest(
    _ManagedChannel managed,
    int sessionId,
  ) async {
    // If already busy, reject (protocol v1 §8.2)
    if (_sessionState.value is! SessionIdle) {
      managed.channel.send(TxReject(sessionId));
      return;
    }

    final currentContact =
        contacts.find(managed.contact.publicKey) ?? managed.contact;

    final provider = _deviceConditionsProvider;
    final device = provider != null
        ? await provider()
        : const DeviceConditions();

    final decision = decideVoice(
      policy: currentContact.policy,
      state: receiveState.value,
      device: device,
    );

    switch (decision) {
      case AcceptVoice():
        await _startReceiving(managed, sessionId, notifyOnly: false);
      case NotifyOnly():
        if (!identityQuotas.allow(managed.contact.publicKey)) {
          managed.channel.send(TxReject(sessionId));
          return;
        }
        await _startReceiving(managed, sessionId, notifyOnly: true);
      case AskReceiver():
        if (!identityQuotas.allow(managed.contact.publicKey)) {
          managed.channel.send(TxReject(sessionId));
          return;
        }
        _activeSessionId = sessionId;
        _activeContact = managed.contact;
        _sessionState.value = SessionAsking(
          contact: managed.contact,
          sessionId: sessionId,
        );

        _askingTimer = Timer(const Duration(seconds: 10), () {
          if (_sessionState.value is SessionAsking) {
            managed.channel.send(TxReject(sessionId));
            _sessionState.value = const SessionIdle();
            _activeSessionId = null;
            _activeContact = null;
          }
        });
      case RejectVoice():
        managed.channel.send(TxReject(sessionId));
    }
  }

  Future<void> _startReceiving(
    _ManagedChannel managed,
    int sessionId, {
    required bool notifyOnly,
  }) async {
    final rxIndex = _nextRxIndex++;
    final mediaPort = discovery.ownPort > 0
        ? discovery.ownPort
        : (listeningPort ?? defaultControlPort);

    _rxPacketsReceived = 0;
    _rxFirstSeq = null;
    _rxHighestSeq = null;

    final mediaKey = managed.mediaKey;
    if (mediaKey != null) {
      final opener = MediaOpener(mediaKey.sub(0, mediaKey.length));
      _mediaReceiver = MediaReceiver(
        opener: opener,
        expectedRxIndex: rxIndex,
        expectedSessionId: sessionId,
        expectedS: 60,
        expectedFrameMs: 20,
        onViolationThresholdExceeded: () {
          managed.channel.send(TxStop(sessionId));
          unawaited(_endIncomingTransmission());
        },
      );
    }

    try {
      _mediaSocket = await _bindDatagramSocket(
        InternetAddress.anyIPv4,
        mediaPort,
      );
      _mediaSocketSub = _mediaSocket?.listen((event) {
        final sock = _mediaSocket;
        if (sock == null) return;
        for (Datagram? d; (d = sock.receive()) != null;) {
          final decoded = _mediaReceiver?.processDatagram(d!.data);
          if (decoded != null) {
            _rxPacketsReceived++;
            _rxFirstSeq ??= decoded.frameSeq;
            _rxHighestSeq =
                (_rxHighestSeq == null || decoded.frameSeq > _rxHighestSeq!)
                ? decoded.frameSeq
                : _rxHighestSeq;
            if (!notifyOnly && _sessionState.value is! SessionTalking) {
              audioService.pushPlaybackFrame(decoded.opus, decoded.frameSeq);
            }
          }
        }
      });
    } catch (_) {}

    if (!notifyOnly) {
      await audioService.startPlayback(frameMs: 20, fec: true);
    }

    managed.channel.send(
      TxAccept(sessionId: sessionId, rxIndex: rxIndex, mediaPort: mediaPort),
    );

    _activeSessionId = sessionId;
    _activeContact = managed.contact;
    _sessionState.value = SessionReceiving(
      contact: managed.contact,
      sessionId: sessionId,
      notifyOnly: notifyOnly,
    );

    // Send RxReport every 1 second (vivacity requirement §8.2)
    _rxReportTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_sessionState.value is SessionReceiving &&
          !managed.channel.isClosed) {
        final totalExpected = (_rxHighestSeq != null && _rxFirstSeq != null)
            ? _rxHighestSeq! - _rxFirstSeq! + 1
            : _rxPacketsReceived;
        final lost = (totalExpected - _rxPacketsReceived).clamp(
          0,
          totalExpected,
        );
        final permille = totalExpected > 0
            ? (lost * 1000 ~/ totalExpected).clamp(0, 1000)
            : 0;
        managed.channel.send(
          RxReport(sessionId: sessionId, lossPermille: permille),
        );
      }
    });
  }

  Future<void> _endIncomingTransmission() async {
    _rxReportTimer?.cancel();
    _rxReportTimer = null;
    _askingTimer?.cancel();
    _askingTimer = null;
    _activeSessionId = null;
    _activeContact = null;

    await audioService.stopPlayback();
    _mediaReceiver?.destroy();
    _mediaReceiver = null;
    await _mediaSocketSub?.cancel();
    _mediaSocketSub = null;
    _mediaSocket?.close();
    _mediaSocket = null;

    _sessionState.value = const SessionIdle();
  }

  @override
  Future<Result<void>> startTransmission(Contact contact) async {
    if (_sessionState.value is! SessionIdle) {
      return const Err(NetworkFailure());
    }

    final channelResult = await _getOrConnectOutChannel(contact);
    if (channelResult == null) {
      _sessionState.value = SessionUnavailable(
        contact: contact,
        reason: 'unreachable',
      );
      return const Err(NetworkFailure());
    }

    final managed = channelResult;
    final sessionId = _random.nextInt(0x7fffffff) + 1;
    _activeSessionId = sessionId;
    _activeContact = contact;

    _sessionState.value = SessionConnecting(
      contact: contact,
      sessionId: sessionId,
    );

    managed.channel.send(
      TxRequest(sessionId: sessionId, frameMs: 20, bitrateKbps: 24, fec: true),
    );

    final completer = Completer<void>();

    // 12-second response timeout (§8.1)
    final responseTimer = Timer(const Duration(seconds: 12), () {
      if (!completer.isCompleted) {
        managed.channel.send(
          TxEnd(
            sessionId: sessionId,
            frameCount: 0,
            reason: TxEndReason.cancelled,
          ),
        );
        _sessionState.value = SessionUnavailable(
          contact: contact,
          reason: 'timeout',
        );
        _activeSessionId = null;
        _activeContact = null;
        completer.complete();
      }
    });

    // Listen on outgoing channel for responses
    unawaited(
      _listenToOutgoingChannel(
        managed,
        sessionId,
        contact,
        responseTimer,
        completer,
      ),
    );

    await completer.future;

    if (_sessionState.value is SessionTalking) {
      return const Ok(null);
    } else {
      return const Err(NetworkFailure());
    }
  }

  Future<void> _listenToOutgoingChannel(
    _ManagedChannel managed,
    int sessionId,
    Contact contact,
    Timer responseTimer,
    Completer<void> completer,
  ) async {
    try {
      while (!managed.channel.isClosed) {
        final msg = await managed.channel.receive();
        if (msg == null) break;

        _resetVivacityTimer(managed, sessionId);

        switch (msg) {
          case TxAccept(
            sessionId: final incomingSessionId,
            :final rxIndex,
            :final mediaPort,
          ):
            if (incomingSessionId == sessionId &&
                _sessionState.value is SessionConnecting) {
              responseTimer.cancel();
              _sessionState.value = SessionTalking(
                contact: contact,
                sessionId: sessionId,
                rxIndex: rxIndex,
                mediaPort: mediaPort,
                remoteAddress: managed.remoteAddress,
              );

              _framesSent = 0;
              final mediaKey = managed.mediaKey;
              if (mediaKey != null) {
                final sealer = FrameSealer(mediaKey.sub(0, mediaKey.length));
                _mediaSender = MediaSender(
                  sealer: sealer,
                  rxIndex: rxIndex,
                  sessionId: sessionId,
                );
              }

              try {
                _mediaSocket = await _bindDatagramSocket(
                  InternetAddress.anyIPv4,
                  0,
                );
              } catch (_) {}

              await audioService.startCapture(
                bitrateKbps: 24,
                frameMs: 20,
                fec: true,
                onFrame: (frame, seq) {
                  if (_sessionState.value is SessionTalking &&
                      _mediaSocket != null &&
                      _mediaSender != null) {
                    _framesSent++;
                    final datagram = _mediaSender!.sealFrame(
                      frameSeq: seq,
                      opus: frame,
                    );
                    _mediaSocket!.send(
                      datagram,
                      managed.remoteAddress,
                      mediaPort,
                    );
                  }
                },
              );

              // Max duration limit timer (§8.1, ADR-0015)
              _maxDurationTimer = Timer(
                maxTransmissionDuration,
                stopTransmission,
              );

              if (!completer.isCompleted) completer.complete();
            }
          case RxReport(:final lossPermille):
            audioService.updatePacketLoss(lossPermille);
          case TxReject(sessionId: final incomingSessionId):
            if (incomingSessionId == sessionId) {
              responseTimer.cancel();
              _sessionState.value = SessionUnavailable(
                contact: contact,
                reason: 'rejected',
              );
              _activeSessionId = null;
              _activeContact = null;
              if (!completer.isCompleted) completer.complete();
            }
          case TxStop(sessionId: final incomingSessionId):
            if (incomingSessionId == sessionId) {
              _sessionState.value = const SessionIdle();
              _activeSessionId = null;
              _activeContact = null;
            }
          case Status(:final state):
            final keyHex = base64.encode(contact.publicKey);
            final updated = Map<String, StatusState>.from(_presence.value);
            updated[keyHex] = state;
            _presence.value = Map.unmodifiable(updated);
          case Close():
            managed.close();
            if (_sessionState.value is SessionTalking ||
                _sessionState.value is SessionConnecting) {
              _sessionState.value = SessionUnavailable(
                contact: contact,
                reason: 'closed',
              );
              _activeSessionId = null;
              _activeContact = null;
              if (!completer.isCompleted) completer.complete();
            }
          default:
            break;
        }
      }
    } finally {
      if (!completer.isCompleted) completer.complete();
    }
  }

  void _resetVivacityTimer(_ManagedChannel managed, int sessionId) {
    if (_sessionState.value is! SessionTalking) return;
    _vivacityTimer?.cancel();
    // 3 seconds without CONTROL messages from receiver terminates transmission (§8.1)
    _vivacityTimer = Timer(const Duration(seconds: 3), () {
      if (_sessionState.value is SessionTalking) {
        managed.channel.send(
          TxEnd(sessionId: sessionId, frameCount: 0, reason: TxEndReason.error),
        );
        _sessionState.value = SessionUnavailable(
          contact: _activeContact,
          reason: 'no_control',
        );
        _activeSessionId = null;
        _activeContact = null;
      }
    });
  }

  @override
  Future<void> stopTransmission() async {
    final state = _sessionState.value;
    final sessionId = _activeSessionId;
    final managed = _activeOutChannel;

    _maxDurationTimer?.cancel();
    _maxDurationTimer = null;
    _vivacityTimer?.cancel();
    _vivacityTimer = null;

    await audioService.stopCapture();
    _mediaSender?.destroy();
    _mediaSender = null;
    await _mediaSocketSub?.cancel();
    _mediaSocketSub = null;
    _mediaSocket?.close();
    _mediaSocket = null;

    if (sessionId != null && managed != null && !managed.channel.isClosed) {
      if (state is SessionTalking) {
        managed.channel.send(
          TxEnd(
            sessionId: sessionId,
            frameCount: _framesSent,
            reason: TxEndReason.released,
          ),
        );
      } else if (state is SessionConnecting) {
        managed.channel.send(
          TxEnd(
            sessionId: sessionId,
            frameCount: 0,
            reason: TxEndReason.cancelled,
          ),
        );
      }
    }

    _activeSessionId = null;
    _activeContact = null;
    _sessionState.value = const SessionIdle();
  }

  @override
  Future<void> acceptIncoming(int sessionId) async {
    if (_sessionState.value is! SessionAsking) return;
    final contact = _activeContact;
    if (contact == null) return;

    _askingTimer?.cancel();
    _askingTimer = null;

    final contactKeyHex = base64.encode(contact.publicKey);
    final managed = _inChannels[contactKeyHex];
    if (managed == null || managed.channel.isClosed) {
      _sessionState.value = const SessionIdle();
      return;
    }

    await _startReceiving(managed, sessionId, notifyOnly: false);
  }

  @override
  Future<void> rejectIncoming(int sessionId) async {
    if (_sessionState.value is! SessionAsking) return;
    final contact = _activeContact;
    if (contact == null) return;

    _askingTimer?.cancel();
    _askingTimer = null;

    final contactKeyHex = base64.encode(contact.publicKey);
    final managed = _inChannels[contactKeyHex];
    if (managed != null && !managed.channel.isClosed) {
      managed.channel.send(TxReject(sessionId));
    }

    _activeSessionId = null;
    _activeContact = null;
    _sessionState.value = const SessionIdle();
  }

  Future<_ManagedChannel?> _getOrConnectOutChannel(Contact contact) async {
    final existing = _activeOutChannel;
    if (existing != null &&
        !existing.channel.isClosed &&
        existing.contact.publicKey == contact.publicKey &&
        _now().difference(existing.createdAt) < const Duration(minutes: 9)) {
      return existing;
    }

    existing?.close();

    final endpoints = <({InternetAddress address, int port})>[];
    if (contact.lastAddress != null && contact.lastPort != null) {
      try {
        endpoints.add((
          address: InternetAddress(contact.lastAddress!),
          port: contact.lastPort!,
        ));
      } catch (_) {}
    }

    for (final peer in discovery.discoveredPeers.value) {
      endpoints.add((address: peer.address, port: peer.port));
    }

    for (final ep in endpoints) {
      final ch = await _tryConnectEndpoint(contact, ep.address, ep.port);
      if (ch != null) {
        _activeOutChannel = ch;
        return ch;
      }
    }

    return null;
  }

  Future<_ManagedChannel?> _tryConnectEndpoint(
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
      final result = handshake.finish();
      final keys = deriveChannelKeys(result, media: true);

      final channel = SecureChannel(
        connection,
        sendKey: keys.controlI2R,
        receiveKey: keys.controlR2I,
      );

      final firstMsg = await channel.receive();
      if (firstMsg is Status) {
        final keyHex = base64.encode(contact.publicKey);
        final updated = Map<String, StatusState>.from(_presence.value);
        updated[keyHex] = firstMsg.state;
        _presence.value = Map.unmodifiable(updated);
      }

      await contacts.updateEndpoint(
        contact.publicKey,
        address: address.address,
        port: port,
      );

      return _ManagedChannel(
        channel: channel,
        contact: contact,
        createdAt: _now(),
        remoteAddress: address,
        remotePort: port,
        mediaKey: keys.mediaI2R,
      );
    } catch (_) {
      handshake.abandon();
      connection.close();
      return null;
    }
  }

  @override
  Future<StatusState?> probe(Contact contact) async {
    final ch = await _getOrConnectOutChannel(contact);
    if (ch == null) return null;
    final keyHex = base64.encode(contact.publicKey);
    return _presence.value[keyHex];
  }

  @override
  Future<void> stop() async {
    if (!_running) return;
    _running = false;

    discovery.isNetworkAvailable.removeListener(_onNetworkChanged);
    await _unbind();

    _activeOutChannel?.close();
    _activeOutChannel = null;

    for (final inCh in _inChannels.values) {
      inCh.close();
    }
    _inChannels.clear();

    _maxDurationTimer?.cancel();
    _vivacityTimer?.cancel();
    _askingTimer?.cancel();
    _rxReportTimer?.cancel();

    _mediaSender?.destroy();
    _mediaSender = null;
    _mediaReceiver?.destroy();
    _mediaReceiver = null;
    await _mediaSocketSub?.cancel();
    _mediaSocketSub = null;
    _mediaSocket?.close();
    _mediaSocket = null;
    await audioService.stopCapture();
    await audioService.stopPlayback();

    _activeSessionId = null;
    _activeContact = null;
    if (!_disposed) {
      _sessionState.value = const SessionIdle();
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    unawaited(stop());
    unawaited(audioService.dispose());
    _sessionState.dispose();
    _presence.dispose();
  }
}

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

  void close() {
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
  Future<StatusState?> probe(Contact contact) async {
    final keyHex = base64.encode(contact.publicKey);
    return _presence.value[keyHex];
  }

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
