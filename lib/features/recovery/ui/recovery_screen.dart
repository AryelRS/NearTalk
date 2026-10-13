// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:neartalk/core/result.dart';
import 'package:neartalk/l10n/gen/app_localizations.dart';
import 'package:neartalk/shared/widgets/state_view.dart';

/// Shown when the local store cannot be opened (ADR-0016). Starting over is
/// offered only when the data cannot come back, and only after confirming
/// (T-34).
class RecoveryScreen extends StatelessWidget {
  const RecoveryScreen({
    super.key,
    required this.failure,
    required this.onRetry,
    required this.onStartOver,
  });

  final StorageFailure failure;
  final VoidCallback onRetry;
  final VoidCallback onStartOver;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      body: SafeArea(
        child: StateMessage(
          icon: Icons.lock_outline,
          tone: StateTone.problem,
          title: l10n.recoveryTitle,
          message: failure.permanent
              ? l10n.recoveryPermanentMessage
              : l10n.recoveryTransientMessage,
          action: failure.permanent
              ? OutlinedButton(
                  onPressed: () => _confirmStartOver(context),
                  child: Text(l10n.recoveryStartOver),
                )
              : FilledButton(onPressed: onRetry, child: Text(l10n.retry)),
        ),
      ),
    );
  }

  Future<void> _confirmStartOver(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.delete_forever_outlined),
        title: Text(l10n.recoveryStartOverTitle),
        content: Text(l10n.recoveryStartOverMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          // Destructive: the same look as deleting a contact.
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: scheme.error,
              foregroundColor: scheme.onError,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.recoveryStartOverConfirm),
          ),
        ],
      ),
    );
    if (confirmed ?? false) onStartOver();
  }
}
