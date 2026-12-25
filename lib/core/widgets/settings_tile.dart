import 'package:flutter/material.dart';

import '../theme/app_typography.dart';
import 'app_card.dart';

class SettingsTile extends StatelessWidget {
  const SettingsTile({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.value,
    this.onChanged,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  /// Together these make the whole row a switch.
  final bool? value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final leading = Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(color: iconColor.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
      child: Icon(icon, color: iconColor, size: 20),
    );
    final titleText = Text(
      title,
      style: AppTypography.labelLarge.copyWith(color: theme.colorScheme.onSurface, fontWeight: FontWeight.w600),
    );
    final subtitleText = subtitle == null
        ? null
        : Text(subtitle!, style: AppTypography.bodySmall.copyWith(color: theme.colorScheme.onSurfaceVariant));
    const padding = EdgeInsets.symmetric(horizontal: 16, vertical: 2);

    return Material(
      color: Colors.transparent,
      child: value != null
          ? SwitchListTile(
              value: value!,
              onChanged: onChanged,
              contentPadding: padding,
              secondary: leading,
              title: titleText,
              subtitle: subtitleText,
            )
          : ListTile(
              onTap: onTap,
              contentPadding: padding,
              leading: leading,
              title: titleText,
              subtitle: subtitleText,
              trailing: trailing ??
                  (onTap == null
                      ? null
                      : Icon(Icons.chevron_right_rounded, size: 20, color: theme.colorScheme.onSurfaceVariant)),
            ),
    );
  }
}

/// A labelled card of [SettingsTile]s.
class SettingsSection extends StatelessWidget {
  const SettingsSection({super.key, required this.title, required this.icon, required this.children});

  final String title;
  final IconData icon;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 10),
            child: Row(
              children: [
                Icon(icon, size: 15, color: colors.primary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    title,
                    style: AppTypography.labelMedium.copyWith(color: colors.primary, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (final (i, child) in children.indexed) ...[
                  if (i > 0) Divider(height: 1, indent: 56, color: colors.outline.withValues(alpha: 0.4)),
                  child,
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
