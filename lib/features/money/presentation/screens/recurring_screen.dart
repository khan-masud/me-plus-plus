import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/money.dart';
import '../../data/money_provider.dart';

/// Everything that is added by itself: when it comes next, pause and delete.
class RecurringScreen extends ConsumerWidget {
  const RecurringScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rules = ref.watch(recurringRulesProvider).valueOrNull;
    final wallets = {for (final w in ref.watch(walletsProvider).valueOrNull ?? const <Wallet>[]) w.id: w.name};
    return Scaffold(
      appBar: AppBar(title: const Text('Recurring')),
      body: rules == null
          ? const Center(child: CircularProgressIndicator())
          : rules.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(32),
                    child: Text(
                      'Nothing repeats yet.\nTurn on "Recurring" when you add a salary, rent or subscription.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    for (final rule in rules)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
                          child: Row(
                            children: [
                              Icon(
                                categoryIcon(rule.category),
                                color: rule.type == 'income' ? AppColors.success : AppColors.error,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(rule.title, style: AppTypography.labelLarge),
                                    Text(
                                      '${formatMoney(rule.type == 'income' ? rule.amount : -rule.amount, plus: true)}'
                                      ' · ${_every(rule.pattern)}'
                                      '${rule.walletId == null ? '' : ' · ${wallets[rule.walletId] ?? ''}'}',
                                      style: AppTypography.bodySmall,
                                    ),
                                    Text(
                                      rule.isActive ? 'Next: ${DateFormat('d MMM yyyy').format(rule.nextDate)}' : 'Paused',
                                      style: AppTypography.bodySmall
                                          .copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                                    ),
                                  ],
                                ),
                              ),
                              Semantics(
                                label: '${rule.title} active',
                                child: Switch(
                                  value: rule.isActive,
                                  onChanged: (on) => ref.read(databaseProvider).setRecurringRuleActive(rule.id, on),
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline_rounded),
                                tooltip: 'Stop and delete',
                                onPressed: () => _delete(context, ref, rule),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
    );
  }

  static String _every(String pattern) => switch (pattern) {
        'daily' => 'every day',
        'weekly' => 'every week',
        'monthly' => 'every month',
        'yearly' => 'every year',
        _ => pattern,
      };

  Future<void> _delete(BuildContext context, WidgetRef ref, RecurringRule rule) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Stop "${rule.title}"?'),
        content: const Text('No new entries will be added. The ones you already have stay.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Stop')),
        ],
      ),
    );
    if (ok == true) await ref.read(databaseProvider).deleteRecurringRule(rule.id);
  }
}
