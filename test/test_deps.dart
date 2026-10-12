// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/app/dependencies.dart';
import 'package:neartalk/core/result.dart';
import 'package:neartalk/core/storage/secure_store.dart';

import 'package:neartalk/core/transport/discovery.dart';
import 'package:neartalk/core/transport/presence.dart';

import 'core/fake_keystore.dart';

/// Real app dependencies over a temporary directory and the in-memory
/// Keystore; deleted when the test ends.
Future<AppDependencies> testDependencies(WidgetTester tester) async {
  final deps = await tester.runAsync(() async {
    final dir = await Directory.systemTemp.createTemp('neartalk_app');
    addTearDown(() => dir.delete(recursive: true));
    return AppDependencies.open(
      SecureStore(dir, FakeKeystore()),
      discovery: MemoryPeerDiscovery(),
      presence: MemoryPresenceManager(),
    );
  });
  final value = (deps! as Ok<AppDependencies>).value;
  addTearDown(value.dispose);
  return value;
}
