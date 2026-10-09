// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/core/crypto/sodium.dart';
import 'package:neartalk/core/identity/identity.dart';
import 'package:neartalk/core/result.dart';
import 'package:neartalk/core/storage/secure_store.dart';

import '../fake_keystore.dart';

void main() {
  late Directory dir;
  late FakeKeystore keystore;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('neartalk_identity');
    keystore = FakeKeystore();
  });
  tearDown(() => dir.delete(recursive: true));

  IdentityRepository repository() =>
      IdentityRepository(SecureStore(dir, keystore));

  Future<Identity> load(IdentityRepository r) async =>
      switch (await r.loadOrCreate()) {
        Ok(:final value) => value,
        Err(:final failure) => fail('unexpected $failure'),
      };

  test('created once, then loaded with the same keys', () async {
    final first = await load(repository());
    expect(first.publicKey, hasLength(32));
    expect(first.deviceId, hasLength(16));
    expect(first.publicKey, x25519PublicKey(first.privateKey));

    final again = await load(repository()); // a new process reads the disk
    expect(again.publicKey, first.publicKey);
    expect(again.deviceId, first.deviceId);
    expect(again.privateKey.copyBytes(), first.privateKey.copyBytes());
  });

  test('concurrent first loads create a single identity', () async {
    final r = repository();
    final results = await Future.wait([r.loadOrCreate(), r.loadOrCreate()]);
    final a = (results[0] as Ok<Identity>).value;
    final b = (results[1] as Ok<Identity>).value;
    expect(identical(a, b), isTrue);
    expect((await load(repository())).publicKey, a.publicKey);
  });

  test('an unreadable identity is reported, never replaced', () async {
    final original = await load(repository());
    final file = File('${dir.path}/identity.bin');
    final blob = file.readAsBytesSync();
    final tampered = Uint8List.fromList(blob)..last ^= 1;
    file.writeAsBytesSync(tampered);
    final result = await repository().loadOrCreate();
    expect(result, isA<Err<Identity>>());
    expect((result as Err).failure, isA<StorageFailure>());
    expect(file.readAsBytesSync(), tampered, reason: 'left as it was');

    file.writeAsBytesSync(blob);
    expect((await load(repository())).publicKey, original.publicKey);
  });

  test('a document of another length or schema version is refused', () async {
    for (final document in [
      Uint8List(49)..[0] = 2, // unknown schemaVersion
      Uint8List(48)..[0] = 1, // short
      Uint8List(50)..[0] = 1, // long
    ]) {
      await SecureStore(dir, keystore).write('identity', document);
      final result = await repository().loadOrCreate();
      expect((result as Err).failure, isA<StorageFailure>());
    }
  });

  test(
    'a failed first write leaves nothing behind and can be retried',
    () async {
      keystore.broken = true;
      final r = repository();
      expect(await r.loadOrCreate(), isA<Err<Identity>>());
      expect(File('${dir.path}/identity.bin').existsSync(), isFalse);
      keystore.broken = false;
      expect(await r.loadOrCreate(), isA<Ok<Identity>>());
    },
  );
}
