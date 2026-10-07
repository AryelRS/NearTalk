// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:neartalk/l10n/gen/app_localizations.dart';
import 'package:neartalk/shared/widgets/state_view.dart';

/// Main screen. Until F1.3/F1.4 bring pairing, contacts and the reception
/// state, it only shows the empty state.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.appTitle)),
      body: SafeArea(
        child: StateMessage(
          icon: Icons.people_outline,
          title: l10n.homeNoContactsTitle,
          message: l10n.homeNoContactsMessage,
        ),
      ),
    );
  }
}
