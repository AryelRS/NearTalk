// SPDX-License-Identifier: GPL-3.0-or-later
// F1.2 on a device: the real Android Keystore wraps the identity, which
// survives new store instances and fails closed when tampered with.
//   flutter test integration_test/identity_test.dart
// A real process restart takes two runs with `adb shell am force-stop` (or a
// reboot) in between, through `flutter run`, because `flutter test`
// uninstalls the app and its Keystore key afterwards (docs/testing.md §7.4):
//   flutter run --no-resident -t integration_test/identity_test.dart --dart-define=RESTART_PHASE=create
//   flutter run --no-resident -t integration_test/identity_test.dart --dart-define=RESTART_PHASE=verify
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:neartalk/core/identity/identity.dart';
import 'package:neartalk/core/platform/keystore.dart';
import 'package:neartalk/core/result.dart';
import 'package:neartalk/core/storage/secure_store.dart';

const _phase = String.fromEnvironment('RESTART_PHASE');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('identity survives a process restart ($_phase)', (tester) async {
    final root = await AndroidKeystore.storageDirectory();
    final dir = Directory('${root.path}/restart_check');
    final expected = File('${dir.path}/expected_public_key');
    final result = await IdentityRepository(
      SecureStore(dir, const AndroidKeystore()),
    ).loadOrCreate();
    final identity = (result as Ok<Identity>).value;
    if (_phase == 'create') {
      expect(expected.existsSync(), isFalse, reason: 'start from a clean dir');
      expected.writeAsBytesSync(identity.publicKey); // public: fine in clear
    } else {
      expect(identity.publicKey, expected.readAsBytesSync());
      dir.deleteSync(recursive: true);
    }
  }, skip: _phase.isEmpty);

  testWidgets('identity in the Keystore-wrapped store', (tester) async {
    // MainActivity registers the Keystore channel on the engine; no UI needed.
    final root = await AndroidKeystore.storageDirectory();
    expect(root.path, endsWith('no_backup'));
    // A separate directory, so a real identity on the device is untouched.
    final dir = Directory('${root.path}/integration_test');
    if (dir.existsSync()) dir.deleteSync(recursive: true);
    IdentityRepository repository() =>
        IdentityRepository(SecureStore(dir, const AndroidKeystore()));

    final first = (await repository().loadOrCreate() as Ok<Identity>).value;
    final again = (await repository().loadOrCreate() as Ok<Identity>).value;
    expect(again.publicKey, first.publicKey);
    expect(again.deviceId, first.deviceId);

    final file = File('${dir.path}/identity.bin');
    final blob = file.readAsBytesSync();
    final privateKey = first.privateKey.copyBytes();
    expect(_contains(blob, privateKey), isFalse, reason: 'wrapped on disk');

    file.writeAsBytesSync(Uint8List.fromList(blob)..[20] ^= 1);
    expect(await repository().loadOrCreate(), isA<Err<Identity>>());

    // A wrapped document does not open under another name.
    File('${dir.path}/contacts.bin').writeAsBytesSync(blob);
    final swapped = await SecureStore(
      dir,
      const AndroidKeystore(),
    ).read('contacts');
    expect(swapped, isA<Err<Uint8List?>>());

    dir.deleteSync(recursive: true);
  }, skip: _phase.isNotEmpty);
}

bool _contains(List<int> haystack, List<int> needle) {
  for (var i = 0; i + needle.length <= haystack.length; i++) {
    var j = 0;
    while (j < needle.length && haystack[i + j] == needle[j]) {
      j++;
    }
    if (j == needle.length) return true;
  }
  return false;
}
