import 'package:flutter/material.dart';

import '../theme/app_typography.dart';
import '../theme/app_colors.dart';
import 'me_widgets.dart';

class SettingsTile extends StatelessWidget {
  const SettingsTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.value,
    this.onChanged,
  });

  final IconData icon;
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
    final leading = Icon(icon, color: context.me.ink, size: 22);
    final titleText = Text(
      title,
      style: AppTypography.bodyLarge.copyWith(color: context.me.ink, fontWeight: FontWeight.w500),
    );
    final subtitleText = subtitle == null
        ? null
        : Text(subtitle!, style: AppTypography.bodySmall.copyWith(color: theme.colorScheme.onSurfaceVariant));
    const padding = EdgeInsets.symmetric(vertical: 2);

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

/// [SettingsTile]s under a heading, with hairlines between them.
class SettingsSection extends StatelessWidget {
  const SettingsSection({super.key, required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionHead(title),
            for (final (i, child) in children.indexed) ...[
              if (i > 0) Divider(height: 1, indent: 38, color: context.me.line),
              child,
            ],
          ],
        ),
      );
}
