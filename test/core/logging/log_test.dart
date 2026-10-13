// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/core/logging/log.dart';

void main() {
  final lines = <String>[];
  final originalSink = Log.sink;
  final originalThreshold = Log.threshold;
  setUp(() {
    lines.clear();
    Log.sink = lines.add;
  });
  // Log is global: leave it as other test files expect it.
  tearDown(() {
    Log.sink = originalSink;
    Log.threshold = originalThreshold;
  });

  test(
    'drops messages below the threshold (release keeps warnings and errors)',
    () {
      Log.threshold = LogLevel.warning;
      Log.debug('t', 'debug');
      Log.info('t', 'info');
      Log.warning('t', 'warning');
      expect(lines, ['[warning] t: warning']);
    },
  );

  test('errors log the type, never the exception message', () {
    Log.threshold = LogLevel.debug;
    Log.error(
      'session',
      'decrypt failed',
      const FormatException('secret payload 0xdeadbeef'),
    );
    expect(lines.single, '[error] session: decrypt failed (FormatException)');
    expect(lines.single, isNot(contains('secret')));
  });
}
