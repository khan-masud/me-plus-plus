import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/settings_tile.dart';
import '../../../../providers/auth_provider.dart';
import '../../../auth/presentation/screens/lock_screen.dart';
import '../../../auth/presentation/screens/pin_setup_screen.dart';

class SecuritySection extends ConsumerWidget {
  const SecuritySection({super.key});

  static final _autoLockOptions = {
    Duration.zero: 'Immediately',
    const Duration(minutes: 1): 'After 1 minute',
    const Duration(minutes: 5): 'After 5 minutes',
    const Duration(minutes: 15): 'After 15 minutes',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    final notifier = ref.read(authProvider.notifier);
    void say(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

    Future<void> setUpPin() =>
        Navigator.of(context).push(MaterialPageRoute<bool>(builder: (_) => const PinSetupScreen()));

    // The PIN itself is asked for, because a fingerprint alone should not be
    // enough to take the lock off.
    Future<bool> confirmPin(String reason) =>
        confirmIdentity(context, ref, reason: reason, allowBiometric: false);

    return SettingsSection(
      title: 'Security',
      icon: Icons.shield_outlined,
      children: [
        SettingsTile(
          icon: Icons.lock_outline_rounded,
          iconColor: AppColors.primary,
          title: 'App lock',
          subtitle: auth.isPinSet ? 'A PIN protects the app' : 'Anyone with this phone can open the app',
          value: auth.isPinSet,
          onChanged: (on) async {
            if (on) {
              await setUpPin();
            } else if (await confirmPin('Enter your PIN to turn the lock off')) {
              await notifier.removePin();
              if (context.mounted) say('PIN removed');
            }
          },
        ),
        if (auth.isPinSet) ...[
          SettingsTile(
            icon: Icons.password_rounded,
            iconColor: AppColors.purple,
            title: 'Change PIN',
            onTap: () async {
              if (await confirmPin('Enter your current PIN') && context.mounted) await setUpPin();
            },
          ),
          if (auth.biometricAvailable)
            SettingsTile(
              icon: Icons.fingerprint_rounded,
              iconColor: AppColors.teal,
              title: 'Fingerprint or face',
              subtitle: 'Unlock without typing the PIN',
              value: auth.biometricEnabled,
              onChanged: (on) async {
                if (!await notifier.setBiometricEnabled(on, 'Confirm to unlock Me++ this way') && context.mounted) {
                  say('Could not confirm your fingerprint or face');
                }
              },
            ),
          SettingsTile(
            icon: Icons.timer_outlined,
            iconColor: AppColors.orange,
            title: 'Lock when in the background',
            subtitle: _autoLockOptions[auth.autoLockAfter] ?? 'After ${auth.autoLockAfter.inMinutes} minutes',
            onTap: () async {
              final picked = await showDialog<Duration>(
                context: context,
                builder: (ctx) => SimpleDialog(
                  title: const Text('Lock when in the background'),
                  children: [
                    for (final option in _autoLockOptions.entries)
                      ListTile(
                        title: Text(option.value),
                        trailing: option.key == auth.autoLockAfter ? const Icon(Icons.check_rounded) : null,
                        onTap: () => Navigator.pop(ctx, option.key),
                      ),
                  ],
                ),
              );
              if (picked != null) await notifier.setAutoLockAfter(picked);
            },
          ),
          SettingsTile(
            icon: Icons.key_rounded,
            iconColor: AppColors.warning,
            title: 'New recovery code',
            subtitle: auth.hasRecoveryCode
                ? 'Replaces the code you saved before'
                : 'You have none. Without it a forgotten PIN cannot be reset',
            onTap: () async {
              if (!await confirmPin('Enter your PIN to create a code')) return;
              final code = await notifier.createRecoveryCode();
              if (context.mounted) await showRecoveryCode(context, code);
            },
          ),
        ],
      ],
    );
  }
}
