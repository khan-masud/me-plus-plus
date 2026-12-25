import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/me_widgets.dart';
import '../../data/money_provider.dart';
import '../../../../core/l10n/tr.dart';

/// Everything that is added by itself: when it comes next, pause and delete.
class RecurringScreen extends ConsumerWidget {
  const RecurringScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rules = ref.watch(recurringRulesProvider).valueOrNull;
    final wallets = {for (final w in ref.watch(walletsProvider).valueOrNull ?? const <Wallet>[]) w.id: tr(w.name)};
    final me = context.me;
    final small = AppTypography.bodyMedium.copyWith(fontSize: 14, color: me.mute);
    return Scaffold(
      appBar: AppBar(title: Text(tr('Recurring'))),
      body: rules == null
          ? const Center(child: CircularProgressIndicator())
          : rules.isEmpty
              ? EmptyNote(
                  title: tr('Nothing repeats yet'),
                  text: tr('Turn on "Recurring" when you add a salary, rent or subscription.'),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(pagePadding, 0, pagePadding, 40),
                  children: [
                    for (final rule in rules)
                      SwipeToDelete(
                        id: rule.id,
                        confirm: () => _delete(context, ref, rule),
                        onDelete: () {},
                        child: LineRow(
                          child: Row(
                            children: [
                              Icon(categoryIcon(rule.category), color: me.mute),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      rule.title,
                                      style: AppTypography.bodyLarge.copyWith(
                                        color: rule.isActive ? me.ink : me.mute,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                    Text(
                                      '${formatMoney(rule.type == 'income' ? rule.amount : -rule.amount, plus: true)} '
                                      '${_every(rule.pattern)}',
                                      style: small.copyWith(color: rule.isActive ? me.ink : me.mute),
                                    ),
                                    Text(
                                      [
                                        rule.isActive
                                            ? tr('Next: {0}', [DateFormat.yMMMd().format(rule.nextDate)])
                                            : tr('Paused'),
                                        if (wallets[rule.walletId] case final wallet?) wallet,
                                      ].join('  '),
                                      style: small,
                                    ),
                                  ],
                                ),
                              ),
                              Semantics(
                                label: tr('{0} active', [rule.title]),
                                child: Switch(
                                  value: rule.isActive,
                                  onChanged: (on) => ref.read(databaseProvider).setRecurringRuleActive(rule.id, on),
                                ),
                              ),
                              IconButton(
                                icon: Icon(Icons.delete_outline_rounded, color: me.mute),
                                tooltip: tr('Stop and delete'),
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
        'daily' => tr('every day'),
        'weekly' => tr('every week'),
        'monthly' => tr('every month'),
        'yearly' => tr('every year'),
        _ => pattern,
      };

  Future<bool> _delete(BuildContext context, WidgetRef ref, RecurringRule rule) async {
    final db = ref.read(databaseProvider);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Stop "{0}"?', [rule.title])),
        content: Text(tr('No new entries will be added. The ones you already have stay.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Stop'))),
        ],
      ),
    );
    if (ok != true) return false;
    await db.deleteRecurringRule(rule.id);
    return true;
  }
}
