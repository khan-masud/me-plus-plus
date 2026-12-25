import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/tr.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/me_widgets.dart';
import '../../data/money_provider.dart';

/// Where the money of the month went, the biggest category first.
class MoneyChart extends ConsumerWidget {
  const MoneyChart({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final parts = ref.watch(categoryBreakdownProvider).valueOrNull ?? const [];
    if (parts.isEmpty) return const SizedBox.shrink();
    final me = context.me;
    final total = parts.fold(0.0, (sum, p) => sum + p.amount);
    final style = AppTypography.bodyMedium.copyWith(color: me.ink);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHead(tr('Spending by Category')),
        for (final p in parts)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: Text(tr(p.category), style: style.copyWith(fontWeight: FontWeight.w500))),
                    const SizedBox(width: 12),
                    Text(formatMoney(p.amount), style: style),
                    SizedBox(
                      width: MediaQuery.textScalerOf(context).scale(44),
                      child: Text(
                        '${(p.amount / total * 100).round()}%',
                        textAlign: TextAlign.right,
                        style: style.copyWith(color: me.mute),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 7),
                FractionallySizedBox(
                  widthFactor: (p.amount / parts.first.amount).clamp(.02, 1.0),
                  child: Container(
                    height: 8,
                    decoration: BoxDecoration(color: me.accent, borderRadius: BorderRadius.circular(4)),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
