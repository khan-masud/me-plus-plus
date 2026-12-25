import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_typography.dart';
import '../../../../providers/auth_provider.dart';
import '../widgets/pin_pad.dart';
import '../../../../core/l10n/tr.dart';

/// Creates or replaces the PIN, then shows its recovery code.
class PinSetupScreen extends ConsumerStatefulWidget {
  const PinSetupScreen({super.key});

  @override
  ConsumerState<PinSetupScreen> createState() => _PinSetupScreenState();
}

class _PinSetupScreenState extends ConsumerState<PinSetupScreen> {
  String? _first;
  bool _mismatch = false;

  Future<void> _onCompleted(String pin) async {
    final first = _first;
    if (first == null) {
      // Leaves the fourth dot visible for a moment.
      await Future<void>.delayed(const Duration(milliseconds: 200));
      if (mounted) {
        setState(() {
          _first = pin;
          _mismatch = false;
        });
      }
      return;
    }
    if (first != pin) {
      HapticFeedback.heavyImpact();
      setState(() {
        _first = null;
        _mismatch = true;
      });
      return;
    }
    final auth = ref.read(authProvider.notifier);
    await auth.setPin(pin);
    final code = await auth.createRecoveryCode();
    if (!mounted) return;
    await showRecoveryCode(context, code);
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final confirming = _first != null;
    return PinPadLayout(
      icon: confirming ? Icons.verified_user_outlined : Icons.lock_outline_rounded,
      title: confirming ? tr('Confirm your PIN') : tr('Create a PIN'),
      message: _mismatch
          ? tr('The PINs did not match. Start again.')
          : confirming
              ? tr('Enter the same 4 digits again')
              : tr('Choose a 4-digit PIN to protect your data'),
      isError: _mismatch,
      onCompleted: _onCompleted,
      onBack: () => Navigator.of(context).pop(false),
    );
  }
}

Future<void> showRecoveryCode(BuildContext context, String code) => showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Save your recovery code')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(tr('If you forget the PIN, this code is the only way back in. It is shown only once. ') +
                tr('Write it down and keep it away from this phone.')),
            const SizedBox(height: 16),
            Center(child: SelectableText(code, style: AppTypography.headingMedium.copyWith(letterSpacing: 1))),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Clipboard.setData(ClipboardData(text: code)),
            child: Text(tr('Copy')),
          ),
          FilledButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('I saved it'))),
        ],
      ),
    );
