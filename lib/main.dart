// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/widgets.dart';
import 'package:neartalk/app/app.dart';

/// Composition root (ADR-0004): services and repositories are created here
/// and passed down explicitly. Nothing else constructs app-wide dependencies.
void main() {
  runApp(const NearTalkApp());
}
