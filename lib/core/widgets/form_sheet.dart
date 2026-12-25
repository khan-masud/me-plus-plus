import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import '../l10n/tr.dart';

Future<T?> showFormSheet<T>(BuildContext context, Widget sheet) => showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => sheet,
    );

/// The frame shared by bottom sheets: rounded top, title row, scrolling body
/// that stays above the keyboard.
class FormSheet extends StatelessWidget {
  const FormSheet({super.key, required this.title, required this.children, this.actions = const [], this.subtitle});

  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: context.me.sheet,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 16, 20, MediaQuery.viewInsetsOf(context).bottom),
        child: SingleChildScrollView(
          padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: AppTypography.headingMedium.copyWith(color: scheme.onSurface, fontWeight: FontWeight.w600),
                        ),
                        if (subtitle != null)
                          Text(subtitle!, style: AppTypography.bodySmall.copyWith(color: scheme.onSurfaceVariant)),
                      ],
                    ),
                  ),
                  ...actions,
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    tooltip: tr('Close'),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ...children,
            ],
          ),
        ),
      ),
    );
  }
}

class SheetLabel extends StatelessWidget {
  const SheetLabel(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                text,
                style: AppTypography.bodySmall.copyWith(color: context.me.mute, fontSize: 14),
              ),
            ),
            if (trailing != null) trailing!,
          ],
        ),
      );
}
