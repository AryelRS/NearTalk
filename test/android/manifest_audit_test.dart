// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Manifest Security and Exported Components Audit (TD-013, T-09, T-35)', () {
    late String manifestContent;

    setUpAll(() {
      final manifestFile = File('android/app/src/main/AndroidManifest.xml');
      expect(
        manifestFile.existsSync(),
        isTrue,
        reason: 'AndroidManifest.xml not found',
      );
      manifestContent = manifestFile.readAsStringSync();
    });

    test('Application level security flags are correctly configured', () {
      expect(
        manifestContent.contains('android:allowBackup="false"'),
        isTrue,
        reason:
            'android:allowBackup must be false to prevent adb backup leaks (T-08, ADR-0016)',
      );
      expect(
        manifestContent.contains('android:allowAudioPlaybackCapture="false"'),
        isTrue,
        reason:
            'android:allowAudioPlaybackCapture must be false to prevent audio snooping (T-35)',
      );
      expect(
        manifestContent.contains('android:name=".NearTalkApplication"'),
        isTrue,
        reason:
            'NearTalkApplication must be registered for process-wide engine cache (F1.8)',
      );
    });

    test(
      'Only MainActivity is exported; services and receivers are strictly non-exported',
      () {
        // 1. MainActivity exported = true
        final mainActivityExportedMatch = RegExp(
          r'<activity[^>]*android:name="\.MainActivity"[^>]*android:exported="true"',
          dotAll: true,
        ).hasMatch(manifestContent);
        expect(mainActivityExportedMatch, isTrue);

        // 2. ForegroundService exported = false
        final foregroundServiceExportedMatch = RegExp(
          r'<service[^>]*android:name="\.ForegroundService"[^>]*android:exported="false"',
          dotAll: true,
        ).hasMatch(manifestContent);
        expect(foregroundServiceExportedMatch, isTrue);

        // ForegroundService mediaPlayback type
        expect(
          manifestContent.contains(
            'android:foregroundServiceType="mediaPlayback"',
          ),
          isTrue,
        );

        // 3. NotificationActionReceiver exported = false
        final receiverExportedMatch = RegExp(
          r'<receiver[^>]*android:name="\.NotificationActionReceiver"[^>]*android:exported="false"',
          dotAll: true,
        ).hasMatch(manifestContent);
        expect(receiverExportedMatch, isTrue);

        // 4. Assert NO other component has exported="true"
        final otherExportedComponents = RegExp(
          r'<(service|receiver|provider)[^>]*android:exported="true"',
          dotAll: true,
        ).allMatches(manifestContent);
        expect(
          otherExportedComponents.isEmpty,
          isTrue,
          reason:
              'Found unexpected exported components in AndroidManifest.xml (T-09)',
        );
      },
    );

    test('Strict permission whitelist is enforced', () {
      final allowedPermissions = {
        'android.permission.INTERNET',
        'android.permission.CAMERA',
        'android.permission.RECORD_AUDIO',
        'android.permission.FOREGROUND_SERVICE',
        'android.permission.FOREGROUND_SERVICE_MEDIA_PLAYBACK',
        'android.permission.POST_NOTIFICATIONS',
        'android.permission.WAKE_LOCK',
      };

      // Extract all <uses-permission ... android:name="X" /> without tools:node="remove"
      final permissionRegex = RegExp(
        r'<uses-permission\s+([^>]*?)android:name="([^"]+)"([^>]*?)/>',
      );

      final matches = permissionRegex.allMatches(manifestContent);
      final activePermissions = <String>{};

      for (final match in matches) {
        final fullTag = match.group(0)!;
        final name = match.group(2)!;
        if (!fullTag.contains('tools:node="remove"')) {
          activePermissions.add(name);
        }
      }

      // Assert only allowed permissions are present
      for (final perm in activePermissions) {
        expect(
          allowedPermissions.contains(perm),
          isTrue,
          reason: 'Permission $perm is not in the allowed security whitelist',
        );
      }

      // Assert required permissions are indeed present
      expect(activePermissions, containsAll(allowedPermissions));
    });

    test(
      'Dangerous unneeded permissions and 3rd party providers are explicitly removed',
      () {
        expect(
          manifestContent.contains(
            'android:name="android.permission.WRITE_EXTERNAL_STORAGE" tools:node="remove"',
          ),
          isTrue,
        );
        expect(
          manifestContent.contains(
            'android:name="android.permission.READ_EXTERNAL_STORAGE" tools:node="remove"',
          ),
          isTrue,
        );
        expect(
          manifestContent.contains(
            'android:name="io.flutter.plugins.imagepicker.ImagePickerFileProvider"',
          ),
          isTrue,
        );
        expect(
          manifestContent.contains(
            'android:name="com.google.android.gms.metadata.ModuleDependencies"',
          ),
          isTrue,
        );
      },
    );
  });
}
