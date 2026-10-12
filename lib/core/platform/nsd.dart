// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/services.dart';

/// Events emitted by Android's NsdManager via [NsdPlatform.events].
sealed class NsdEvent {
  const NsdEvent();
}

final class NsdRegistered extends NsdEvent {
  const NsdRegistered(this.name);
  final String name;

  @override
  String toString() => 'NsdRegistered($name)';
}

final class NsdUnregistered extends NsdEvent {
  const NsdUnregistered();

  @override
  String toString() => 'NsdUnregistered()';
}

final class NsdDiscoveryStarted extends NsdEvent {
  const NsdDiscoveryStarted();

  @override
  String toString() => 'NsdDiscoveryStarted()';
}

final class NsdDiscoveryStopped extends NsdEvent {
  const NsdDiscoveryStopped();

  @override
  String toString() => 'NsdDiscoveryStopped()';
}

final class NsdServiceFound extends NsdEvent {
  const NsdServiceFound(this.name);
  final String name;

  @override
  String toString() => 'NsdServiceFound($name)';
}

final class NsdServiceLost extends NsdEvent {
  const NsdServiceLost(this.name);
  final String name;

  @override
  String toString() => 'NsdServiceLost($name)';
}

final class NsdServiceResolved extends NsdEvent {
  const NsdServiceResolved({
    required this.name,
    required this.host,
    required this.port,
    this.txt = const [],
  });

  final String name;
  final String host;
  final int port;
  final List<String> txt;

  @override
  String toString() => 'NsdServiceResolved($name, $host:$port)';
}

final class NsdError extends NsdEvent {
  const NsdError({required this.where, required this.code, this.name});

  final String where;
  final int code;
  final String? name;

  @override
  String toString() => 'NsdError($where, code=$code, name=$name)';
}

/// Abstract platform edge for Network Service Discovery (ADR-0007).
abstract interface class NsdPlatform {
  Future<void> register(String name, int port);
  Future<void> unregister();
  Future<void> startDiscovery();
  Future<void> stopDiscovery();
  Stream<NsdEvent> get events;
}

/// Production implementation backed by platform channels.
final class MethodChannelNsdPlatform implements NsdPlatform {
  MethodChannelNsdPlatform({
    MethodChannel? methodChannel,
    EventChannel? eventChannel,
  }) : _methodChannel =
           methodChannel ?? const MethodChannel('org.neartalk/nsd'),
       _eventChannel =
           eventChannel ?? const EventChannel('org.neartalk/nsd/events');

  final MethodChannel _methodChannel;
  final EventChannel _eventChannel;
  Stream<NsdEvent>? _events;

  @override
  Future<void> register(String name, int port) =>
      _methodChannel.invokeMethod('register', {'name': name, 'port': port});

  @override
  Future<void> unregister() => _methodChannel.invokeMethod('unregister');

  @override
  Future<void> startDiscovery() =>
      _methodChannel.invokeMethod('startDiscovery');

  @override
  Future<void> stopDiscovery() => _methodChannel.invokeMethod('stopDiscovery');

  @override
  Stream<NsdEvent> get events => _events ??= _eventChannel
      .receiveBroadcastStream()
      .where((event) => event is Map)
      .map((event) => _parseEvent(event as Map<Object?, Object?>));

  static NsdEvent _parseEvent(Map<Object?, Object?> map) {
    final type = map['type'] as String?;
    switch (type) {
      case 'registered':
        return NsdRegistered(map['name'] as String);
      case 'unregistered':
        return const NsdUnregistered();
      case 'discoveryStarted':
        return const NsdDiscoveryStarted();
      case 'discoveryStopped':
        return const NsdDiscoveryStopped();
      case 'found':
        return NsdServiceFound(map['name'] as String);
      case 'lost':
        return NsdServiceLost(map['name'] as String);
      case 'resolved':
        final txtRaw = map['txt'];
        final txt = txtRaw is List ? txtRaw.cast<String>() : const <String>[];
        return NsdServiceResolved(
          name: map['name'] as String,
          host: map['host'] as String,
          port: map['port'] as int,
          txt: txt,
        );
      case 'error':
        return NsdError(
          where: map['where'] as String? ?? 'unknown',
          code: map['code'] as int? ?? -1,
          name: map['name'] as String?,
        );
      default:
        return NsdError(where: 'unknown', code: -1, name: type);
    }
  }
}
