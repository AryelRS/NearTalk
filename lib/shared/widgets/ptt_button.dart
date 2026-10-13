// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:neartalk/app/theme/status_colors.dart';
import 'package:neartalk/app/theme/tokens.dart';
import 'package:neartalk/core/session/session.dart';
import 'package:neartalk/l10n/gen/app_localizations.dart';

/// Push-to-Talk button component (design.md §5, FR-003, ADR-0015).
///
/// Features:
/// - Large circular touch area (diameter >= 120 dp).
/// - Dual mode: Press-and-hold (default) and accessible Tap-to-talk toggle (OQ-008).
/// - States: Idle, Connecting, Talking, Unavailable, Disabled.
/// - Immediate visual and haptic feedback (HapticFeedback).
/// - 60s max transmission countdown with tabular figures (DP-007, ADR-0015).
/// - Full accessibility semantics for TalkBack and Switch Access.
class PttButton extends StatefulWidget {
  const PttButton({
    super.key,
    required this.sessionState,
    required this.onStartTransmission,
    required this.onStopTransmission,
    this.contactName,
    this.toggleMode = false,
    this.maxDuration = const Duration(seconds: 60),
    this.diameter = 140.0,
  });

  final SessionState sessionState;
  final VoidCallback onStartTransmission;
  final VoidCallback onStopTransmission;
  final String? contactName;
  final bool toggleMode;
  final Duration maxDuration;
  final double diameter;

  @override
  State<PttButton> createState() => _PttButtonState();
}

class _PttButtonState extends State<PttButton> {
  Timer? _countdownTimer;
  int _secondsRemaining = 60;

  @override
  void initState() {
    super.initState();
    _secondsRemaining = widget.maxDuration.inSeconds;
    _handleState(widget.sessionState);
  }

  @override
  void didUpdateWidget(PttButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.sessionState != oldWidget.sessionState) {
      _handleState(widget.sessionState);
    }
  }

  void _handleState(SessionState state) {
    if (state is SessionTalking) {
      _secondsRemaining = widget.maxDuration.inSeconds;
      _countdownTimer?.cancel();
      _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted) return;
        setState(() {
          if (_secondsRemaining > 0) {
            _secondsRemaining--;
          } else {
            _countdownTimer?.cancel();
            widget.onStopTransmission();
          }
        });
      });
    } else {
      _countdownTimer?.cancel();
      _countdownTimer = null;
      _secondsRemaining = widget.maxDuration.inSeconds;
    }
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  bool _isPressed = false;

  void _onPressStart() {
    if (widget.sessionState is SessionIdle) {
      _isPressed = true;
      HapticFeedback.mediumImpact();
      widget.onStartTransmission();
    }
  }

  void _onPressEnd() {
    if (_isPressed ||
        widget.sessionState is SessionTalking ||
        widget.sessionState is SessionConnecting) {
      _isPressed = false;
      HapticFeedback.lightImpact();
      widget.onStopTransmission();
    }
  }

  void _onToggleTap() {
    if (widget.sessionState is SessionIdle) {
      HapticFeedback.mediumImpact();
      widget.onStartTransmission();
    } else if (widget.sessionState is SessionTalking ||
        widget.sessionState is SessionConnecting) {
      HapticFeedback.lightImpact();
      widget.onStopTransmission();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final statusColors = StatusColors.of(context);
    final name = widget.contactName ?? l10n.contactUnnamed;

    final state = widget.sessionState;
    final isTalking = state is SessionTalking;
    final isConnecting = state is SessionConnecting;
    final isUnavailable = state is SessionUnavailable;
    final hasContact = widget.contactName != null;
    final isEnabled =
        hasContact && (state is SessionIdle || isTalking || isConnecting);

    // Color and Icon determination per state
    Color backgroundColor;
    Color foregroundColor;
    IconData icon;
    String statusText;
    String semanticsLabel;

    if (isUnavailable) {
      backgroundColor = theme.colorScheme.errorContainer;
      foregroundColor = theme.colorScheme.onErrorContainer;
      icon = Icons.error_outline;
      statusText = l10n.pttUnavailable;
      semanticsLabel = l10n.pttUnavailable;
    } else if (!hasContact) {
      backgroundColor = theme.colorScheme.surfaceContainerHighest;
      foregroundColor = theme.colorScheme.onSurfaceVariant.withValues(
        alpha: 0.38,
      );
      icon = Icons.mic_off_outlined;
      statusText = l10n.pttUnavailable;
      semanticsLabel = l10n.pttUnavailable;
    } else if (isTalking) {
      backgroundColor = statusColors.available.container;
      foregroundColor = statusColors.available.onContainer;
      icon = Icons.mic;
      statusText = l10n.pttTalking;
      semanticsLabel = l10n.pttSemanticsTalking(name);
    } else if (isConnecting) {
      backgroundColor = theme.colorScheme.secondaryContainer;
      foregroundColor = theme.colorScheme.onSecondaryContainer;
      icon = Icons.hourglass_top_outlined;
      statusText = l10n.pttConnecting;
      semanticsLabel = l10n.pttConnecting;
    } else {
      backgroundColor = theme.colorScheme.primaryContainer;
      foregroundColor = theme.colorScheme.onPrimaryContainer;
      icon = Icons.mic_none_outlined;
      statusText = widget.toggleMode ? l10n.pttTapToTalk : l10n.pttHoldToTalk;
      semanticsLabel = l10n.pttSemanticsIdle(name);
    }

    final minutes = _secondsRemaining ~/ 60;
    final seconds = _secondsRemaining % 60;
    final timerString = '$minutes:${seconds.toString().padLeft(2, '0')}';

    final progress = widget.maxDuration.inSeconds > 0
        ? _secondsRemaining / widget.maxDuration.inSeconds
        : 0.0;

    return Semantics(
      button: true,
      enabled: isEnabled,
      label: semanticsLabel,
      hint: isTalking
          ? (widget.toggleMode ? l10n.pttTapToEnd : l10n.pttReleaseToEnd)
          : (widget.toggleMode ? l10n.pttTapToTalk : l10n.pttHoldToTalk),
      liveRegion: isTalking || isConnecting,
      child: SizedBox(
        width: widget.diameter,
        height: widget.diameter,
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Circular progress ring during transmission
            if (isTalking)
              SizedBox(
                width: widget.diameter - 4,
                height: widget.diameter - 4,
                child: CircularProgressIndicator(
                  value: progress,
                  strokeWidth: 4,
                  color: foregroundColor,
                  backgroundColor: foregroundColor.withValues(alpha: 0.24),
                ),
              ),
            // Main circular button
            Material(
              shape: const CircleBorder(),
              color: backgroundColor,
              elevation: isTalking ? 4 : 0,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: isEnabled && widget.toggleMode ? _onToggleTap : null,
                onTapDown: isEnabled && !widget.toggleMode
                    ? (_) => _onPressStart()
                    : null,
                onTapUp: isEnabled && !widget.toggleMode
                    ? (_) => _onPressEnd()
                    : null,
                onTapCancel: isEnabled && !widget.toggleMode
                    ? _onPressEnd
                    : null,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(Spacing.md),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(icon, size: 36, color: foregroundColor),
                        const SizedBox(height: Spacing.xs),
                        if (isTalking)
                          Text(
                            timerString,
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: foregroundColor,
                              fontWeight: FontWeight.bold,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          )
                        else
                          Text(
                            statusText,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: foregroundColor,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
