// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:neartalk/l10n/gen/app_localizations.dart';

/// Pre-permission rationale dialog (spec §12, design.md §5).
/// Explains concrete benefit before asking system permissions,
/// offering "Continuar" and "Ahora no" actions.
class PermissionRationaleDialog extends StatelessWidget {
  const PermissionRationaleDialog({
    super.key,
    required this.title,
    required this.message,
    required this.onContinue,
    this.onCancel,
  });

  final String title;
  final String message;
  final VoidCallback onContinue;
  final VoidCallback? onCancel;

  static Future<bool> show(
    BuildContext context, {
    required String title,
    required String message,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => PermissionRationaleDialog(
        title: title,
        message: message,
        onContinue: () => Navigator.of(ctx).pop(true),
        onCancel: () => Navigator.of(ctx).pop(false),
      ),
    );
    return result ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    return AlertDialog(
      icon: const Icon(Icons.mic, size: 36),
      title: Text(title, style: theme.textTheme.titleLarge),
      content: Text(message, style: theme.textTheme.bodyMedium),
      actions: [
        TextButton(
          onPressed: onCancel ?? () => Navigator.of(context).pop(false),
          child: Text(l10n.permissionActionNotNow),
        ),
        FilledButton(
          onPressed: onContinue,
          child: Text(l10n.permissionActionContinue),
        ),
      ],
    );
  }
}
