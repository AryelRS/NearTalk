// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/core/result.dart';
import 'package:neartalk/core/storage/secure_store.dart';

import '../fake_keystore.dart';

void main() {
  late Directory dir;
  late FakeKeystore keystore;
  late SecureStore store;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('neartalk_store');
    keystore = FakeKeystore();
    store = SecureStore(Directory('${dir.path}/store'), keystore);
  });
  tearDown(() => dir.delete(recursive: true));

  Future<Uint8List?> readOk(String name) async =>
      switch (await store.read(name)) {
        Ok(:final value) => value,
        Err() => fail('expected Ok'),
      };

  test('missing document reads as null; round trip wipes the input', () async {
    expect(await readOk('contacts'), isNull);
    final data = Uint8List.fromList([1, 2, 3]);
    expect(await store.write('contacts', data), isA<Ok<void>>());
    expect(data, everyElement(0));
    expect(await readOk('contacts'), [1, 2, 3]);
  });

  test('the file holds only the wrapped bytes, replaced atomically', () async {
    await store.write('settings', Uint8List.fromList('secret'.codeUnits));
    final files = Directory('${dir.path}/store').listSync();
    expect(files.map((f) => f.uri.pathSegments.last), ['settings.bin']);
    final raw = String.fromCharCodes(
      File('${dir.path}/store/settings.bin').readAsBytesSync(),
    );
    expect(raw, isNot(contains('secret')));
    await store.write('settings', Uint8List.fromList([9]));
    expect(await readOk('settings'), [9]);
  });

  test('tampered or swapped documents fail instead of reading', () async {
    await store.write('a', Uint8List.fromList([1]));
    await store.write('b', Uint8List.fromList([2]));
    final a = File('${dir.path}/store/a.bin');
    File('${dir.path}/store/b.bin').writeAsBytesSync(a.readAsBytesSync());
    expect(await store.read('b'), isA<Err<Uint8List?>>());
    a.writeAsBytesSync(a.readAsBytesSync()..last ^= 1);
    expect(await store.read('a'), isA<Err<Uint8List?>>());
  });

  test('a broken Keystore is a StorageFailure, not a crash', () async {
    keystore.broken = true;
    final write = await store.write('a', Uint8List.fromList([1]));
    expect(write, isA<Err<void>>());
    expect((write as Err).failure, isA<StorageFailure>());
  });

  test('concurrent writes to one document run in order', () async {
    final writes = [
      for (var i = 0; i < 5; i++)
        store.write('contacts', Uint8List(100)..[0] = i),
    ];
    expect(await Future.wait(writes), everyElement(isA<Ok<void>>()));
    expect((await readOk('contacts'))![0], 4);
  });

  test('a temp file left by a crash does not hide the document', () async {
    await store.write('a', Uint8List.fromList([1]));
    File('${dir.path}/store/a.bin.tmp').writeAsBytesSync([9, 9, 9]);
    expect(await readOk('a'), [1]);
    await store.write('a', Uint8List.fromList([2]));
    expect(await readOk('a'), [2]);
  });

  test('a broken Keystore makes an existing document unreadable', () async {
    await store.write('a', Uint8List.fromList([1]));
    keystore.broken = true;
    expect(await store.read('a'), isA<Err<Uint8List?>>());
  });

  test('only lost or tampered data fails for good (T-34)', () async {
    await store.write('a', Uint8List.fromList([1]));
    final a = File('${dir.path}/store/a.bin');
    a.writeAsBytesSync(a.readAsBytesSync()..last ^= 1);
    expect(
      ((await store.read('a')) as Err).failure,
      isA<StorageFailure>().having((f) => f.permanent, 'permanent', isTrue),
    );
    keystore.broken = true;
    final busy = (await store.write('b', Uint8List(1))) as Err;
    expect((busy.failure as StorageFailure).permanent, isFalse);
  });

  test('clearing the store and resetting the key starts over', () async {
    await store.write('a', Uint8List.fromList([1]));
    await keystore.reset();
    expect(
      ((await store.read('a')) as Err).failure,
      isA<StorageFailure>().having((f) => f.permanent, 'permanent', isTrue),
    );
    await store.clear();
    expect(await readOk('a'), isNull);
    await store.write('a', Uint8List.fromList([2]));
    expect(await readOk('a'), [2]);
  });

  test('document names cannot leave the directory', () {
    expect(() => store.read('../identity'), throwsArgumentError);
    expect(() => store.write('A', Uint8List(1)), throwsArgumentError);
  });
}
