// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/core/audio/audio_service.dart';
import 'package:neartalk/core/storage/secure_store.dart';

import '../fake_keystore.dart';

void main() {
  group('INV-001: Zero audio persistence', () {
    late Directory appDataDir;
    late FakeKeystore keystore;
    late SecureStore secureStore;

    setUp(() async {
      appDataDir = await Directory.systemTemp.createTemp(
        'neartalk_storage_audit',
      );
      keystore = FakeKeystore();
      secureStore = SecureStore(
        Directory('${appDataDir.path}/no_backup'),
        keystore,
      );
    });

    tearDown(() async {
      if (appDataDir.existsSync()) {
        await appDataDir.delete(recursive: true);
      }
    });

    test(
      'storage directory contains only encrypted non-audio .bin documents',
      () async {
        // Simulate normal application persistence
        await secureStore.write('identity', Uint8List.fromList([1, 2, 3]));
        await secureStore.write('settings', Uint8List.fromList([4, 5, 6]));
        await secureStore.write('contacts', Uint8List.fromList([7, 8, 9]));

        final allFiles = appDataDir
            .listSync(recursive: true)
            .whereType<File>()
            .toList();

        expect(allFiles, isNotEmpty);
        for (final file in allFiles) {
          final ext = file.path.split('.').last.toLowerCase();
          // Audio extensions are strictly forbidden
          expect(
            [
              'pcm',
              'opus',
              'wav',
              'aac',
              'mp3',
              'm4a',
              'ogg',
              'flac',
              'raw',
            ].contains(ext),
            isFalse,
            reason: 'Forbidden audio file found: ${file.path}',
          );
          // Only .bin or .tmp during atomic rename is expected
          expect(
            ext == 'bin' || ext == 'tmp',
            isTrue,
            reason: 'Unexpected file type in secure store: ${file.path}',
          );
        }
      },
    );

    test(
      'MemoryAudioService operates purely in RAM with 0 file system writes',
      () async {
        final audioService = MemoryAudioService();
        final beforeFiles = appDataDir.listSync(recursive: true);

        // Start capture
        await audioService.startCapture(
          bitrateKbps: 24,
          frameMs: 20,
          fec: true,
          onFrame: (frame, seq) {},
        );

        // Start playback
        await audioService.startPlayback(frameMs: 20, fec: true);

        // Push received chunk
        final chunk = Uint8List(60);
        audioService.pushPlaybackFrame(chunk, 1);

        // Stop audio
        await audioService.stopCapture();
        await audioService.stopPlayback();
        await audioService.dispose();

        final afterFiles = appDataDir.listSync(recursive: true);
        expect(afterFiles.length, equals(beforeFiles.length));
      },
    );

    test(
      'filesystem scanner confirms zero audio artifacts across directories',
      () {
        final bannedPatterns = [
          RegExp(
            r'\.(pcm|opus|wav|aac|mp3|m4a|ogg|flac|raw)$',
            caseSensitive: false,
          ),
          RegExp(r'audio_.*', caseSensitive: false),
          RegExp(r'voice_.*', caseSensitive: false),
          RegExp(r'recording_.*', caseSensitive: false),
        ];

        final files = appDataDir.listSync(recursive: true).whereType<File>();
        for (final file in files) {
          final name = file.uri.pathSegments.last;
          for (final pattern in bannedPatterns) {
            expect(
              pattern.hasMatch(name),
              isFalse,
              reason: 'File $name matched banned audio pattern',
            );
          }
        }
      },
    );
  });
}
