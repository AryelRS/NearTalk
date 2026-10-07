// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/widgets.dart';
import 'package:neartalk/app/theme/tokens.dart';

/// Material 3 window size classes (design.md §10).
enum WindowSize {
  compact,
  medium,
  expanded,
  large;

  static WindowSize of(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    if (width < Breakpoints.medium) return compact;
    if (width < Breakpoints.expanded) return medium;
    if (width < Breakpoints.large) return expanded;
    return large;
  }

  /// Horizontal screen margin.
  double get margin => this == compact ? Spacing.lg : Spacing.xl;
}
