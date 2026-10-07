// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:neartalk/app/routes.dart';
import 'package:neartalk/app/theme/app_theme.dart';
import 'package:neartalk/l10n/gen/app_localizations.dart';

class NearTalkApp extends StatelessWidget {
  const NearTalkApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Routes.initial(),
    );
  }
}
