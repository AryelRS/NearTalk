// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:neartalk/core/policy/policy.dart';
import 'package:neartalk/core/protocol/control.dart';
import 'package:neartalk/core/result.dart';
import 'package:neartalk/core/storage/secure_store.dart';

/// `pending` until both sides committed the pairing (protocol v1 §4.5).
enum PairingStatus { pending, paired, unpaired }

/// A contact is a static public key verified by SAS (protocol v1 §4.1).
@immutable
final class Contact {
  const Contact({
    required this.publicKey,
    required this.deviceId,
    required this.alias,
    required this.pairingHash,
    required this.status,
    required this.since,
    this.awaitingAck = false,
    this.policy = const ContactPolicy(),
    this.lastAddress,
    this.lastPort,
  });

  /// The index: device_id and alias never identify a contact.
  final Uint8List publicKey;
  final Uint8List deviceId;

  /// Local name, initialized from the peer's sanitized display name (OQ-010).
  final String alias;

  /// `h` of the pairing, kept to recognize a repeated `PAIR_COMMIT` (§4.5).
  final Uint8List pairingHash;
  final PairingStatus status;

  /// When the pairing was persisted; a `pending` one expires after 7 days.
  final DateTime since;

  /// The `ack_h` mark: our `PAIR_COMMIT` still waits for its ACK (§4.5).
  final bool awaitingAck;
  final ContactPolicy policy;

  /// Last known IPv4 address on the LAN (ADR-0007, protocol v1 §7.2, R-020).
  final String? lastAddress;

  /// Last known TCP control port on the LAN.
  final int? lastPort;

  Contact copyWith({
    Uint8List? deviceId,
    String? alias,
    Uint8List? pairingHash,
    PairingStatus? status,
    DateTime? since,
    bool? awaitingAck,
    ContactPolicy? policy,
    String? lastAddress,
    int? lastPort,
    bool clearEndpoint = false,
  }) => Contact(
    publicKey: publicKey,
    deviceId: deviceId ?? this.deviceId,
    alias: alias ?? this.alias,
    pairingHash: pairingHash ?? this.pairingHash,
    status: status ?? this.status,
    since: since ?? this.since,
    awaitingAck: awaitingAck ?? this.awaitingAck,
    policy: policy ?? this.policy,
    lastAddress: clearEndpoint ? null : (lastAddress ?? this.lastAddress),
    lastPort: clearEndpoint ? null : (lastPort ?? this.lastPort),
  );

  Map<String, Object?> _toJson() => {
    'publicKey': base64.encode(publicKey),
    'deviceId': base64.encode(deviceId),
    'alias': alias,
    'pairingHash': base64.encode(pairingHash),
    'status': status.name,
    'since': since.toUtc().toIso8601String(),
    'awaitingAck': awaitingAck,
    if (lastAddress != null) 'lastAddress': lastAddress,
    if (lastPort != null) 'lastPort': lastPort,
    'policy': {
      'liveVoice': policy.liveVoice.name,
      'lockedScreen': policy.lockedScreen.name,
      'buzz': policy.buzz.name,
      'outputRoute': policy.outputRoute.name,
      'favorite': policy.favorite,
      'blocked': policy.blocked,
    },
  };

  static Contact _fromJson(Map<String, dynamic> j) {
    final p = j['policy'] as Map<String, dynamic>;
    return Contact(
      publicKey: base64.decode(j['publicKey'] as String),
      deviceId: base64.decode(j['deviceId'] as String),
      alias: j['alias'] as String,
      pairingHash: base64.decode(j['pairingHash'] as String),
      status: PairingStatus.values.byName(j['status'] as String),
      since: DateTime.parse(j['since'] as String),
      awaitingAck: j['awaitingAck'] as bool,
      lastAddress: j['lastAddress'] as String?,
      lastPort: j['lastPort'] as int?,
      policy: ContactPolicy(
        liveVoice: LiveVoice.values.byName(p['liveVoice'] as String),
        lockedScreen: LockedScreenOutput.values.byName(
          p['lockedScreen'] as String,
        ),
        buzz: BuzzPermission.values.byName(p['buzz'] as String),
        outputRoute: OutputRoute.values.byName(p['outputRoute'] as String),
        favorite: p['favorite'] as bool,
        blocked: p['blocked'] as bool,
      ),
    );
  }
}

/// The contacts document (`architecture.md` §8). [load] once; afterwards
/// [contacts] is the current list and every change is persisted.
final class ContactsRepository {
  ContactsRepository(
    this._store, {
    DateTime Function()? now,
    this.revocationRetries = const [
      Duration(seconds: 2),
      Duration(seconds: 10),
      Duration(minutes: 1),
      Duration(minutes: 5),
    ],
  }) : _now = now ?? DateTime.now;

  final SecureStore _store;
  final DateTime Function() _now;

  /// When to try again to save a revocation that failed to save (TD-026).
  final List<Duration> revocationRetries;
  final _contacts = ValueNotifier<List<Contact>>(const []);

  static const _document = 'contacts';
  static const _schemaVersion = 1;

  /// At most this many `pending` pairings at once (§4.5).
  static const maxPending = 8;
  static const pendingLifetime = Duration(days: 7);

  ValueListenable<List<Contact>> get contacts => _contacts;

  int get pendingCount =>
      _contacts.value.where((c) => c.status == PairingStatus.pending).length;

  /// Reads the document and drops `pending` pairings older than 7 days.
  /// What is on disk replaces memory, so pending retries stop.
  Future<Result<void>> load() async {
    _stopRetrying();
    switch (await _store.readJson(_document, schemaVersion: _schemaVersion)) {
      case Err(:final failure):
        return Err(failure);
      case Ok(value: null):
        _contacts.value = const [];
        return const Ok(null);
      case Ok(value: final doc?):
        final List<Contact> all;
        try {
          all = [
            for (final c in doc['contacts'] as List)
              Contact._fromJson(c as Map<String, dynamic>),
          ];
        } on Object {
          return const Err(StorageFailure(permanent: true)); // untrusted
        }
        final now = _now();
        final kept = all
            .where(
              (c) =>
                  c.status != PairingStatus.pending ||
                  now.difference(c.since) < pendingLifetime,
            )
            .toList();
        _contacts.value = List.unmodifiable(kept);
        return kept.length == all.length
            ? const Ok(null)
            : _persist(_contacts.value);
    }
  }

  Contact? find(Uint8List publicKey) {
    for (final c in _contacts.value) {
      if (listEquals(c.publicKey, publicKey)) return c;
    }
    return null;
  }

  /// Adds [contact] or replaces the one with the same public key.
  Future<Result<void>> save(Contact contact) =>
      put(contact.publicKey, (_) => contact);

  /// Replaces the contact with [publicKey], in place, by what [build] makes
  /// of its current value (null if absent); a null result removes it or
  /// adds nothing. Built from the current value, so a block or a revocation
  /// applied meanwhile is never lost (TD-026, T-38).
  Future<Result<void>> put(
    Uint8List publicKey,
    Contact? Function(Contact? current) build,
  ) => _mutate((list) {
    final i = list.indexWhere((c) => listEquals(c.publicKey, publicKey));
    final next = build(i < 0 ? null : list[i]);
    return [
      for (final (j, c) in list.indexed)
        if (j != i) c else ?next,
      if (i < 0) ?next,
    ];
  });

  /// Changes the contact with [publicKey] from its current value, so a stale
  /// copy never overwrites a newer change. Ok if it does not exist.
  Future<Result<void>> update(
    Uint8List publicKey,
    Contact Function(Contact current) change,
  ) => put(publicKey, (c) => c == null ? null : change(c));

  /// A local name for the contact; sanitized, and never sent to the peer.
  Future<Result<void>> rename(Uint8List publicKey, String alias) =>
      update(publicKey, (c) => c.copyWith(alias: sanitizeName(alias)));

  /// Sets whether the contact is blocked (spec §5). Takes precedence over all
  /// other permissions. Immediate and local.
  Future<Result<void>> setBlocked(Uint8List publicKey, bool blocked) => update(
    publicKey,
    (c) => c.copyWith(policy: c.policy.copyWith(blocked: blocked)),
  );

  /// Sets whether the contact is marked as favorite (spec §4).
  Future<Result<void>> setFavorite(Uint8List publicKey, bool favorite) =>
      update(
        publicKey,
        (c) => c.copyWith(policy: c.policy.copyWith(favorite: favorite)),
      );

  /// Sets only the pair of listening permissions chosen explicitly in DP-018.
  /// Re-read inside the mutation queue so a newer block or favorite survives.
  Future<Result<void>> setAlwaysListen(
    Uint8List publicKey,
    bool alwaysListen,
  ) async {
    var eligible = false;
    final result = await update(publicKey, (current) {
      if (current.status != PairingStatus.paired) return current;
      eligible = true;
      return current.copyWith(
        policy: current.policy.copyWith(
          liveVoice: alwaysListen ? LiveVoice.allow : LiveVoice.askOrBlock,
          lockedScreen: alwaysListen
              ? LockedScreenOutput.speaker
              : LockedScreenOutput.notifyOnly,
        ),
      );
    });
    if (result is Err<void>) return result;
    return eligible
        ? const Ok(null)
        : const Err(UnexpectedFailure('contact_unavailable'));
  }

  /// Updates the per-contact policy (spec §5).
  Future<Result<void>> updatePolicy(
    Uint8List publicKey,
    ContactPolicy policy,
  ) => update(publicKey, (c) => c.copyWith(policy: policy));

  /// Records the last known endpoint for [publicKey] (ADR-0007, protocol v1 §7.2, R-020).
  Future<Result<void>> updateEndpoint(
    Uint8List publicKey, {
    required String address,
    required int port,
  }) => update(
    publicKey,
    (c) => c.status == PairingStatus.unpaired
        ? c
        : c.copyWith(lastAddress: address, lastPort: port),
  );

  /// An authenticated remote revocation preserves local policy, especially
  /// blocking, until the receiver explicitly deletes the contact (§9.1).
  ///
  /// It fails closed (TD-024, R-022): if saving fails, the revocation is
  /// still applied in memory, so it closes the channels and authorizes
  /// nothing; the error is returned, never reported as saved, and the next
  /// write that succeeds carries it to disk. The one exception to T-38.
  Future<Result<void>> markUnpaired(Uint8List publicKey) => _mutate(
    (list) => [
      for (final c in list)
        listEquals(c.publicKey, publicKey)
            ? c.copyWith(
                status: PairingStatus.unpaired,
                awaitingAck: false,
                clearEndpoint: true,
              )
            : c,
    ],
    failClosed: true,
  );

  /// Clears the last known endpoint (e.g. upon unpair, OQ-013).
  Future<Result<void>> clearEndpoint(Uint8List publicKey) =>
      update(publicKey, (c) => c.copyWith(clearEndpoint: true));

  Future<Result<void>> remove(Uint8List publicKey) =>
      put(publicKey, (_) => null);

  var _queue = Future<void>.value();

  /// Applies [change] after the previous one finished, persists the result
  /// and publishes it only if that succeeded: what the lists shows is on
  /// disk (T-38), unless [failClosed] says a revocation applies regardless.
  Future<Result<void>> _mutate(
    List<Contact> Function(List<Contact> current) change, {
    bool failClosed = false,
  }) {
    final result = _queue.then((_) async {
      final next = List<Contact>.unmodifiable(change(_contacts.value));
      final saved = await _persist(next);
      if (saved is Ok || failClosed) _contacts.value = next;
      if (saved is Ok) _retry?.cancel(); // it carried any unsaved revocation
      if (saved is Err && failClosed) _retryUnsaved(0);
      return saved;
    });
    _queue = result.then((_) {}, onError: (_) {});
    return result;
  }

  Timer? _retry;

  /// Saves what is shown again until it works, so a revocation that only
  /// lives in memory is not lost on restart if nothing else is written
  /// (TD-026, R-022). Any successful write also carries it.
  void _retryUnsaved(int attempt) {
    _retry?.cancel();
    // A newer failure or success meanwhile owns the retries from then on.
    final generation = ++_retryGeneration;
    if (attempt >= revocationRetries.length) return;
    _retry = Timer(revocationRetries[attempt], () async {
      final saved = await _mutate((list) => list);
      if (saved is Err && generation == _retryGeneration) {
        _retryUnsaved(attempt + 1);
      }
    });
  }

  var _retryGeneration = 0;

  /// Stops retrying; the app is going away.
  void dispose() => _stopRetrying();

  void _stopRetrying() {
    _retry?.cancel();
    _retryGeneration++;
  }

  Future<Result<void>> _persist(List<Contact> contacts) => _store.writeJson(
    _document,
    schemaVersion: _schemaVersion,
    document: {
      'contacts': [for (final c in contacts) c._toJson()],
    },
  );
}
