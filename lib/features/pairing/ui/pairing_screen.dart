// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:neartalk/app/theme/tokens.dart';
import 'package:neartalk/core/contacts/contacts.dart';
import 'package:neartalk/core/pairing/pairing.dart';
import 'package:neartalk/features/pairing/ui/pairing_view_model.dart';
import 'package:neartalk/features/pairing/ui/widgets/qr_code_view.dart';
import 'package:neartalk/features/pairing/ui/widgets/qr_scanner_view.dart';
import 'package:neartalk/l10n/gen/app_localizations.dart';
import 'package:neartalk/shared/widgets/listening_preference_dialog.dart';
import 'package:neartalk/shared/widgets/notice_banner.dart';
import 'package:neartalk/shared/widgets/state_view.dart';
import 'package:neartalk/shared/window_size.dart';

/// Mutual QR pairing (FR-001, DP-006): one phone shows its code, the other
/// scans it, both compare the 15-digit code and confirm.
class PairingScreen extends StatefulWidget {
  const PairingScreen({
    super.key,
    required this.createViewModel,
    required this.onDone,
  });

  final PairingViewModel Function() createViewModel;
  final VoidCallback onDone;

  @override
  State<PairingScreen> createState() => _PairingScreenState();
}

class _PairingScreenState extends State<PairingScreen> {
  late final PairingViewModel _vm = widget.createViewModel();
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onHide: _vm.onHidden);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _vm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.pairingTitle)),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: _vm,
          builder: (context, _) => _Step(vm: _vm, onDone: widget.onDone),
        ),
      ),
    );
  }
}

/// The screen for one [PairingStep].
class _Step extends StatelessWidget {
  const _Step({required this.vm, required this.onDone});

  final PairingViewModel vm;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return switch (vm.step) {
      ChooseRole() => _ChooseRole(vm: vm),
      Scanning() => Column(
        children: [
          Expanded(
            child: QrScannerView(
              onScan: vm.onScanned,
              onCameraError: vm.onCameraError,
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(Spacing.lg),
            child: Text(l10n.pairingScanHint, textAlign: TextAlign.center),
          ),
        ],
      ),
      CameraUnavailable() => StateMessage(
        icon: Icons.no_photography_outlined,
        title: l10n.pairingCameraErrorTitle,
        message: l10n.pairingCameraErrorMessage,
        action: Wrap(
          spacing: Spacing.sm,
          alignment: WrapAlignment.center,
          children: [
            OutlinedButton(
              onPressed: vm.openSettings,
              child: Text(l10n.permissionActionSettings),
            ),
            FilledButton(onPressed: vm.rescan, child: Text(l10n.retry)),
          ],
        ),
      ),
      BadCode(:final incompatible) => StateMessage(
        icon: Icons.qr_code_2,
        title: incompatible
            ? l10n.pairingIncompatibleTitle
            : l10n.pairingInvalidTitle,
        message: incompatible
            ? l10n.pairingIncompatibleMessage
            : l10n.pairingInvalidMessage,
        action: FilledButton(onPressed: vm.rescan, child: Text(l10n.retry)),
      ),
      InviterBlocked() => StateMessage(
        icon: Icons.block,
        title: l10n.pairingBlockedTitle,
        message: l10n.pairingBlockedInviterMessage,
        action: FilledButton(onPressed: onDone, child: Text(l10n.close)),
      ),
      InProgress(:final state, :final hosting, :final otherDeviceTried) =>
        _Progress(
          vm: vm,
          state: state,
          hosting: hosting,
          otherDeviceTried: otherDeviceTried,
          onDone: onDone,
        ),
    };
  }
}

/// The screen for a [PairingState] of a pairing under way or ended.
class _Progress extends StatelessWidget {
  const _Progress({
    required this.vm,
    required this.state,
    required this.hosting,
    required this.otherDeviceTried,
    required this.onDone,
  });

  final PairingViewModel vm;
  final PairingState state;
  final bool hosting;
  final bool otherDeviceTried;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final retry = FilledButton(
      onPressed: vm.restart,
      child: Text(l10n.pairingRetry),
    );
    return switch (state) {
      Preparing() || Connecting() => _Busy(
        text: l10n.pairingConnecting,
        action: TextButton(onPressed: vm.cancel, child: Text(l10n.cancel)),
      ),
      Inviting(:final qrText) => _Invite(
        qrText: qrText,
        otherDeviceTried: otherDeviceTried,
        onCancel: vm.cancel,
      ),
      Verifying(:final sas, :final peerName, :final repairing) => _Verify(
        sas: sas,
        peerName: peerName,
        repairing: repairing,
        onMatch: vm.confirm,
        onMismatch: vm.cancel,
      ),
      AwaitingPeer() => _Busy(
        text: l10n.pairingWaiting,
        action: TextButton(onPressed: vm.cancel, child: Text(l10n.cancel)),
      ),
      Paired(:final contact) => StateMessage(
        icon: Icons.check_circle_outline,
        title: l10n.pairingDoneTitle,
        message: l10n.pairingDoneMessage(
          contact.alias.isEmpty ? l10n.contactUnnamed : contact.alias,
        ),
        action: _ConsentButton(vm: vm, contact: contact, onDone: onDone),
      ),
      PeerBlocked() => StateMessage(
        icon: Icons.block,
        title: l10n.pairingBlockedTitle,
        message: l10n.pairingPeerBlockedMessage,
        action: FilledButton(onPressed: onDone, child: Text(l10n.close)),
      ),
      Failed(:final reason) => StateMessage(
        icon: Icons.link_off,
        title: l10n.pairingFailedTitle,
        message: _failure(l10n, reason),
        action: reason == PairingFailure.incomplete
            ? FilledButton(onPressed: onDone, child: Text(l10n.close))
            : retry,
      ),
    };
  }

  String _failure(AppLocalizations l10n, PairingFailure reason) =>
      switch (reason) {
        PairingFailure.expired => l10n.pairingFailedExpired,
        PairingFailure.cancelled => l10n.pairingFailedCancelled,
        PairingFailure.peerCancelled => l10n.pairingFailedPeerCancelled,
        PairingFailure.timeout => l10n.pairingFailedTimeout,
        PairingFailure.unreachable =>
          hosting ? l10n.pairingFailedNoNetwork : l10n.pairingFailedUnreachable,
        PairingFailure.otherDevice => l10n.pairingFailedOtherDevice,
        PairingFailure.deviceIdCollision => l10n.pairingFailedCollision,
        PairingFailure.tooManyPending => l10n.pairingFailedTooManyPending,
        PairingFailure.storage => l10n.pairingFailedStorage,
        PairingFailure.protocol => l10n.pairingFailedProtocol,
        PairingFailure.incomplete => l10n.pairingFailedIncomplete,
      };
}

class _ConsentButton extends StatefulWidget {
  const _ConsentButton({
    required this.vm,
    required this.contact,
    required this.onDone,
  });

  final PairingViewModel vm;
  final Contact contact;
  final VoidCallback onDone;

  @override
  State<_ConsentButton> createState() => _ConsentButtonState();
}

class _ConsentButtonState extends State<_ConsentButton> {
  bool _asking = false;

  Future<void> _ask() async {
    if (_asking) return;
    setState(() => _asking = true);
    final l10n = AppLocalizations.of(context);
    final contact = widget.contact;
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => ListeningPreferenceDialog(
        name: contact.alias.isEmpty ? l10n.contactUnnamed : contact.alias,
        initialAlwaysListen: true,
        onSave: (alwaysListen) =>
            widget.vm.saveListeningPreference(contact, alwaysListen),
      ),
    );
    if (!mounted) return;
    setState(() => _asking = false);
    if (saved == true) widget.onDone();
  }

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: _asking ? null : _ask,
    child: Text(AppLocalizations.of(context).pairingDone),
  );
}

class _ChooseRole extends StatefulWidget {
  const _ChooseRole({required this.vm});

  final PairingViewModel vm;

  @override
  State<_ChooseRole> createState() => _ChooseRoleState();
}

class _ChooseRoleState extends State<_ChooseRole> {
  late final _name = TextEditingController(text: widget.vm.displayName);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return _Centered(
      children: [
        const Center(child: Beacon(icon: Icons.qr_code_2)),
        const SizedBox(height: Spacing.lg),
        Text(
          l10n.pairingIntro,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyLarge,
        ),
        const SizedBox(height: Spacing.xl),
        TextField(
          controller: _name,
          maxLength: 32,
          decoration: InputDecoration(
            labelText: l10n.pairingNameLabel,
            helperText: l10n.pairingNameHelper,
          ),
        ),
        const SizedBox(height: Spacing.xl),
        FilledButton.icon(
          onPressed: () => widget.vm.showCode(_name.text),
          icon: const Icon(Icons.qr_code),
          label: Text(l10n.pairingShowCode),
        ),
        const SizedBox(height: Spacing.md),
        OutlinedButton.icon(
          onPressed: () => widget.vm.startScan(_name.text),
          icon: const Icon(Icons.qr_code_scanner),
          label: Text(l10n.pairingScanCode),
        ),
      ],
    );
  }
}

class _Invite extends StatelessWidget {
  const _Invite({
    required this.qrText,
    required this.otherDeviceTried,
    required this.onCancel,
  });

  /// Big enough to scan from arm's length, small enough to fit (ADR-0011).
  static const double _qrMaxWidth = 320;

  final String qrText;
  final bool otherDeviceTried;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return _Centered(
      children: [
        if (otherDeviceTried) ...[
          NoticeBanner(
            tone: NoticeTone.warning,
            icon: Icons.warning_amber,
            message: l10n.pairingOtherDevice,
          ),
          const SizedBox(height: Spacing.lg),
        ],
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _qrMaxWidth),
            child: Card(
              color: theme.colorScheme.surfaceContainerHigh,
              child: Padding(
                padding: const EdgeInsets.all(Spacing.md),
                child: QrCodeView(
                  text: qrText,
                  semanticLabel: l10n.pairingQrLabel,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: Spacing.lg),
        Text(l10n.pairingInviteHint, textAlign: TextAlign.center),
        const SizedBox(height: Spacing.lg),
        TextButton(onPressed: onCancel, child: Text(l10n.cancel)),
      ],
    );
  }
}

class _Verify extends StatelessWidget {
  const _Verify({
    required this.sas,
    required this.peerName,
    required this.repairing,
    required this.onMatch,
    required this.onMismatch,
  });

  final String sas;
  final String peerName;
  final bool repairing;
  final VoidCallback onMatch;
  final VoidCallback onMismatch;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final groups = [for (var i = 0; i < 15; i += 3) sas.substring(i, i + 3)];
    return _Centered(
      children: [
        Semantics(
          header: true,
          child: Text(
            l10n.pairingVerifyTitle,
            style: theme.textTheme.titleLarge,
          ),
        ),
        const SizedBox(height: Spacing.sm),
        Text(
          l10n.pairingVerifyPeer(
            peerName.isEmpty ? l10n.contactUnnamed : peerName,
          ),
        ),
        const SizedBox(height: Spacing.xl),
        // TalkBack reads the code group by group (protocol v1 §4.4).
        Semantics(
          label: groups.join(', '),
          excludeSemantics: true,
          child: Card(
            color: theme.colorScheme.secondaryContainer,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: Spacing.lg,
                vertical: Spacing.xl,
              ),
              child: Wrap(
                alignment: WrapAlignment.center,
                spacing: Spacing.md,
                runSpacing: Spacing.sm,
                children: [
                  for (final group in groups)
                    Text(
                      group,
                      style: theme.textTheme.headlineMedium?.copyWith(
                        color: theme.colorScheme.onSecondaryContainer,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: Spacing.xl),
        Text(l10n.pairingVerifyMessage),
        if (repairing) ...[
          const SizedBox(height: Spacing.md),
          Text(l10n.pairingRepairing),
        ],
        const SizedBox(height: Spacing.xl),
        FilledButton(onPressed: onMatch, child: Text(l10n.pairingMatch)),
        const SizedBox(height: Spacing.md),
        OutlinedButton(
          onPressed: onMismatch,
          child: Text(l10n.pairingMismatch),
        ),
      ],
    );
  }
}

class _Busy extends StatelessWidget {
  const _Busy({required this.text, this.action});

  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => _Centered(
    children: [
      const Center(child: CircularProgressIndicator()),
      const SizedBox(height: Spacing.lg),
      Text(text, textAlign: TextAlign.center),
      if (action case final action?) ...[
        const SizedBox(height: Spacing.lg),
        action,
      ],
    ],
  );
}

/// A scrollable column, centered and capped at the reading width.
class _Centered extends StatelessWidget {
  const _Centered({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: maxContentWidth),
      child: ListView(
        shrinkWrap: true,
        padding: EdgeInsets.all(WindowSize.of(context).margin),
        children: children,
      ),
    ),
  );
}
