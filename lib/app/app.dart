// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:neartalk/app/dependencies.dart';
import 'package:neartalk/app/routes.dart';
import 'package:neartalk/app/theme/app_theme.dart';
import 'package:neartalk/core/result.dart';
import 'package:neartalk/features/recovery/ui/recovery_screen.dart';
import 'package:neartalk/l10n/gen/app_localizations.dart';

class NearTalkApp extends StatefulWidget {
  const NearTalkApp({super.key, required this.open, required this.startOver});

  /// Opens the local store (`main.dart` wires the Android Keystore).
  final Future<Result<AppDependencies>> Function() open;

  /// Deletes every document and the Keystore key (T-34).
  final Future<void> Function() startOver;

  @override
  State<NearTalkApp> createState() => _NearTalkAppState();
}

class _NearTalkAppState extends State<NearTalkApp> {
  late Future<Result<AppDependencies>> _opening = widget.open();

  void _retry() {
    setState(() {
      _opening = widget.open();
    });
  }

  Future<void> _startOver() async {
    try {
      await widget.startOver();
    } on Object {
      // The store is still unreadable: the retry below shows it again.
    }
    if (mounted) _retry();
  }

  Widget _recovery(StorageFailure failure) => RecoveryScreen(
    failure: failure,
    onRetry: _retry,
    onStartOver: _startOver,
  );

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: FutureBuilder(
        future: _opening,
        // While a retry runs, the previous result is stale: show nothing.
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            // Opening the store threw (channel or sodium): a failure that may
            // pass, never lost data.
            return _recovery(const StorageFailure());
          }
          return switch (snapshot.connectionState == ConnectionState.done
              ? snapshot.data
              : null) {
            // The splash screen covers this frame or two.
            null => const Scaffold(),
            Ok(:final value) => Routes.initial(value),
            Err(:final failure) => _recovery(
              failure is StorageFailure ? failure : const StorageFailure(),
            ),
          };
        },
      ),
    );
  }
}
