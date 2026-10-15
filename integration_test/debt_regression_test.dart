// SPDX-License-Identifier: GPL-3.0-or-later
// Use flutter run --no-resident so the real app's data is kept (§7.4).
// Run create, force-stop, then verify; toggle notifications between runs.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:neartalk/core/contacts/contacts.dart';
import 'package:neartalk/core/platform/device.dart';
import 'package:neartalk/core/platform/keystore.dart';
import 'package:neartalk/core/policy/policy.dart';
import 'package:neartalk/core/result.dart';
import 'package:neartalk/core/storage/secure_store.dart';

const _phase = String.fromEnvironment('DEBT_PHASE', defaultValue: 'create');
const _canNotify = bool.fromEnvironment(
  'EXPECT_NOTIFICATIONS',
  defaultValue: true,
);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('TD-021 persistence and TD-022 native capability ($_phase)', (
    tester,
  ) async {
    final root = await AndroidKeystore.storageDirectory();
    final report = File('${root.path}/debt_regression_result.txt');
    try {
      final dir = Directory('${root.path}/debt_regression');
      final contacts = ContactsRepository(
        SecureStore(dir, const AndroidKeystore()),
      );
      expect(await contacts.load(), isA<Ok<void>>());
      final key = Uint8List(32)..fillRange(0, 32, 7);
      if (_phase == 'create') {
        expect(
          await contacts.save(
            Contact(
              publicKey: key,
              deviceId: Uint8List(16),
              alias: 'test',
              pairingHash: Uint8List(32),
              status: PairingStatus.paired,
              since: DateTime.utc(2026, 1, 1),
              awaitingAck: true,
              policy: const ContactPolicy(blocked: true),
              lastAddress: '192.168.1.2',
              lastPort: 47121,
            ),
          ),
          isA<Ok<void>>(),
        );
        expect(await contacts.markUnpaired(key), isA<Ok<void>>());
      } else {
        expect(_phase, 'verify');
      }
      final kept = contacts.find(key)!;
      expect(kept.status, PairingStatus.unpaired);
      expect(kept.policy.blocked, isTrue);
      expect(kept.lastAddress, isNull);
      expect(kept.lastPort, isNull);
      expect(kept.awaitingAck, isFalse);
      final capability = await Device.canNotifyVoice();
      expect(capability, _canNotify);
      expect(
        decideVoice(
          policy: const ContactPolicy(),
          state: ReceiveState.available,
          device: DeviceConditions(
            screenLocked: true,
            canNotifyVoice: capability,
          ),
        ),
        _canNotify ? isA<NotifyOnly>() : isA<RejectVoice>(),
      );
      if (_phase == 'verify') await dir.delete(recursive: true);
      await report.writeAsString('PASS $_phase canNotifyVoice=$capability');
    } catch (_) {
      await report.writeAsString('FAIL $_phase');
      rethrow;
    }
  });
}
