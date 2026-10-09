// SPDX-License-Identifier: GPL-3.0-or-later
// F1.2 on a device: the real Android Keystore wraps the identity, which
// survives new store instances (what a process restart sees) and fails closed
// when tampered with. Run: flutter test integration_test/identity_test.dart
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:neartalk/core/identity/identity.dart';
import 'package:neartalk/core/platform/keystore.dart';
import 'package:neartalk/core/result.dart';
import 'package:neartalk/core/storage/secure_store.dart';
import 'package:neartalk/main.dart' as app;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('identity in the Keystore-wrapped store', (tester) async {
    app.main(); // registers the Keystore channel through MainActivity
    await tester.pumpAndSettle();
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
  });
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
