// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:neartalk/app/theme/tokens.dart';
import 'package:neartalk/core/contacts/contacts.dart';
import 'package:neartalk/core/policy/policy.dart';
import 'package:neartalk/l10n/gen/app_localizations.dart';
import 'package:neartalk/shared/widgets/section_label.dart';

/// A contact's local permissions (spec §5): favorite, block, live voice and
/// the locked screen. Each option says what it does in one line, so the
/// choice never needs a manual (spec §13).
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
    final scheme = Theme.of(context).colorScheme;
    final name = widget.contact.alias.isEmpty
        ? l10n.contactUnnamed
        : widget.contact.alias;
    const section = EdgeInsets.fromLTRB(
      Spacing.md,
      Spacing.lg,
      Spacing.md,
      Spacing.xs,
    );

    return AlertDialog(
      icon: const Icon(Icons.tune),
      title: Text(l10n.contactPermissionsTitle(name)),
      scrollable: true,
      contentPadding: const EdgeInsets.fromLTRB(
        Spacing.md,
        Spacing.lg,
        Spacing.md,
        0,
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwitchListTile(
            title: Text(l10n.contactFavorite),
            subtitle: Text(l10n.contactFavoriteHint),
            value: _favorite,
            onChanged: (value) => setState(() => _favorite = value),
          ),
          SwitchListTile(
            title: Text(
              l10n.contactBlock,
              style: _blocked ? TextStyle(color: scheme.error) : null,
            ),
            subtitle: Text(l10n.contactBlockHint),
            value: _blocked,
            onChanged: (value) => setState(() => _blocked = value),
          ),
          Padding(padding: section, child: SectionLabel(l10n.contactLiveVoice)),
          RadioGroup<LiveVoice>(
            groupValue: _liveVoice,
            onChanged: (value) {
              if (value != null) setState(() => _liveVoice = value);
            },
            child: Column(
              children: [
                _Choice(
                  value: LiveVoice.allow,
                  title: l10n.contactLiveVoiceAllow,
                  hint: l10n.contactLiveVoiceAllowHint,
                ),
                _Choice(
                  value: LiveVoice.askOrBlock,
                  title: l10n.contactLiveVoiceAsk,
                  hint: l10n.contactLiveVoiceAskHint,
                ),
                _Choice(
                  value: LiveVoice.block,
                  title: l10n.contactLiveVoiceBlock,
                  hint: l10n.contactLiveVoiceBlockHint,
                ),
              ],
            ),
          ),
          Padding(
            padding: section,
            child: SectionLabel(l10n.contactLockedScreen),
          ),
          RadioGroup<LockedScreenOutput>(
            groupValue: _lockedScreen,
            onChanged: (value) {
              if (value != null) setState(() => _lockedScreen = value);
            },
            child: Column(
              children: [
                _Choice(
                  value: LockedScreenOutput.notifyOnly,
                  title: l10n.contactLockedScreenNotify,
                  hint: l10n.contactLockedScreenNotifyHint,
                ),
                _Choice(
                  value: LockedScreenOutput.speaker,
                  title: l10n.contactLockedScreenSpeaker,
                  hint: l10n.contactLockedScreenSpeakerHint,
                ),
                _Choice(
                  value: LockedScreenOutput.block,
                  title: l10n.contactLockedScreenBlock,
                  hint: l10n.contactLockedScreenBlockHint,
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(
            context,
            widget.contact.policy.copyWith(
              liveVoice: _liveVoice,
              lockedScreen: _lockedScreen,
              favorite: _favorite,
              blocked: _blocked,
            ),
          ),
          child: Text(l10n.contactRenameSave),
        ),
      ],
    );
  }
}

/// One option of a [RadioGroup], with what it means underneath.
class _Choice<T> extends StatelessWidget {
  const _Choice({required this.value, required this.title, required this.hint});

  final T value;
  final String title;
  final String hint;

  @override
  Widget build(BuildContext context) =>
      RadioListTile<T>(value: value, title: Text(title), subtitle: Text(hint));
}
