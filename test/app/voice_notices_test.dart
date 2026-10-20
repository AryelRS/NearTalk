// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/app/dependencies.dart';
import 'package:neartalk/core/contacts/contacts.dart';
import 'package:neartalk/core/platform/foreground_service.dart';
import 'package:neartalk/core/policy/policy.dart';
import 'package:neartalk/core/result.dart';
import 'package:neartalk/core/session/session.dart';
import 'package:neartalk/core/storage/secure_store.dart';
import 'package:neartalk/core/transport/discovery.dart';

import '../core/fake_keystore.dart';

/// VoiceNotices as AppDependencies wires it (TD-020, OQ-001, ADR-0014).
void main() {
  late Directory dir;
  late MemoryForegroundPlatform fg;
  late MemorySessionManager session;
  late AppDependencies deps;
  late Contact ana;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('neartalk_voice_notices');
    // Left behind by a previous process: cleared at start (ADR-0014).
    fg = MemoryForegroundPlatform()
      ..voiceNotice = const VoiceNotice(
        kind: VoiceNoticeKind.live,
        sessionId: 1,
        title: 'Old',
        text: '',
        publicText: '',
        actions: {},
      );
    session = MemorySessionManager();
    final opened = await AppDependencies.open(
      SecureStore(dir, FakeKeystore()),
      foregroundPlatform: fg,
      discovery: MemoryPeerDiscovery(),
      session: session,
    );
    deps = (opened as Ok<AppDependencies>).value;
    ana = Contact(
      publicKey: Uint8List(32)..[0] = 1,
      deviceId: Uint8List(16),
      alias: 'Ana',
      pairingHash: Uint8List(32),
      status: PairingStatus.paired,
      since: DateTime(2026),
    );
    await deps.contacts.save(ana);
  });

  tearDown(() async {
    deps.dispose();
    await dir.delete(recursive: true);
  });

  bool blocked() => deps.contacts.find(ana.publicKey)!.policy.blocked;

  test('a notice left by a previous process is cleared at start', () {
    expect(fg.voiceNotice, isNull);
  });

  group('a request that asks first (OQ-001)', () {
    test('notifies only while the app is not in front', () {
      session.setSessionState(SessionAsking(contact: ana, sessionId: 5));
      expect(fg.voiceNotice, isNull, reason: 'the in-app card is enough');

      deps.appVisible.value = false;
      final notice = fg.voiceNotice!;
      expect(notice.kind, VoiceNoticeKind.ask);
      expect(notice.sessionId, 5);
      expect(notice.title, contains('Ana'));
      expect(notice.publicText, 'Un contacto quiere hablar');
      expect(notice.actions.keys, [VoiceAction.listen, VoiceAction.reject]);

      deps.appVisible.value = true;
      expect(fg.voiceNotice, isNull);
    });

    test(
      'Escuchar accepts it; the notice turns into the playing one',
      () async {
        deps.appVisible.value = false;
        session.setSessionState(SessionAsking(contact: ana, sessionId: 5));

        fg.emitVoiceAction(VoiceAction.listen, 5);
        await pumpEventQueue();
        expect(session.sessionState.value, isA<SessionReceiving>());
        expect(fg.voiceNotice!.kind, VoiceNoticeKind.live);
        expect(
          fg.voiceNotice!.actions.keys,
          isNot(contains(VoiceAction.reject)),
        );
      },
    );

    test('Rechazar rejects it', () async {
      deps.appVisible.value = false;
      session.setSessionState(SessionAsking(contact: ana, sessionId: 5));

      fg.emitVoiceAction(VoiceAction.reject, 5);
      await pumpEventQueue();
      expect(session.sessionState.value, isA<SessionIdle>());
      expect(fg.voiceNotice, isNull);
    });

    test('a button of an older request does nothing', () async {
      deps.appVisible.value = false;
      session.setSessionState(SessionAsking(contact: ana, sessionId: 5));

      fg.emitVoiceAction(VoiceAction.listen, 4);
      fg.emitVoiceAction(VoiceAction.reject, 4);
      await pumpEventQueue();
      expect(session.sessionState.value, isA<SessionAsking>());
    });
  });

  group('a notify-only transmission (ADR-0014)', () {
    void receiveSilently() => session.setSessionState(
      SessionReceiving(contact: ana, sessionId: 6, notifyOnly: true),
    );

    test('shows a live notice that never names the contact publicly', () {
      receiveSilently();
      final notice = fg.voiceNotice!;
      expect(notice.kind, VoiceNoticeKind.live);
      expect(notice.title, contains('Ana'));
      expect(notice.publicText, isNot(contains('Ana')));
      expect(notice.actions.keys, [
        VoiceAction.listen,
        VoiceAction.doNotDisturb,
        VoiceAction.block,
      ]);

      session.setSessionState(const SessionIdle());
      expect(fg.voiceNotice, isNull, reason: 'no trace once it ends');
    });

    test('Escuchar plays it from then on', () async {
      receiveSilently();
      fg.emitVoiceAction(VoiceAction.listen, 6);
      await pumpEventQueue();
      final state = session.sessionState.value as SessionReceiving;
      expect(state.notifyOnly, isFalse);
      expect(fg.voiceNotice, isNull);
    });

    test('unlocking plays a contact allowed to sound, from then on', () async {
      await deps.contacts.updatePolicy(
        ana.publicKey,
        const ContactPolicy(liveVoice: LiveVoice.allow),
      );
      receiveSilently();
      expect(fg.voiceNotice!.text, contains('desbloquea'));

      fg.emitUnlock();
      await pumpEventQueue();
      final state = session.sessionState.value as SessionReceiving;
      expect(state.notifyOnly, isFalse);
    });

    test('unlocking never plays a contact that asks first', () async {
      receiveSilently();
      expect(fg.voiceNotice!.text, isNot(contains('desbloquea')));

      fg.emitUnlock();
      await pumpEventQueue();
      final state = session.sessionState.value as SessionReceiving;
      expect(state.notifyOnly, isTrue, reason: 'only Escuchar plays it');
    });

    test('No molestar switches the receive state', () async {
      receiveSilently();
      fg.emitVoiceAction(VoiceAction.doNotDisturb, 6);
      await pumpEventQueue();
      await deps.settings.update(); // waits for the queued write
      expect(deps.settings.receiveState.value, ReceiveState.doNotDisturb);
    });

    test('Bloquear blocks the contact the notice was about', () async {
      receiveSilently();
      fg.emitVoiceAction(VoiceAction.block, 6);
      await pumpEventQueue();
      await deps.contacts.update(ana.publicKey, (c) => c); // queued write
      expect(blocked(), isTrue);
    });

    test('a stale Bloquear never blocks whoever talks now', () async {
      receiveSilently();
      fg.emitVoiceAction(VoiceAction.block, 5);
      await pumpEventQueue();
      await deps.contacts.update(ana.publicKey, (c) => c);
      expect(blocked(), isFalse);
    });
  });

  test('a voice playing in the background can be cut from there', () async {
    session.setSessionState(
      SessionReceiving(contact: ana, sessionId: 7, notifyOnly: false),
    );
    expect(fg.voiceNotice, isNull, reason: 'the app shows it');

    deps.appVisible.value = false;
    final notice = fg.voiceNotice!;
    expect(notice.title, contains('Ana'));
    expect(notice.publicText, 'Un contacto está hablando');
    expect(notice.publicText, isNot(contains('Ana')));
    expect(notice.actions.keys, [VoiceAction.doNotDisturb, VoiceAction.block]);

    fg.emitVoiceAction(VoiceAction.block, 7);
    await pumpEventQueue();
    await deps.contacts.update(ana.publicKey, (c) => c);
    expect(blocked(), isTrue);
  });

  test('Escuchar turns the silent notice into the playing one', () async {
    deps.appVisible.value = false;
    session.setSessionState(
      SessionReceiving(contact: ana, sessionId: 6, notifyOnly: true),
    );
    final silent = fg.voiceNotice!;

    fg.emitVoiceAction(VoiceAction.listen, 6);
    await pumpEventQueue();
    final playing = fg.voiceNotice!;
    expect(playing.title, isNot(silent.title));
    expect(silent.publicText, 'Un contacto quiere hablar');
    expect(playing.publicText, 'Un contacto está hablando');
    expect(playing.actions.keys, isNot(contains(VoiceAction.listen)));
  });
}
