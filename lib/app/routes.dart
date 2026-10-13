// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:neartalk/app/dependencies.dart';
import 'package:neartalk/core/result.dart';
import 'package:neartalk/features/home/ui/home_screen.dart';
import 'package:neartalk/features/onboarding/ui/onboarding_screen.dart';
import 'package:neartalk/features/pairing/ui/pairing_screen.dart';
import 'package:neartalk/features/pairing/ui/pairing_view_model.dart';

/// Typed routes (ADR-0004). Features never import each other: navigation
/// between them is wired here and passed to screens as callbacks.
abstract final class Routes {
  /// Onboarding the first time; home afterwards.
  static Widget initial(AppDependencies deps) =>
      deps.settings.settings.value.onboardingSeen
      ? _Home(deps)
      : _Onboarding(deps);

  static Route<void> home(AppDependencies deps) =>
      MaterialPageRoute(builder: (_) => _Home(deps));

  static Route<void> pairing(AppDependencies deps) => MaterialPageRoute(
    builder: (context) => PairingScreen(
      createViewModel: () => PairingViewModel(
        identity: deps.identity,
        contacts: deps.contacts,
        settings: deps.settings,
      ),
      onDone: () => Navigator.of(context).pop(),
    ),
  );
}

class _Onboarding extends StatelessWidget {
  const _Onboarding(this.deps);

  final AppDependencies deps;

  @override
  Widget build(BuildContext context) => OnboardingScreen(
    onContinue: () {
      // Not awaited: if it fails, the onboarding shows once more.
      unawaited(deps.settings.update(onboardingSeen: true));
      Navigator.of(context).pushReplacement(Routes.home(deps));
    },
  );
}

class _Home extends StatelessWidget {
  const _Home(this.deps);

  final AppDependencies deps;

  @override
  Widget build(BuildContext context) => HomeScreen(
    contacts: deps.contacts.contacts,
    receiveState: deps.settings.receiveState,
    canReceiveListenable: deps.discovery.isNetworkAvailable,
    clientIsolationSuspected: deps.discovery.clientIsolationSuspected,
    presence: deps.presence.presence,
    session: deps.session,
    lastExitInfo: deps.lastExitInfo,
    onDismissExitInfo: deps.dismissLastExitInfo,
    onOpenBatterySettings: deps.foreground.openBatteryOptimizationSettings,
    onPair: () => Navigator.of(context).push(Routes.pairing(deps)),
    onRename: (contact, alias) async =>
        await deps.contacts.rename(contact.publicKey, alias) is Ok,
    onSetReceiveState: (state) async =>
        await deps.settings.update(receiveState: state) is Ok,
    onToggleFavorite: (contact) async =>
        await deps.contacts.setFavorite(
              contact.publicKey,
              !contact.policy.favorite,
            )
            is Ok,
    onToggleBlocked: (contact) async =>
        await deps.contacts.setBlocked(
              contact.publicKey,
              !contact.policy.blocked,
            )
            is Ok,
    onUpdatePolicy: (contact, policy) async =>
        await deps.contacts.updatePolicy(contact.publicKey, policy) is Ok,
    onDeleteContact: (contact) async =>
        await deps.contacts.remove(contact.publicKey) is Ok,
  );
}
