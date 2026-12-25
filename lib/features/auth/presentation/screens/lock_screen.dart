import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../providers/auth_provider.dart';
import '../widgets/pin_pad.dart';
import '../../../../core/l10n/tr.dart';

/// Asks for the PIN (or a fingerprint).
///
/// Used as the app lock, and with [onVerified] to confirm an action inside the
/// already unlocked app.
class LockScreen extends ConsumerStatefulWidget {
  const LockScreen({super.key, this.onVerified, this.reason, this.allowBiometric = true});

  final VoidCallback? onVerified;
  final String? reason;
  final bool allowBiometric;

  @override
  ConsumerState<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<LockScreen> {
  Timer? _ticker;
  bool _isError = false;

  bool get _isConfirmation => widget.onVerified != null;

  @override
  void initState() {
    super.initState();
    _startTickerIfLocked();
    WidgetsBinding.instance.addPostFrameCallback((_) => _tryBiometrics());
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  void _startTickerIfLocked() {
    _ticker?.cancel();
    if (!ref.read(authProvider).isLocked) return;
    _ticker = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!ref.read(authProvider).isLocked) {
        timer.cancel();
        _isError = false;
      }
      setState(() {});
    });
  }

  Future<void> _tryBiometrics() async {
    final auth = ref.read(authProvider);
    if (!widget.allowBiometric || !auth.biometricEnabled || !auth.biometricAvailable || auth.isLocked) return;
    final ok = await ref.read(authProvider.notifier).unlockWithBiometrics(widget.reason ?? tr('Unlock Me++'));
    if (ok) widget.onVerified?.call();
  }

  Future<void> _verify(String pin) async {
    setState(() => _isError = false);
    final ok = await ref.read(authProvider.notifier).verifyPin(pin);
    if (!mounted) return;
    if (ok) {
      widget.onVerified?.call();
      return;
    }
    HapticFeedback.heavyImpact();
    setState(() => _isError = true);
    _startTickerIfLocked();
  }

  Future<void> _forgotPin() async {
    final hasCode = ref.read(authProvider).hasRecoveryCode;
    if (!hasCode) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(tr('No recovery code')),
          content: Text(
            tr('A recovery code was not created for this PIN, so it cannot be reset here.\n\n') +
            tr('If you cannot remember the PIN, clear the data of Me++ in your phone settings and restore a backup file.'),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('OK')))],
        ),
      );
      return;
    }
    final recovered = await showDialog<bool>(context: context, builder: (_) => const _RecoveryDialog());
    if (!mounted) return;
    if (recovered == true) {
      if (_isConfirmation) Navigator.of(context).pop(false);
    } else {
      setState(() {});
      _startTickerIfLocked();
    }
  }

  String _format(Duration d) {
    final seconds = d.inSeconds + 1;
    return seconds >= 60 ? '${seconds ~/ 60}m ${seconds % 60}s' : '${seconds}s';
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final locked = auth.isLocked;
    ref.listen(authProvider.select((s) => s.biometricAvailable), (_, available) {
      if (available) _tryBiometrics();
    });

    final String message;
    if (locked) {
      message = tr('Too many attempts. Try again in {0}', [_format(auth.lockRemaining)]);
    } else if (_isError) {
      final left = auth.remainingAttempts;
      message = tr('Wrong PIN. {0} {1} left', [left, left == 1 ? 'try' : 'tries']);
    } else {
      message = widget.reason ?? tr('Enter your PIN to continue');
    }

    return PinPadLayout(
      icon: Icons.lock_outline_rounded,
      title: _isConfirmation ? tr('Confirm it is you') : 'Me++',
      message: message,
      isError: _isError || locked,
      enabled: !locked,
      onCompleted: _verify,
      onBack: _isConfirmation ? () => Navigator.of(context).pop(false) : null,
      onBiometric: widget.allowBiometric && auth.biometricEnabled && auth.biometricAvailable && !locked
          ? _tryBiometrics
          : null,
      footer: TextButton(onPressed: _forgotPin, child: Text(tr('Forgot PIN?'))),
    );
  }
}

/// Asks for the PIN before a sensitive action. True when there is no PIN.
Future<bool> confirmIdentity(
  BuildContext context,
  WidgetRef ref, {
  required String reason,
  bool allowBiometric = true,
}) async {
  final auth = ref.read(authProvider);
  if (!auth.isLoading && !auth.isPinSet) return true;
  final result = await Navigator.of(context).push<bool>(MaterialPageRoute(
    fullscreenDialog: true,
    builder: (ctx) => LockScreen(
      reason: reason,
      allowBiometric: allowBiometric,
      onVerified: () => Navigator.of(ctx).pop(true),
    ),
  ));
  return result ?? false;
}

class _RecoveryDialog extends ConsumerStatefulWidget {
  const _RecoveryDialog();

  @override
  ConsumerState<_RecoveryDialog> createState() => _RecoveryDialogState();
}

class _RecoveryDialogState extends ConsumerState<_RecoveryDialog> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final ok = await ref.read(authProvider.notifier).recoverWithCode(_controller.text);
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context, true);
    } else {
      setState(() => _error =
          ref.read(authProvider).isLocked ? tr('Too many attempts. Wait and try again.') : tr('That code is not right.'));
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(tr('Enter recovery code')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(tr('This removes the PIN. You can set a new one in Settings.')),
            const SizedBox(height: 16),
            TextField(
              controller: _controller,
              autofocus: true,
              textCapitalization: TextCapitalization.characters,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(labelText: 'XXXX-XXXX-XXXX', errorText: _error),
              onSubmitted: (_) => _submit(),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(tr('Cancel'))),
          FilledButton(onPressed: _submit, child: Text(tr('Remove PIN'))),
        ],
      );
}
