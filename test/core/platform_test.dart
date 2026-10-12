// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:neartalk/core/platform/device.dart';

void main() {
  test('only hosts of a local network are reachable (T-29)', () {
    final networks = <LocalNetwork>[
      (
        interface: 'wlan0',
        address: InternetAddress('192.168.3.92'),
        prefixLength: 24,
      ),
      (
        interface: 'wlan1',
        address: InternetAddress('10.220.167.1'),
        prefixLength: 24,
      ),
    ];
    bool reach(String a) => inLocalSubnet(InternetAddress(a), networks);
    expect(reach('192.168.3.7'), isTrue);
    expect(reach('10.220.167.134'), isTrue);
    expect(reach('192.168.3.0'), isFalse, reason: 'network address');
    expect(reach('192.168.3.255'), isFalse, reason: 'broadcast');
    expect(reach('192.168.4.7'), isFalse);
    expect(reach('8.8.8.8'), isFalse);
    expect(inLocalSubnet(InternetAddress('::1'), networks), isFalse);
    expect(inLocalSubnet(InternetAddress('192.168.3.7'), const []), isFalse);
  });
}
