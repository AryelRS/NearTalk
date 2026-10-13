// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:neartalk/app/theme/tokens.dart';
import 'package:neartalk/l10n/gen/app_localizations.dart';

/// Pre-permission rationale dialog (spec §12, design.md §5): the concrete
/// benefit first, then "Continuar" or "Ahora no". The system prompt only
/// follows "Continuar".
class PermissionRationaleDialog extends StatelessWidget {
  const PermissionRationaleDialog({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    required this.onContinue,
    this.onCancel,
  });

  /// What the permission is for (microphone, notifications…).
  final IconData icon;
  final String title;
  final String message;
  final VoidCallback onContinue;
  final VoidCallback? onCancel;

  /// True when the user chose "Continuar".
  static Future<bool> show(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String message,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => PermissionRationaleDialog(
        icon: icon,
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
    return AlertDialog(
      icon: Icon(icon, size: IconSizes.xl),
      title: Text(title),
      content: Text(message),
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
