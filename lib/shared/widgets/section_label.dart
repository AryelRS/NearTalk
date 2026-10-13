// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';

/// The small uppercase heading of a group ("CONTACTOS"), like the printed
/// labels on a radio's panel (design.md §4.4). Read as written, not spelled.
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      header: true,
      label: text,
      child: ExcludeSemantics(
        child: Text(
          text.toUpperCase(),
          style: theme.textTheme.labelMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.2,
          ),
        ),
      ),
    );
  }
}
