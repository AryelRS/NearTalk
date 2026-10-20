// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:neartalk/app/theme/app_theme.dart';
import 'package:neartalk/core/audio/audio_service.dart';
import 'package:neartalk/core/contacts/contacts.dart';
import 'package:neartalk/core/platform/device.dart';
import 'package:neartalk/core/platform/keystore.dart';
import 'package:neartalk/core/policy/policy.dart';
import 'package:neartalk/core/protocol/control.dart';
import 'package:neartalk/core/session/session.dart';
import 'package:neartalk/features/home/ui/home_screen.dart';
import 'package:neartalk/l10n/gen/app_localizations.dart';
import 'package:neartalk/shared/widgets/voice_level_visualizer.dart';

/// Run with `flutter run --profile --no-resident -t FILE -d DEVICE`.
/// Uses real microphone capture, discards every encoded payload immediately.
/// Fixture session only: no LAN, pairing, playback or real contacts are opened.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('TD-028 real microphone and isolated HomeScreen profile', (
    tester,
  ) async {
    final report = <String, Object?>{
      'scope': 'fixture_home_ui_and_real_microphone_only_not_lan',
      'status': 'FAIL',
      'memory_cpu_repaint_boundaries': 'not_measured',
      'human_voice_or_silence_conditions': 'uncontrolled_ambient_baseline',
    };
    final directory = await AndroidKeystore.storageDirectory();
    final output = File('${directory.path}/voice_feedback_profile_result.json');
    Future<void> writePhase(String phase) async {
      report['phase'] = phase;
      await output.writeAsString(
        const JsonEncoder.withIndent('  ').convert(report),
      );
    }

    final audio = PlatformAudioService();
    final contact = Contact(
      publicKey: Uint8List(32)..[0] = 1,
      deviceId: Uint8List(16),
      alias: 'Profile fixture',
      pairingHash: Uint8List(32),
      status: PairingStatus.paired,
      since: DateTime(2026),
    );
    final contacts = ValueNotifier([contact]);
    final reception = ValueNotifier(ReceiveState.available);
    final session = ValueNotifier<SessionState>(const SessionIdle());
    final presence = ValueNotifier({
      base64.encode(contact.publicKey): StatusState.available,
    });
    final samples = <double>[];
    final idleFrames = <FrameTiming>[];
    final activeFrames = <FrameTiming>[];
    List<FrameTiming>? destination;
    void timings(List<FrameTiming> frames) => destination?.addAll(frames);
    StreamSubscription<double>? observer;
    var payloadCount = 0;
    final captureClock = Stopwatch();
    try {
      report['status'] = 'RUNNING';
      await writePhase('permission_check');
      if (!await Device.hasRecordAudioPermission()) {
        report['status'] = 'SKIP';
        report['reason'] = 'microphone_permission_not_granted';
        return;
      }
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: HomeScreen(
            contacts: contacts,
            receiveState: reception,
            presence: presence,
            sessionState: session,
            captureLevels: audio.captureLevels,
            onPair: () {},
            onRename: (_, _) async => true,
            onSetReceiveState: (_) async => true,
            onToggleFavorite: (_) async => true,
            onToggleBlocked: (_) async => true,
            onUpdatePolicy: (_, _) async => true,
            onDeleteContact: (_) async => true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      SchedulerBinding.instance.addTimingsCallback(timings);
      await writePhase('idle_10s');
      destination = idleFrames;
      await Future<void>.delayed(const Duration(seconds: 10));
      destination = null;
      report['idle_10s'] = _frameSummary(idleFrames);

      observer = audio.captureLevels.listen(samples.add);
      session.value = SessionTalking(
        contact: contact,
        sessionId: 1,
        rxIndex: 1,
        mediaPort: 47110,
        remoteAddress: InternetAddress.loopbackIPv4,
      );
      await tester.pump();
      expect(find.byType(VoiceLevelVisualizer), findsNWidgets(2));
      await writePhase('active_15s');
      captureClock.start();
      await audio.startCapture(
        bitrateKbps: 24,
        frameMs: 20,
        fec: true,
        onFrame: (_, _) => payloadCount++,
      );
      expect(audio.isCapturing, isTrue);
      destination = activeFrames;
      await Future<void>.delayed(const Duration(seconds: 15));
      // Engine delivers FrameTiming in batches; drain while still active.
      await Future<void>.delayed(const Duration(milliseconds: 200));
      captureClock.stop();
      destination = null;
      expect(
        activeFrames,
        isNotEmpty,
        reason: 'A successful profile must contain real engine frame timings.',
      );
      report['active'] = _frameSummary(activeFrames);
      final finite = samples.where((value) => value.isFinite).toList()..sort();
      report['levels'] = {
        'count': samples.length,
        'nonfinite': samples.length - finite.length,
        'min': finite.isEmpty ? null : finite.first,
        'max': finite.isEmpty ? null : finite.last,
        'mean': finite.isEmpty
            ? null
            : finite.reduce((a, b) => a + b) / finite.length,
        'duration_ms': captureClock.elapsedMilliseconds,
        'rate_hz': samples.length * 1000 / captureClock.elapsedMilliseconds,
        'discarded_payload_count': payloadCount,
      };
      expect(samples, isNotEmpty);
      // One sample may fall on the first window boundary.
      expect(
        samples.length,
        lessThanOrEqualTo((captureClock.elapsedMilliseconds / 40).ceil() + 1),
      );
      expect(finite.length, samples.length);
      expect(finite.every((value) => value >= 0 && value <= 1), isTrue);
      expect(payloadCount, greaterThan(0));
      await audio.stopCapture();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      report['last_level_after_stop'] = samples.last;
      expect(samples.last, 0);
      session.value = const SessionIdle();
      await tester.pumpAndSettle();
      expect(find.byType(VoiceLevelVisualizer), findsNothing);
      report['status'] = 'PASS';
    } catch (error) {
      report['status'] = 'FAIL';
      report['failure_type'] = error.runtimeType.toString();
      rethrow;
    } finally {
      destination = null;
      SchedulerBinding.instance.removeTimingsCallback(timings);
      await audio.stopCapture();
      await observer?.cancel();
      await audio.dispose();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      report['capturing_after_cleanup'] = audio.isCapturing;
      report['playing_after_cleanup'] = audio.isPlaying;
      contacts.dispose();
      reception.dispose();
      session.dispose();
      presence.dispose();
      await writePhase('finished');
      binding.reportData = report;
    }
  });
}

Map<String, Object?> _frameSummary(List<FrameTiming> frames) {
  final build =
      frames.map((f) => f.buildDuration.inMicroseconds / 1000).toList()..sort();
  final raster =
      frames.map((f) => f.rasterDuration.inMicroseconds / 1000).toList()
        ..sort();
  double? p90(List<double> values) =>
      values.isEmpty ? null : values[((values.length - 1) * .9).ceil()];
  return {
    'count': frames.length,
    'build_p90_ms': p90(build),
    'raster_p90_ms': p90(raster),
    'build_max_ms': build.isEmpty ? null : build.last,
    'raster_max_ms': raster.isEmpty ? null : raster.last,
    'frames_over_16ms': frames
        .where(
          (f) =>
              f.buildDuration.inMicroseconds > 16000 ||
              f.rasterDuration.inMicroseconds > 16000,
        )
        .length,
    'frames_over_32ms': frames
        .where(
          (f) =>
              f.buildDuration.inMicroseconds > 32000 ||
              f.rasterDuration.inMicroseconds > 32000,
        )
        .length,
    'budget_reference': '60hz; compare measured display refresh separately',
  };
}
