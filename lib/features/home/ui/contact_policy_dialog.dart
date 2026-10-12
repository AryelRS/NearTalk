// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:neartalk/app/theme/tokens.dart';
import 'package:neartalk/core/contacts/contacts.dart';
import 'package:neartalk/core/policy/policy.dart';
import 'package:neartalk/l10n/gen/app_localizations.dart';

/// Modal dialog to edit a contact's local permissions (spec §5).
class ContactPolicyDialog extends StatefulWidget {
  const ContactPolicyDialog({super.key, required this.contact});

  final Contact contact;

  @override
  State<ContactPolicyDialog> createState() => _ContactPolicyDialogState();
}

class _ContactPolicyDialogState extends State<ContactPolicyDialog> {
  late LiveVoice _liveVoice = widget.contact.policy.liveVoice;
  late LockedScreenOutput _lockedScreen = widget.contact.policy.lockedScreen;
  late bool _favorite = widget.contact.policy.favorite;
  late bool _blocked = widget.contact.policy.blocked;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final title = widget.contact.alias.isEmpty
        ? l10n.contactUnnamed
        : widget.contact.alias;

    return AlertDialog(
      title: Text(l10n.contactPermissionsTitle(title)),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SwitchListTile(
              title: Text(l10n.contactFavorite),
              value: _favorite,
              onChanged: (val) => setState(() => _favorite = val),
              contentPadding: EdgeInsets.zero,
            ),
            SwitchListTile(
              title: Text(
                l10n.contactBlock,
                style: _blocked ? TextStyle(color: theme.colorScheme.error) : null,
              ),
              value: _blocked,
              onChanged: (val) => setState(() => _blocked = val),
              contentPadding: EdgeInsets.zero,
            ),
            const Divider(height: Spacing.xl),
            Text(
              l10n.contactLiveVoice,
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: Spacing.sm),
            SegmentedButton<LiveVoice>(
              segments: [
                ButtonSegment(
                  value: LiveVoice.allow,
                  label: Text(l10n.contactLiveVoiceAllow),
                ),
                ButtonSegment(
                  value: LiveVoice.askOrBlock,
                  label: Text(l10n.contactLiveVoiceAsk),
                ),
                ButtonSegment(
                  value: LiveVoice.block,
                  label: Text(l10n.contactLiveVoiceBlock),
                ),
              ],
              selected: {_liveVoice},
              onSelectionChanged: (set) =>
                  setState(() => _liveVoice = set.first),
            ),
            const SizedBox(height: Spacing.lg),
            Text(
              l10n.contactLockedScreen,
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: Spacing.sm),
            SegmentedButton<LockedScreenOutput>(
              segments: [
                ButtonSegment(
                  value: LockedScreenOutput.notifyOnly,
                  label: Text(l10n.contactLockedScreenNotify),
                ),
                ButtonSegment(
                  value: LockedScreenOutput.speaker,
                  label: Text(l10n.contactLockedScreenSpeaker),
                ),
                ButtonSegment(
                  value: LockedScreenOutput.block,
                  label: Text(l10n.contactLockedScreenBlock),
                ),
              ],
              selected: {_lockedScreen},
              onSelectionChanged: (set) =>
                  setState(() => _lockedScreen = set.first),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: () {
            final nextPolicy = widget.contact.policy.copyWith(
              liveVoice: _liveVoice,
              lockedScreen: _lockedScreen,
              favorite: _favorite,
              blocked: _blocked,
            );
            Navigator.pop(context, nextPolicy);
          },
          child: Text(l10n.contactRenameSave),
        ),
      ],
    );
  }
}
