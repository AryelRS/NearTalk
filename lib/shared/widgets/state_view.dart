// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:neartalk/app/theme/motion.dart';
import 'package:neartalk/app/theme/tokens.dart';
import 'package:neartalk/core/result.dart';
import 'package:neartalk/l10n/gen/app_localizations.dart';
import 'package:neartalk/shared/ui_state.dart';
import 'package:neartalk/shared/widgets/notice_banner.dart';
import 'package:neartalk/shared/widgets/signal_rings.dart';

/// Renders every [UiState] consistently (design.md §6). Screens only provide
/// the success content and, optionally, their own empty state and actions.
class StateView<T> extends StatelessWidget {
  const StateView({
    super.key,
    required this.state,
    required this.builder,
    this.empty,
    this.onRetry,
    this.onPermissionAction,
  });

  final UiState<T> state;
  final Widget Function(BuildContext context, T data) builder;

  /// Screen-specific empty state; a generic message otherwise.
  final Widget? empty;
  final VoidCallback? onRetry;

  /// Request the permission again, or open system settings when denied permanently.
  final VoidCallback? onPermissionAction;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: motionDuration(context, Durations.short4),
      child: KeyedSubtree(
        key: ValueKey(state.runtimeType),
        child: _content(context),
      ),
    );
  }

  Widget _content(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return switch (state) {
      Loading() => Center(
        child: CircularProgressIndicator(semanticsLabel: l10n.stateLoading),
      ),
      Success(:final data) => builder(context, data),
      Empty() =>
        empty ??
            StateMessage(
              icon: Icons.inbox_outlined,
              title: l10n.stateEmptyTitle,
              message: l10n.stateEmptyMessage,
            ),
      Failed() => StateMessage(
        icon: Icons.error_outline,
        tone: StateTone.problem,
        title: l10n.stateErrorTitle,
        message: l10n.stateErrorMessage,
        action: onRetry == null
            ? null
            : OutlinedButton(onPressed: onRetry, child: Text(l10n.retry)),
      ),
      Offline(:final data) when data != null => _WithNotice(
        icon: Icons.wifi_off,
        notice: l10n.stateOfflineTitle,
        child: builder(context, data),
      ),
      Offline() => StateMessage(
        icon: Icons.wifi_off,
        title: l10n.stateOfflineTitle,
        message: l10n.stateOfflineMessage,
      ),
      PermissionDenied(:final permission, :final permanently) => StateMessage(
        icon: Icons.lock_outline,
        title: l10n.permissionTitle(_permissionName(l10n, permission)),
        message: permanently
            ? l10n.permissionMessageSettings
            : l10n.permissionMessageAsk,
        action: onPermissionAction == null
            ? null
            : FilledButton(
                onPressed: onPermissionAction,
                child: Text(
                  permanently
                      ? l10n.permissionActionSettings
                      : l10n.permissionActionAllow,
                ),
              ),
      ),
      Partial(:final data) => _WithNotice(
        icon: Icons.info_outline,
        notice: l10n.statePartial,
        child: builder(context, data),
      ),
    };
  }

  static String _permissionName(AppLocalizations l10n, AppPermission p) =>
      switch (p) {
        AppPermission.microphone => l10n.permissionMicrophone,
        AppPermission.camera => l10n.permissionCamera,
        AppPermission.notifications => l10n.permissionNotifications,
        AppPermission.nearbyDevices => l10n.permissionNearbyDevices,
      };
}

/// What a [StateMessage] is about: its beacon is tonal for neutral and good
/// news, error-toned when something went wrong.
enum StateTone { neutral, problem }

/// Centered beacon + title + message + optional action. Scrolls when the
/// text is scaled up so nothing is clipped. The beacon (icon in a tonal disc
/// with signal rings) is the shared look of empty, result and error states.
class StateMessage extends StatelessWidget {
  const StateMessage({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
    this.tone = StateTone.neutral,
  });

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;
  final StateTone tone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final action = this.action;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Spacing.xl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: maxContentWidth),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Beacon(icon: icon, tone: tone),
              const SizedBox(height: Spacing.lg),
              Semantics(
                header: true,
                child: Text(
                  title,
                  style: theme.textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: Spacing.sm),
              Text(
                message,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
              if (action != null) ...[
                const SizedBox(height: Spacing.xl),
                action,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// An icon in a tonal disc with signal rings: the head of every state
/// message and of screens that introduce a step (design.md §4.9).
class Beacon extends StatelessWidget {
  const Beacon({super.key, required this.icon, this.tone = StateTone.neutral});

  final IconData icon;
  final StateTone tone;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (disc, glyph, rings) = switch (tone) {
      StateTone.neutral => (
        scheme.secondaryContainer,
        scheme.onSecondaryContainer,
        scheme.primary,
      ),
      StateTone.problem => (
        scheme.errorContainer,
        scheme.onErrorContainer,
        scheme.error,
      ),
    };
    return ExcludeSemantics(
      child: SignalRings(
        diameter: IconSizes.hero + Spacing.xl,
        color: rings,
        child: DecoratedBox(
          decoration: ShapeDecoration(color: disc, shape: const CircleBorder()),
          child: Icon(icon, size: IconSizes.xl, color: glyph),
        ),
      ),
    );
  }
}

/// Content with a discreet notice on top (offline with cached data, partial).
class _WithNotice extends StatelessWidget {
  const _WithNotice({
    required this.icon,
    required this.notice,
    required this.child,
  });

  final IconData icon;
  final String notice;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(Spacing.sm),
          child: NoticeBanner(icon: icon, message: notice),
        ),
        Expanded(child: child),
      ],
    );
  }
}
