// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:neartalk/app/theme/motion.dart';
import 'package:neartalk/app/theme/status_colors.dart';
import 'package:neartalk/app/theme/tokens.dart';
import 'package:neartalk/core/logging/log.dart';
import 'package:neartalk/core/session/session.dart';
import 'package:neartalk/l10n/gen/app_localizations.dart';
import 'package:neartalk/shared/widgets/signal_rings.dart';
import 'package:neartalk/shared/widgets/voice_level_visualizer.dart';

/// Push-to-talk (design.md §5, FR-003, ADR-0015, OQ-008).
///
/// - Press and hold by default, on raw pointer events: the transmission
///   starts at touch-down, with no tap delay, and ends when that finger
///   lifts, even if the thumb drifts or a scrollable around claims the drag.
/// - Tap to talk with [toggleMode], the accessible alternative (OQ-008).
/// - Icon + label in every state, never color alone; haptics on press and
///   release, independent of the network.
/// - While talking, the outer signal ring empties with the time left and the
///   countdown uses tabular figures. Display only: the session enforces the
///   limit (ADR-0015).
class PttButton extends StatefulWidget {
  const PttButton({
    super.key,
    required this.sessionState,
    required this.onStartTransmission,
    required this.onStopTransmission,
    this.contactName,
    this.blocked = false,
    this.enabled = true,
    this.toggleMode = false,
    this.maxDuration = const Duration(seconds: 60),
    this.diameter = defaultDiameter,
    this.captureLevels,
    this.receivedLevels,
  });

  /// design.md §5: the disc is never smaller than this.
  static const double minDiameter = 120;
  static const double defaultDiameter = 124;

  final SessionState sessionState;
  final VoidCallback onStartTransmission;
  final VoidCallback onStopTransmission;

  /// The selected recipient; null when there is nobody to talk to.
  final String? contactName;

  /// The recipient is blocked by me: talking makes no sense (spec §6).
  final bool blocked;
  final bool enabled;
  final bool toggleMode;
  final Duration maxDuration;
  final double diameter;
  final Stream<double>? captureLevels;

  /// Optional normalized incoming level. No synthetic animation without it.
  final Stream<double>? receivedLevels;

  @override
  State<PttButton> createState() => _PttButtonState();
}

/// What the button shows.
enum _Look {
  idle,
  connecting,
  talking,
  receiving,
  unavailable,
  blocked,
  busy,
  disabled,
}

class _PttButtonState extends State<PttButton> {
  Timer? _countdown;
  late int _secondsLeft = widget.maxDuration.inSeconds;

  /// The finger holding the button; other fingers are ignored.
  int? _pointer;

  /// This press started a transmission, so its release must end it.
  var _startedByPress = false;

  @override
  void initState() {
    super.initState();
    _sync(widget.sessionState);
  }

  @override
  void didUpdateWidget(PttButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.sessionState != oldWidget.sessionState) {
      _sync(widget.sessionState);
    }
  }

  @override
  void dispose() {
    _countdown?.cancel();
    // Removed while held (a rotation moves the dock): the lift will never
    // reach this button, so the transmission ends here.
    if (_startedByPress) {
      _startedByPress = false;
      widget.onStopTransmission();
    }
    super.dispose();
  }

  void _sync(SessionState state) {
    _countdown?.cancel();
    _countdown = null;
    _secondsLeft = widget.maxDuration.inSeconds;
    if (state is SessionTalking) {
      _countdown = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted && _secondsLeft > 0) setState(() => _secondsLeft--);
      });
    }
  }

  _Look get _look => switch (widget.sessionState) {
    SessionTalking() => _Look.talking,
    SessionConnecting() => _Look.connecting,
    SessionReceiving(notifyOnly: false) => _Look.receiving,
    SessionReceiving() || SessionAsking() => _Look.busy,
    _ when widget.contactName == null => _Look.disabled,
    _ when widget.blocked => _Look.blocked,
    _ when !widget.enabled => _Look.disabled,
    SessionUnavailable() => _Look.unavailable,
    SessionIdle() => _Look.idle,
  };

  /// A press can start a transmission: idle, or retrying after «No disponible».
  bool get _canStart => _look == _Look.idle || _look == _Look.unavailable;

  /// A press or release can end one.
  bool get _canStop => _look == _Look.talking || _look == _Look.connecting;

  void _start() {
    HapticFeedback.mediumImpact();
    widget.onStartTransmission();
  }

  void _stop() {
    HapticFeedback.lightImpact();
    widget.onStopTransmission();
  }

  void _onPointerDown(PointerDownEvent event) {
    if (_pointer != null) return;
    _pointer = event.pointer;
    if (!_canStart) return;
    setState(() => _startedByPress = true);
    Log.debug('ptt', 'hold_start');
    _start();
  }

  void _onPointerUp(PointerEvent event) {
    // A removed button still gets the lift of a finger it saw go down;
    // dispose already ended that transmission.
    if (!mounted || event.pointer != _pointer) return;
    _pointer = null;
    final mustStop = _startedByPress || _canStop;
    setState(() => _startedByPress = false);
    if (mustStop) {
      Log.debug('ptt', 'hold_release_stop');
      _stop();
    }
  }

  void _onTap() {
    if (_canStart) {
      Log.debug('ptt', 'toggle_start');
      _start();
    } else if (_canStop) {
      Log.debug('ptt', 'toggle_stop');
      _stop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final onAir = StatusColors.of(context).onAir;
    final name = widget.contactName ?? l10n.contactUnnamed;
    final look = _look;
    final enabled = _canStart || _canStop;
    final accessibleNavigation = MediaQuery.accessibleNavigationOf(context);
    final idleText = widget.toggleMode ? l10n.pttTapToTalk : l10n.pttHoldToTalk;
    final endText = widget.toggleMode ? l10n.pttTapToEnd : l10n.pttReleaseToEnd;

    final (Color disc, Color glyph, Color rings) = switch (look) {
      _Look.idle => (scheme.primary, scheme.onPrimary, scheme.primary),
      _Look.connecting => (
        scheme.secondaryContainer,
        scheme.onSecondaryContainer,
        scheme.secondary,
      ),
      _Look.talking => (onAir.container, onAir.onContainer, onAir.container),
      _Look.receiving => (scheme.tertiary, scheme.onTertiary, scheme.tertiary),
      _Look.unavailable => (
        scheme.errorContainer,
        scheme.onErrorContainer,
        scheme.error,
      ),
      _Look.blocked || _Look.busy || _Look.disabled => (
        scheme.surfaceContainerHighest,
        scheme.onSurfaceVariant,
        scheme.outlineVariant,
      ),
    };
    final IconData icon = switch (look) {
      _Look.idle => Icons.mic_none,
      _Look.connecting => Icons.wifi_tethering,
      _Look.talking => Icons.mic,
      _Look.receiving => Icons.volume_up,
      _Look.unavailable => Icons.error_outline,
      _Look.blocked => Icons.block,
      _Look.busy => Icons.hearing,
      _Look.disabled => Icons.mic_off_outlined,
    };
    final String label = switch (look) {
      _Look.idle => idleText,
      _Look.connecting => l10n.pttConnecting,
      _Look.talking => l10n.pttTalking,
      _Look.receiving => l10n.pttReceiving(
        (widget.sessionState as SessionReceiving).contact.alias.isEmpty
            ? l10n.contactUnnamed
            : (widget.sessionState as SessionReceiving).contact.alias,
      ),
      _Look.unavailable => l10n.pttUnavailable,
      _Look.blocked => l10n.pttBlocked,
      _Look.busy => l10n.pttBusy,
      _Look.disabled => l10n.pttUnavailable,
    };
    final String semanticsLabel = switch (look) {
      _Look.idle || _Look.unavailable => l10n.pttSemanticsIdle(name),
      _Look.talking => l10n.pttSemanticsTalking(name),
      _ => label,
    };

    final minutes = _secondsLeft ~/ 60;
    final seconds = (_secondsLeft % 60).toString().padLeft(2, '0');
    final total = widget.maxDuration.inSeconds;
    final outer = SignalRings.outerDiameter(widget.diameter);
    final duration = motionDuration(context, Durations.short4);

    final face = Material(
      color: disc,
      shape: const CircleBorder(),
      animationDuration: duration,
      child: InkWell(
        customBorder: const CircleBorder(),
        // Hold mode feeds on raw pointers below; the ripple is for taps.
        // Accessibility uses the outer semantic action. A pending pointer
        // tap must not toggle it again when the same finger lifts (TD-019).
        onTap: enabled && widget.toggleMode && !accessibleNavigation
            ? _onTap
            : null,
        // The disc cannot grow: at large text sizes its content shrinks to
        // fit instead of clipping (the label below carries scaled text).
        child: Padding(
          padding: const EdgeInsets.all(Spacing.lg),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: IconSizes.xl, color: glyph),
                if (look == _Look.talking) ...[
                  const SizedBox(height: Spacing.xs),
                  Text(
                    '$minutes:$seconds',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: glyph,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );

    return Semantics(
      button: true,
      enabled: enabled,
      label: semanticsLabel,
      value: look == _Look.unavailable ? label : null,
      hint: _canStop ? endText : (enabled ? idleText : null),
      liveRegion: look != _Look.idle,
      onTap: enabled && widget.toggleMode ? _onTap : null,
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Listener(
            onPointerDown: widget.toggleMode ? null : _onPointerDown,
            onPointerUp: widget.toggleMode ? null : _onPointerUp,
            onPointerCancel: widget.toggleMode ? null : _onPointerUp,
            child: AnimatedScale(
              scale: _startedByPress ? 0.97 : 1,
              duration: motionDuration(context, Durations.short2),
              curve: Easing.standard,
              child: _VoiceFeedback(
                active: look == _Look.talking || look == _Look.receiving,
                levels: look == _Look.talking
                    ? widget.captureLevels
                    : widget.receivedLevels,
                diameter: outer,
                buttonDiameter: widget.diameter,
                color: rings,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SignalRings(
                      diameter: widget.diameter,
                      color: rings,
                      progress: look == _Look.talking && total > 0
                          ? _secondsLeft / total
                          : null,
                      child: face,
                    ),
                    if (look == _Look.connecting)
                      SizedBox.square(
                        dimension: outer,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: rings,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: Spacing.sm),
          Text(
            label,
            textAlign: TextAlign.center,
            style: theme.textTheme.labelLarge?.copyWith(
              color: look == _Look.talking ? onAir.container : scheme.onSurface,
            ),
          ),
          if (look == _Look.talking)
            Text(
              endText,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
        ],
      ),
    );
  }
}

/// Only this subtree observes amplitudes; the contact list and label stay still.
class _VoiceFeedback extends StatelessWidget {
  const _VoiceFeedback({
    required this.active,
    required this.levels,
    required this.diameter,
    required this.buttonDiameter,
    required this.color,
    required this.child,
  });
  final bool active;
  final Stream<double>? levels;
  final double diameter;
  final double buttonDiameter;
  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!active) return child;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    return RepaintBoundary(
      child: StreamBuilder<double>(
        key: ValueKey((levels, reducedMotion)),
        stream: reducedMotion ? null : levels,
        initialData: 0,
        builder: (context, snapshot) {
          final raw = reducedMotion || levels == null
              ? 0.0
              : snapshot.data ?? 0;
          final level = raw.isFinite ? raw.clamp(0.0, 1.0) : 0.0;
          return SizedBox(
            width: diameter + Spacing.xxxl * 2,
            height: diameter,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    VoiceLevelVisualizer(level: level, color: color),
                    VoiceLevelVisualizer(
                      level: level,
                      color: color,
                      mirrored: true,
                    ),
                  ],
                ),
                if (level > 0.01)
                  VoiceHalo(
                    diameter: diameter,
                    buttonRadius: buttonDiameter / 2,
                    level: level,
                    color: color,
                  ),
                child,
              ],
            ),
          );
        },
      ),
    );
  }
}

/// A soft circular aura/shadow behind the PTT disc that pulses with voice amplitude (INV-001, design.md §7).
/// Flat vector fill without GPU blur filters or BoxShadow to respect the graphics performance budget.
@visibleForTesting
class VoiceHalo extends StatelessWidget {
  const VoiceHalo({
    super.key,
    required this.diameter,
    required this.buttonRadius,
    required this.level,
    required this.color,
  });

  final double diameter;
  final double buttonRadius;
  final double level;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(diameter),
      painter: _VoiceHaloPainter(
        buttonRadius: buttonRadius,
        level: level,
        color: color,
      ),
    );
  }
}

class _VoiceHaloPainter extends CustomPainter {
  const _VoiceHaloPainter({
    required this.buttonRadius,
    required this.level,
    required this.color,
  });

  final double buttonRadius;
  final double level;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (level <= 0.01) return;
    final center = size.center(Offset.zero);

    // 1. Soft depth shadow behind the button
    final shadowPaint = Paint()
      ..color = Colors.black.withValues(alpha: (0.06 * level).clamp(0.0, 1.0))
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, buttonRadius + 6.0 + 12.0 * level, shadowPaint);

    // 2. Outer soft aura extending across and slightly beyond the rings
    final outerPaint = Paint()
      ..color = color.withValues(alpha: (0.10 + 0.14 * level).clamp(0.0, 1.0))
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, buttonRadius + 14.0 + 22.0 * level, outerPaint);

    // 3. Mid circular glow
    final midPaint = Paint()
      ..color = color.withValues(alpha: (0.16 + 0.22 * level).clamp(0.0, 1.0))
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, buttonRadius + 8.0 + 14.0 * level, midPaint);

    // 4. Inner vivid halo directly around the button edge
    final innerPaint = Paint()
      ..color = color.withValues(alpha: (0.24 + 0.30 * level).clamp(0.0, 1.0))
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, buttonRadius + 4.0 + 6.0 * level, innerPaint);
  }

  @override
  bool shouldRepaint(_VoiceHaloPainter old) =>
      old.level != level ||
      old.color != color ||
      old.buttonRadius != buttonRadius;
}
