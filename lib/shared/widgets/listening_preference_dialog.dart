// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:neartalk/app/theme/tokens.dart';
import 'package:neartalk/l10n/gen/app_localizations.dart';

/// Explicit local listening consent (DP-018, INV-006, ADR-0014).
/// Selecting an answer never writes; only confirmation applies it.
class ListeningPreferenceDialog extends StatefulWidget {
  const ListeningPreferenceDialog({
    super.key,
    required this.name,
    required this.onSave,
    this.initialAlwaysListen = true,
  });

  final String name;
  final bool initialAlwaysListen;
  final Future<bool> Function(bool alwaysListen) onSave;

  @override
  State<ListeningPreferenceDialog> createState() =>
      _ListeningPreferenceDialogState();
}

class _ListeningPreferenceDialogState extends State<ListeningPreferenceDialog> {
  late bool _always = widget.initialAlwaysListen;
  bool _saving = false;
  bool _failed = false;

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _failed = false;
    });
    var saved = false;
    try {
      saved = await widget.onSave(_always);
    } on Object {
      // The UI stays recoverable if a platform write unexpectedly fails.
      saved = false;
    }
    if (!mounted) return;
    if (saved) {
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _saving = false;
        _failed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return PopScope(
      canPop: !_saving,
      child: AlertDialog(
        icon: const Icon(Icons.hearing_outlined),
        title: Text(l10n.listeningAlways),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.listeningConsentTitle(widget.name),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: Spacing.md),
            Text(l10n.listeningConsentExplanation),
            RadioGroup<bool>(
              groupValue: _always,
              onChanged: (value) {
                if (!_saving && value != null) setState(() => _always = value);
              },
              child: Column(
                children: [
                  RadioListTile<bool>(
                    value: true,
                    enabled: !_saving,
                    title: Text(l10n.listeningYes),
                    subtitle: Text(l10n.listeningAlways),
                  ),
                  RadioListTile<bool>(
                    value: false,
                    enabled: !_saving,
                    title: Text(l10n.listeningNo),
                    subtitle: Text(l10n.listeningAsk),
                  ),
                ],
              ),
            ),
            if (_failed)
              Semantics(
                liveRegion: true,
                child: Text(
                  l10n.contactPolicyFailed,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : () => Navigator.of(context).pop(),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(
              _saving ? l10n.listeningSaving : l10n.contactRenameSave,
            ),
          ),
        ],
      ),
    );
  }
}
