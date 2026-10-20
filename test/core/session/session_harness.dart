// SPDX-License-Identifier: GPL-3.0-or-later
// Real LanSessionManagers talking over loopback sockets, for session tests.

import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/core/audio/audio_service.dart';
import 'package:neartalk/core/contacts/contacts.dart';
import 'package:neartalk/core/crypto/channel.dart';
import 'package:neartalk/core/crypto/noise.dart';
import 'package:neartalk/core/identity/identity.dart';
import 'package:neartalk/core/policy/policy.dart';
import 'package:neartalk/core/protocol/wire.dart';
import 'package:neartalk/core/result.dart';
import 'package:neartalk/core/session/session.dart';
import 'package:neartalk/core/storage/secure_store.dart';
import 'package:neartalk/core/transport/discovery.dart';
import 'package:neartalk/core/transport/frame_connection.dart';

import '../fake_keystore.dart';

/// One installation: identity, contacts, receive state, audio and its
/// session manager listening on an ephemeral loopback port.
final class Peer {
  Peer._(this.dir, this.keystore, this.identity, this.contacts, this.audio);

  final Directory dir;

  /// Set `broken` to make every write of this peer fail.
  final FakeKeystore keystore;
  final Identity identity;
  final ContactsRepository contacts;
  final MemoryAudioService audio;
  final discovery = MemoryPeerDiscovery(ownPort: 0);
  final receiveState = ValueNotifier(ReceiveState.available);

  /// What the device reports when a request arrives (screen lock, DND).
  DeviceConditions device = const DeviceConditions();

  /// Outgoing TCP connections this peer opened.
  var connections = 0;

  late final LanSessionManager manager;

  /// A peer with its own store; [syntheticCapture] makes its microphone
  /// produce Opus-shaped frames while talking.
  static Future<Peer> create({
    bool syntheticCapture = false,
    Duration maxTransmissionDuration = const Duration(seconds: 60),
    Duration askTimeout = const Duration(seconds: 10),
    Duration channelIdle = const Duration(seconds: 30),
    Duration responderIdle = const Duration(seconds: 40),
    Duration deviceRecheck = const Duration(seconds: 5),
    DateTime Function()? now,
    Random? random,
  }) async {
    final dir = await Directory.systemTemp.createTemp('neartalk_session');
    final keystore = FakeKeystore();
    final store = SecureStore(dir, keystore);
    final identity =
        (await IdentityRepository(store).loadOrCreate() as Ok<Identity>).value;
    final contacts = ContactsRepository(store);
    await contacts.load();
    final peer = Peer._(
      dir,
      keystore,
      identity,
      contacts,
      MemoryAudioService(syntheticCapture: syntheticCapture),
    );
    peer.manager = LanSessionManager(
      identity: identity,
      contacts: contacts,
      discovery: peer.discovery,
      receiveState: peer.receiveState,
      audioService: peer.audio,
      maxTransmissionDuration: maxTransmissionDuration,
      askTimeout: askTimeout,
      channelIdle: channelIdle,
      responderIdle: responderIdle,
      deviceRecheck: deviceRecheck,
      now: now,
      random: random,
      unavailableFeedback: const Duration(milliseconds: 200),
      deviceConditionsProvider: () async => peer.device,
      bindServer: (address, port) => ServerSocket.bind(address, 0),
      connectSocket: (address, port, {timeout}) {
        peer.connections++;
        return Socket.connect(address, port, timeout: timeout);
      },
    );
    await peer.manager.start();
    return peer;
  }

  SessionState get state => manager.sessionState.value;

  /// Adds [other] as a paired contact, with the [policy] this peer applies
  /// to it, reachable at its loopback listener.
  Future<void> pair(
    Peer other, {
    ContactPolicy policy = const ContactPolicy(),
  }) async {
    await contacts.save(
      Contact(
        publicKey: other.identity.publicKey,
        deviceId: other.identity.deviceId,
        alias: 'peer',
        pairingHash: Uint8List(32),
        status: PairingStatus.paired,
        since: DateTime.now(),
        policy: policy,
        lastAddress: InternetAddress.loopbackIPv4.address,
        lastPort: other.manager.listeningPort,
      ),
    );
  }

  Contact contactOf(Peer other) => contacts.find(other.identity.publicKey)!;

  /// Opens a session channel to [other] by hand, as this peer, without the
  /// manager: lets a test misbehave like a crashed or hostile sender.
  Future<SecureChannel> rawChannelTo(Peer other) async {
    // ignore: close_sinks, owned by the FrameConnection
    final socket = await Socket.connect(
      InternetAddress.loopbackIPv4,
      other.manager.listeningPort!,
    );
    final connection = FrameConnection(socket);
    final handshake = Handshake.kk(
      initiator: true,
      prologue: sessionPrologue,
      localStatic: identity.privateKey,
      remoteStatic: other.identity.publicKey,
    );
    connection.send([
      protocolVersion,
      Kind.hsSession1,
      ...handshake.writeMessage(),
    ]);
    final reply = await connection.next(const Duration(seconds: 2));
    handshake.readMessage(reply!.sublist(2));
    final keys = deriveChannelKeys(handshake.finish(), media: true);
    keys.mediaI2R?.destroy();
    return SecureChannel(
      connection,
      sendKey: keys.controlI2R,
      receiveKey: keys.controlR2I,
    );
  }

  Future<void> dispose() async {
    await manager.stop();
    manager.dispose();
    discovery.dispose();
    receiveState.dispose();
    identity.privateKey.destroy();
    try {
      await dir.delete(recursive: true);
    } on FileSystemException {
      // A late atomic rename on Windows; the OS cleans its temp folder.
    }
  }
}

/// Waits until [condition] holds, polling real time, or fails with [reason].
Future<void> eventually(
  bool Function() condition, {
  String? reason,
  Duration timeout = const Duration(seconds: 3),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('timed out waiting${reason == null ? '' : ': $reason'}');
    }
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}
