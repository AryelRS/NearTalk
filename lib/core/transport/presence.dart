// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:neartalk/core/contacts/contacts.dart';
import 'package:neartalk/core/crypto/channel.dart';
import 'package:neartalk/core/crypto/noise.dart';
import 'package:neartalk/core/crypto/sodium.dart';
import 'package:neartalk/core/identity/identity.dart';
import 'package:neartalk/core/policy/policy.dart';
import 'package:neartalk/core/protocol/control.dart';
import 'package:neartalk/core/protocol/wire.dart';
import 'package:neartalk/core/transport/discovery.dart';
import 'package:neartalk/core/transport/frame_connection.dart';

/// Maps local receive state and contact permissions to protocol STATUS state
/// (protocol v1 §9.1, DP-015).
StatusState statusStateForContact(Contact contact, ReceiveState receiveState) {
  if (contact.policy.blocked) return StatusState.unavailable; // DP-015
  if (contact.status == PairingStatus.pending) return StatusState.unavailable;
  switch (receiveState) {
    case ReceiveState.available:
      return StatusState.available;
    case ReceiveState.favoritesOnly:
      return contact.policy.favorite
          ? StatusState.available
          : StatusState.unavailable;
    case ReceiveState.doNotDisturb:
      return StatusState.doNotDisturb;
    case ReceiveState.offline:
      return StatusState.unavailable;
  }
}

/// Abstract interface for contact presence management and private resolution (OQ-004, FR-002).
abstract interface class PresenceManager {
  /// Presence status by contact public key (base64). Null means offline or unreachable.
  ValueListenable<Map<String, StatusState>> get presence;

  /// Probes the presence of [contact] on the local network (protocol v1 §10).
  Future<StatusState?> probe(Contact contact);

  /// Starts the presence listener and probes reachable contacts.
  Future<void> start();

  /// Stops probing and closes the incoming listener.
  Future<void> stop();

  void dispose();
}

/// Production implementation of presence probing and responding over TCP (ADR-0007, OQ-004).
final class LanPresenceManager implements PresenceManager {
  LanPresenceManager({
    required this.identity,
    required this.contacts,
    required this.discovery,
    required this.receiveState,
    Future<ServerSocket> Function(int port)? bindServer,
    Future<Socket> Function(InternetAddress host, int port, Duration timeout)?
    connectSocket,
  }) : _bindServer =
           bindServer ??
           ((port) => ServerSocket.bind(InternetAddress.anyIPv4, port)),
       _connectSocket =
           connectSocket ??
           ((host, port, timeout) =>
               Socket.connect(host, port, timeout: timeout));

  final Identity identity;
  final ContactsRepository contacts;
  final PeerDiscovery discovery;
  final ValueListenable<ReceiveState> receiveState;

  final Future<ServerSocket> Function(int port) _bindServer;
  final Future<Socket> Function(
    InternetAddress host,
    int port,
    Duration timeout,
  )
  _connectSocket;

  final _presence = ValueNotifier<Map<String, StatusState>>(const {});
  ServerSocket? _server;
  bool _running = false;
  bool _disposed = false;
  VoidCallback? _discoveryListener;
  VoidCallback? _receiveStateListener;

  @override
  ValueListenable<Map<String, StatusState>> get presence => _presence;

  @visibleForTesting
  int? get listeningPort => _server?.port;

  @override
  Future<void> start() async {
    if (_running) return;
    _running = true;

    await _syncServer();

    void onDiscoveryChanged() {
      if (!_running) return;
      _probeAllContacts();
    }

    _discoveryListener = onDiscoveryChanged;
    discovery.discoveredPeers.addListener(onDiscoveryChanged);
    discovery.isNetworkAvailable.addListener(onDiscoveryChanged);

    void onReceiveStateChanged() {
      if (!_running) return;
      _syncServer();
    }

    _receiveStateListener = onReceiveStateChanged;
    receiveState.addListener(onReceiveStateChanged);

    await _probeAllContacts();
  }

  Future<void> _syncServer() async {
    final shouldListen =
        _running &&
        discovery.isNetworkAvailable.value &&
        receiveState.value != ReceiveState.offline;

    if (!shouldListen) {
      if (_server != null) {
        await _server?.close();
        _server = null;
      }
      if (!_disposed) {
        _presence.value = const {};
      }
      return;
    }

    if (_server == null) {
      try {
        _server = await _bindServer(discovery.ownPort);
      } on SocketException {
        // Fallback to ephemeral port if preferred is taken
        _server = await _bindServer(0);
      }
      _server?.listen(_handleIncomingConnection);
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
      Contact? matchedContact;
      Handshake? matchedHandshake;

      // Noise KK: test all known contacts to find who is calling (OQ-004, protocol v1 §7.2).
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
        // Stranger or invalid authentication: close silently at fixed time.
        await connection.closeSilently();
        return;
      }

      final m2 = matchedHandshake.writeMessage();
      connection.send([protocolVersion, Kind.hsSession2, ...m2]);

      final result = matchedHandshake.finish();
      final keys = deriveChannelKeys(result, media: false);
      final channel = SecureChannel(
        connection,
        sendKey: keys.controlR2I,
        receiveKey: keys.controlI2R,
      );

      final status = Status(
        statusStateForContact(matchedContact, receiveState.value),
      );
      channel.send(status);

      // Await initiator's first message to authenticate incoming address (§7.2).
      final firstMsg = await channel.receive();
      if (firstMsg != null) {
        // Learn remote endpoint
        unawaited(
          contacts.updateEndpoint(
            matchedContact.publicKey,
            address: socket.remoteAddress.address,
            port: socket.remotePort,
          ),
        );

        final keyHex = base64.encode(matchedContact.publicKey);
        final updated = Map<String, StatusState>.from(_presence.value);
        updated[keyHex] = StatusState.available;
        _presence.value = Map.unmodifiable(updated);
      }

      channel.close();
    } catch (_) {
      connection.close();
    }
  }

  Future<void> _probeAllContacts() async {
    for (final contact in contacts.contacts.value) {
      if (contact.status == PairingStatus.paired) {
        unawaited(probe(contact));
      }
    }
  }

  /// Probes under way, by contact public key (base64).
  final _probes = <String, Future<StatusState?>>{};

  /// One probe per contact at a time: a late failure of a second, concurrent
  /// probe would otherwise erase the presence the first one just found.
  @override
  Future<StatusState?> probe(Contact contact) {
    final key = base64.encode(contact.publicKey);
    // A block body: returning the removed future would make whenComplete
    // wait for itself.
    return _probes[key] ??= _probe(contact).whenComplete(() {
      _probes.remove(key);
    });
  }

  Future<StatusState?> _probe(Contact contact) async {
    if (!_running || !discovery.isNetworkAvailable.value) return null;

    final endpoints = <({InternetAddress address, int port})>[];

    // 1. Last known address (ADR-0007, R-020)
    if (contact.lastAddress != null && contact.lastPort != null) {
      final addr = InternetAddress.tryParse(contact.lastAddress!);
      if (addr != null) {
        endpoints.add((address: addr, port: contact.lastPort!));
      }
    }

    // 2. Discovered peers in local subnet
    for (final peer in discovery.discoveredPeers.value) {
      final already = endpoints.any(
        (e) => e.address == peer.address && e.port == peer.port,
      );
      if (!already) {
        endpoints.add((address: peer.address, port: peer.port));
      }
    }

    for (final ep in endpoints) {
      final status = await _probeEndpoint(contact, ep.address, ep.port);
      if (status != null) {
        final keyHex = base64.encode(contact.publicKey);
        final updated = Map<String, StatusState>.from(_presence.value);
        updated[keyHex] = status;
        _presence.value = Map.unmodifiable(updated);

        await contacts.updateEndpoint(
          contact.publicKey,
          address: ep.address.address,
          port: ep.port,
        );
        return status;
      }
    }

    // Not reachable
    final keyHex = base64.encode(contact.publicKey);
    if (_presence.value.containsKey(keyHex)) {
      final updated = Map<String, StatusState>.from(_presence.value);
      updated.remove(keyHex);
      _presence.value = Map.unmodifiable(updated);
    }
    return null;
  }

  Future<StatusState?> _probeEndpoint(
    Contact contact,
    InternetAddress address,
    int port,
  ) async {
    // ignore: close_sinks, closed via connection.close() or socket.destroy()
    Socket? socket;
    try {
      socket = await _connectSocket(
        address,
        port,
        const Duration(milliseconds: 1500),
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
        return null;
      }

      handshake.readMessage(frame2.sublist(2));
      final result = handshake.finish();
      final keys = deriveChannelKeys(result, media: false);
      final channel = SecureChannel(
        connection,
        sendKey: keys.controlI2R,
        receiveKey: keys.controlR2I,
      );

      final msg = await channel.receive();
      if (msg is Status) {
        channel.send(const Close(CloseReason.done));
        return msg.state;
      }
      return null;
    } catch (_) {
      handshake.abandon();
      return null;
    } finally {
      connection.close();
      socket.destroy();
    }
  }

  @override
  Future<void> stop() async {
    if (!_running) return;
    _running = false;

    if (_discoveryListener != null) {
      discovery.discoveredPeers.removeListener(_discoveryListener!);
      discovery.isNetworkAvailable.removeListener(_discoveryListener!);
      _discoveryListener = null;
    }

    if (_receiveStateListener != null) {
      receiveState.removeListener(_receiveStateListener!);
      _receiveStateListener = null;
    }

    await _server?.close();
    _server = null;
    if (!_disposed) {
      _presence.value = const {};
    }
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(stop());
    _presence.dispose();
  }
}

/// In-memory presence manager double for tests.
final class MemoryPresenceManager implements PresenceManager {
  final _presence = ValueNotifier<Map<String, StatusState>>(const {});

  @override
  ValueListenable<Map<String, StatusState>> get presence => _presence;

  void setContactPresence(Uint8List publicKey, StatusState? state) {
    final keyHex = base64.encode(publicKey);
    final updated = Map<String, StatusState>.from(_presence.value);
    if (state == null) {
      updated.remove(keyHex);
    } else {
      updated[keyHex] = state;
    }
    _presence.value = Map.unmodifiable(updated);
  }

  @override
  Future<StatusState?> probe(Contact contact) async {
    final keyHex = base64.encode(contact.publicKey);
    return _presence.value[keyHex];
  }

  @override
  Future<void> start() async {}

  @override
  Future<void> stop() async {}

  @override
  void dispose() {
    _presence.dispose();
  }
}
