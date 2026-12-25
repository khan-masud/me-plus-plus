import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/l10n/tr.dart';
import '../../../../core/providers/today_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/recurrence.dart';
import '../../../../core/widgets/me_widgets.dart';
import '../../data/debt_provider.dart';
import '../../../todo/data/due.dart' show dueLabel;
import '../../data/money_provider.dart';

TextStyle _small(BuildContext context) => AppTypography.bodyMedium.copyWith(fontSize: 14, color: context.me.mute);

/// What is left of the open month, with arrows to other months.
class LeftThisMonth extends ConsumerWidget {
  const LeftThisMonth({super.key, required this.menu});

  final Widget menu;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = context.me;
    final month = ref.watch(selectedMonthProvider);
    final stats = ref.watch(monthStatsProvider).valueOrNull;
    final now = DateTime.now();
    final name = DateFormat(month.year == now.year ? 'MMMM' : 'MMMM yyyy').format(month);
    void go(int by) => ref.read(selectedMonthProvider.notifier).state = DateTime(month.year, month.month + by);
    final mute = AppTypography.bodyMedium.copyWith(color: me.mute);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Semantics(header: true, child: Text(tr('Left in {0}', [name]), style: mute)),
            ),
            IconButton(
              icon: Icon(Icons.chevron_left_rounded, color: me.ink),
              tooltip: tr('Previous month'),
              onPressed: () => go(-1),
            ),
            IconButton(
              icon: Icon(Icons.chevron_right_rounded, color: me.ink),
              tooltip: tr('Next month'),
              onPressed: () => go(1),
            ),
            const SizedBox(width: 4),
            menu,
          ],
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            stats == null ? '' : formatMoney(stats.balance),
            style: AppTypography.displayLarge.copyWith(color: (stats?.balance ?? 0) < 0 ? me.bad : me.ink),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          stats == null ? '' : tr('{0} in, {1} out', [formatMoney(stats.income), formatMoney(stats.expense)]),
          style: mute,
        ),
      ],
    );
  }
}

class SafeToSpend extends ConsumerWidget {
  const SafeToSpend({super.key, required this.onSetBudget});

  final VoidCallback onSetBudget;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = context.me;
    final safe = ref.watch(safeToSpendProvider);
    final today = ref.watch(todayProvider);
    final end = DateTime(today.year, today.month + 1, 0);
    return Tile(
      color: me.soft,
      onTap: onSetBudget,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          Expanded(
            child: Text(
              safe == null
                  ? tr('Set a budget to see what you can spend each day.')
                  : tr('Safe to spend each day until {0}', [DateFormat.MMMMd().format(end)]),
              style: AppTypography.bodyMedium.copyWith(color: me.onSoft),
            ),
          ),
          const SizedBox(width: 12),
          if (safe == null)
            Icon(Icons.chevron_right_rounded, color: me.onSoft)
          else
            Text(
              formatMoney(safe.floorToDouble()),
              style: AppTypography.headingLarge.copyWith(color: me.onSoft),
            ),
        ],
      ),
    );
  }
}

/// Tapping a wallet shows only what went through it.
class WalletTiles extends ConsumerWidget {
  const WalletTiles({super.key, required this.onManage});

  final VoidCallback onManage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wallets = ref.watch(walletsProvider).valueOrNull ?? const <Wallet>[];
    final balances = ref.watch(walletBalancesProvider).valueOrNull ?? const <int, double>{};
    final selected = ref.watch(selectedWalletIdProvider);
    final me = context.me;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHead(tr('Wallets'), action: tr('Change'), onAction: onManage),
        LayoutBuilder(
          builder: (context, box) {
            final roomy = box.maxWidth >= 310 && MediaQuery.textScalerOf(context).scale(10) < 11.5;
            final columns = wallets.length == 2 || wallets.length == 4 || !roomy ? 2 : 3;
            final width = ((box.maxWidth - 8 * (columns - 1)) / columns).floorToDouble();
            return Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final w in wallets)
                  SizedBox(
                    width: width,
                    child: Semantics(
                      selected: selected == w.id,
                      button: true,
                      child: Tile(
                        color: selected == w.id ? me.soft : null,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        onTap: () =>
                            ref.read(selectedWalletIdProvider.notifier).state = selected == w.id ? null : w.id,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              tr(w.name),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: _small(context).copyWith(color: selected == w.id ? me.onSoft : null),
                            ),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                formatMoney(balances[w.id] ?? w.initialBalance),
                                style: AppTypography.labelLarge.copyWith(
                                  fontSize: 17,
                                  color: selected == w.id ? me.onSoft : me.ink,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// A bar for every day of this week. A tap shows the amount of that day.
class WeekBars extends ConsumerStatefulWidget {
  const WeekBars({super.key});

  @override
  ConsumerState<WeekBars> createState() => _WeekBarsState();
}

class _WeekBarsState extends ConsumerState<WeekBars> {
  int? _picked;

  @override
  Widget build(BuildContext context) {
    final me = context.me;
    final today = ref.watch(todayProvider);
    final spent = ref.watch(weekSpentProvider).valueOrNull ?? List.filled(7, 0.0);
    final most = spent.fold(1.0, math.max);
    final monday = addDays(today, 1 - today.weekday);
    final marked = _picked ?? today.weekday - 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHead(
          _picked == null ? tr('Spent this week') : DateFormat.EEEE().format(addDays(monday, _picked!)),
          trailing: Text(
            formatMoney(_picked == null ? spent.fold(0.0, (a, b) => a + b) : spent[_picked!]),
            style: AppTypography.labelLarge.copyWith(fontSize: 16, color: me.ink),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            for (final (i, amount) in spent.indexed)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: _picked == i,
                  label: '${DateFormat.EEEE().format(addDays(monday, i))}, ${formatMoney(amount)}',
                  excludeSemantics: true,
                  onTap: () => setState(() => _picked = _picked == i ? null : i),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _picked = _picked == i ? null : i);
                    },
                    child: Column(
                      children: [
                        SizedBox(
                          height: 92,
                          child: Align(
                            alignment: Alignment.bottomCenter,
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              margin: const EdgeInsets.symmetric(horizontal: 4),
                              height: math.max(6, amount / most * 92),
                              decoration: BoxDecoration(
                                color: amount == 0 ? me.fill : (i == marked ? me.accent : me.bar),
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        MediaQuery.withClampedTextScaling(
                          maxScaleFactor: 1.2,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              DateFormat.E().format(addDays(monday, i)),
                              style: AppTypography.bodySmall.copyWith(
                                color: i == marked ? me.ink : me.mute,
                                fontWeight: i == marked ? FontWeight.w600 : FontWeight.w400,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// The next recurring entries, which can be booked before their date.
class ComingUp extends ConsumerWidget {
  const ComingUp({super.key, required this.onAll});

  final VoidCallback onAll;

  Future<void> _book(BuildContext context, WidgetRef ref, RecurringRule rule) async {
    final messenger = ScaffoldMessenger.of(context);
    final db = ref.read(databaseProvider);
    final id = await db.payRecurringNow(rule);
    if (id == null) return;
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(
        content: Text(tr('{0} is added to today', [tr(rule.title)])),
        persist: false,
        action: SnackBarAction(label: tr('UNDO'), onPressed: () => db.undoPayRecurring(rule, id)),
      ));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rules = (ref.watch(recurringRulesProvider).valueOrNull ?? const <RecurringRule>[])
        .where((r) => r.isActive)
        .take(8)
        .toList();
    if (rules.isEmpty) return const SizedBox.shrink();
    final me = context.me;
    final now = DateTime.now();
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: pagePadding),
            child: SectionHead(tr('Coming up'), action: tr('All'), onAction: onAll),
          ),
          const SizedBox(height: 4),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: pagePadding),
            child: Row(
              children: [
                for (final (i, rule) in rules.indexed)
                  Container(
                    width: 156,
                    margin: EdgeInsets.only(left: i == 0 ? 0 : 8),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: me.fill, borderRadius: BorderRadius.circular(16)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Icon(categoryIcon(rule.category), size: 22, color: me.ink),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                dueLabel(startOfDay(rule.nextDate), now),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.right,
                                style: _small(context),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          tr(rule.title),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.bodyMedium.copyWith(color: me.ink),
                        ),
                        Text(
                          formatMoney(rule.amount),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.headingSmall.copyWith(color: me.ink),
                        ),
                        const SizedBox(height: 10),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: i == 0 ? me.accent : me.dot,
                            foregroundColor: i == 0 ? me.onAccent : me.ink,
                            minimumSize: const Size(0, 44),
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                          ),
                          onPressed: () => _book(context, ref, rule),
                          child: Text(
                            rule.type == 'income' ? tr('Mark as received') : tr('Mark as paid'),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The month's budget and those of the categories, with a mark for today.
class Budgets extends ConsumerWidget {
  const Budgets({super.key, required this.onMonthly, required this.onCategories});

  final VoidCallback onMonthly;
  final VoidCallback onCategories;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categories = ref.watch(categoryBudgetProgressListProvider).valueOrNull ?? const <CategoryBudgetStatus>[];
    final monthly = ref.watch(monthBudgetProvider).valueOrNull;
    if (categories.isEmpty && monthly == null) return const SizedBox.shrink();
    final spent = ref.watch(monthSpentProvider).valueOrNull ?? 0;
    final today = ref.watch(todayProvider);
    final month = ref.watch(selectedMonthProvider);
    final mark = month.year == today.year && month.month == today.month
        ? today.day / daysInMonth(today.year, today.month)
        : null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(pagePadding, 24, pagePadding, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHead(tr('Budget'), action: tr('Change'), onAction: onCategories),
          if (mark != null) Text(tr('The mark shows where you should be by today.'), style: _small(context)),
          if (monthly != null)
            _BudgetBar(
              name: tr('Whole month'),
              spent: spent,
              budget: monthly.budgetAmount,
              mark: mark,
              onTap: onMonthly,
            ),
          for (final c in categories)
            _BudgetBar(
              name: tr(c.category),
              spent: c.spentAmount,
              budget: c.budgetAmount,
              mark: mark,
              onTap: onCategories,
            ),
        ],
      ),
    );
  }
}

class _BudgetBar extends StatelessWidget {
  const _BudgetBar({
    required this.name,
    required this.spent,
    required this.budget,
    required this.mark,
    required this.onTap,
  });

  final String name;
  final double spent;
  final double budget;
  final double? mark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final me = context.me;
    final left = budget - spent;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    name,
                    style: AppTypography.bodyMedium.copyWith(color: me.ink, fontWeight: FontWeight.w500),
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  left < 0 ? tr('Over by {0}', [formatMoney(-left)]) : tr('{0} left', [formatMoney(left)]),
                  style: AppTypography.bodyMedium.copyWith(color: left < 0 ? me.bad : me.mute),
                ),
              ],
            ),
            const SizedBox(height: 5),
            SizedBox(
              height: 16,
              child: LayoutBuilder(
                builder: (context, box) => Stack(
                  alignment: Alignment.centerLeft,
                  children: [
                    Container(
                      height: 8,
                      decoration: BoxDecoration(color: me.fill, borderRadius: BorderRadius.circular(4)),
                    ),
                    Container(
                      height: 8,
                      width: box.maxWidth * (budget <= 0 ? 1 : (spent / budget).clamp(0.0, 1.0)),
                      decoration: BoxDecoration(
                        color: left < 0 ? me.bad : me.accent,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    if (mark != null)
                      Positioned(
                        left: (box.maxWidth * mark! - 3.5).clamp(0, box.maxWidth - 7),
                        child: Container(
                          width: 7,
                          height: 16,
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          color: me.bg,
                          child: DecoratedBox(
                            decoration: BoxDecoration(color: me.ink, borderRadius: BorderRadius.circular(2)),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Open debts, the ones that are due first on top.
class BetweenFriends extends ConsumerWidget {
  const BetweenFriends({super.key, required this.onAll});

  final VoidCallback onAll;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final open = (ref.watch(allDebtsProvider).valueOrNull ?? const <Debt>[]).where((d) => !d.isSettled).toList()
      ..sort((a, b) => (a.dueDate ?? DateTime(9999)).compareTo(b.dueDate ?? DateTime(9999)));
    if (open.isEmpty) return const SizedBox.shrink();
    final me = context.me;
    final now = DateTime.now();

    Future<void> settle(Debt debt) async {
      final messenger = ScaffoldMessenger.of(context);
      final db = ref.read(databaseProvider);
      await db.settleDebt(debt.id);
      messenger
        ..clearSnackBars()
        ..showSnackBar(SnackBar(
          content: Text(tr('Settled with {0}', [debt.personName])),
          persist: false,
          action: SnackBarAction(label: tr('UNDO'), onPressed: () => db.unsettleDebt(debt.id)),
        ));
    }

    final shown = open.take(4).toList();
    return Padding(
      padding: const EdgeInsets.fromLTRB(pagePadding, 24, pagePadding, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHead(tr('Between friends'), action: tr('All'), onAction: onAll),
          for (final (i, d) in shown.indexed)
            LineRow(
              onTap: onAll,
              last: i == shown.length - 1,
              child: Row(
                children: [
                  ExcludeSemantics(
                    child: Container(
                      width: 40,
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: d.type == 'given' ? me.soft : me.fill,
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        d.personName.characters.first.toUpperCase(),
                        style: AppTypography.labelLarge.copyWith(color: d.type == 'given' ? me.onSoft : me.ink),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          d.type == 'given'
                              ? tr('{0} owes you {1}', [d.personName, formatMoney(d.amount - d.paidAmount)])
                              : tr('You owe {0} {1}', [d.personName, formatMoney(d.amount - d.paidAmount)]),
                          style: AppTypography.bodyLarge.copyWith(color: me.ink, fontWeight: FontWeight.w500),
                        ),
                        Text(
                          d.dueDate == null
                              ? tr('No date')
                              : d.dueDate!.isBefore(startOfDay(now))
                                  ? tr('Late, {0}', [dueLabel(startOfDay(d.dueDate!), now)])
                                  : tr('Due {0}', [dueLabel(startOfDay(d.dueDate!), now)]),
                          style: _small(context).copyWith(
                            color: d.dueDate != null && d.dueDate!.isBefore(startOfDay(now)) ? me.bad : null,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: me.fill,
                      foregroundColor: me.ink,
                      minimumSize: const Size(44, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                    ),
                    onPressed: () => settle(d),
                    child: Text(d.type == 'given' ? tr('Got it') : tr('Paid')),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class TransactionRow extends StatelessWidget {
  const TransactionRow(this.transaction, {super.key, required this.onTap, this.last = false});

  final Transaction transaction;
  final VoidCallback onTap;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final me = context.me;
    final t = transaction;
    final income = t.type == 'income';
    final note = t.note?.trim() ?? '';
    final category = tr(t.category);
    final title = tr(t.title);
    final detail = [if (category != title) category, if (note.isNotEmpty) note].join(', ');
    return LineRow(
      onTap: onTap,
      last: last,
      child: Row(
        children: [
          Icon(categoryIcon(t.category), size: 22, color: me.ink),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.bodyLarge.copyWith(color: me.ink, fontWeight: FontWeight.w500),
                ),
                if (detail.isNotEmpty)
                  Text(detail, maxLines: 1, overflow: TextOverflow.ellipsis, style: _small(context)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(
            formatMoney(income ? t.amount : -t.amount, plus: true),
            style: AppTypography.labelLarge.copyWith(fontSize: 16, color: income ? me.good : me.ink),
          ),
        ],
      ),
    );
  }
}
