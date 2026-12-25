import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/l10n/tr.dart';
import '../../../../core/providers/today_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/recurrence.dart';
import '../../../../core/widgets/delete_with_undo.dart';
import '../../../../core/widgets/form_sheet.dart';
import '../../../../core/widgets/me_widgets.dart';
import '../../../../core/widgets/notice.dart';
import '../../../todo/data/due.dart' show dueLabel;
import '../../data/money_export_service.dart';
import '../../data/money_provider.dart';
import '../widgets/add_transaction_sheet.dart';
import '../widgets/calculator_dialog.dart';
import '../widgets/cashflow_trend_chart.dart';
import '../widgets/category_budget_sheet.dart';
import '../widgets/manage_wallets_sheet.dart';
import '../widgets/money_chart.dart';
import '../widgets/money_sections.dart';
import '../widgets/transfer_sheet.dart';
import 'debts_screen.dart';
import 'recurring_screen.dart';

class MoneyScreen extends ConsumerStatefulWidget {
  const MoneyScreen({super.key});

  @override
  ConsumerState<MoneyScreen> createState() => _MoneyScreenState();
}

class _MoneyScreenState extends ConsumerState<MoneyScreen> {
  final _search = TextEditingController();
  bool _searching = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _push(Widget screen) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));

  Future<void> _export() async {
    final transactions = ref.read(monthTransactionsProvider).valueOrNull ?? const [];
    if (transactions.isEmpty) return showNotice(context, tr('No transactions to export for this month'));
    await MoneyExportService.exportAndShareCsv(
      transactions: transactions,
      month: ref.read(selectedMonthProvider),
      wallets: ref.read(walletsProvider).valueOrNull ?? const [],
    );
  }

  Future<void> _edit(Transaction transaction) async {
    if (!await _canChange(transaction) || !mounted) return;
    await showFormSheet<void>(context, AddTransactionSheet(transaction: transaction));
  }

  /// Changing a debt's entry here would leave the debt and the wallet
  /// disagreeing.
  Future<bool> _canChange(Transaction transaction) async {
    if (!await ref.read(databaseProvider).isDebtTransaction(transaction.id)) return true;
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(tr('This entry belongs to a debt. Change it there.')),
          persist: false,
          action: SnackBarAction(label: tr('OPEN DEBTS'), onPressed: () => _push(const DebtsScreen())),
        ),
      );
    }
    return false;
  }

  void _setMonthlyBudget() => showDialog<void>(context: context, builder: (_) => const MonthlyBudgetDialog());

  void _closeSearch() {
    _search.clear();
    ref.read(transactionSearchProvider.notifier).state = '';
    setState(() => _searching = false);
  }

  @override
  Widget build(BuildContext context) {
    final me = context.me;
    final today = ref.watch(todayProvider);
    final month = ref.watch(selectedMonthProvider);
    final thisMonth = month.year == today.year && month.month == today.month;
    final shown = ref.watch(filteredTransactionsProvider);
    final filter = ref.watch(transactionTypeFilterProvider);

    final list = shown.valueOrNull ?? const <Transaction>[];
    // A heading for every day, then its entries.
    final rows = <Object>[];
    for (final t in list) {
      final day = startOfDay(t.date);
      if (rows.isEmpty || startOfDay((rows.last as Transaction).date) != day) rows.add(day);
      rows.add(t);
    }

    Widget section(Widget child, {double gap = 24}) => SliverPadding(
          padding: EdgeInsets.fromLTRB(pagePadding, gap, pagePadding, 0),
          sliver: SliverToBoxAdapter(child: child),
        );

    return Scaffold(
      body: SafeArea(
        child: CustomScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            section(
              gap: 12,
              LeftThisMonth(
                menu: _MoneyMenu(
                  onSelected: (choice) => switch (choice) {
                    _Choice.transfer => showFormSheet<void>(context, const TransferSheet()),
                    _Choice.recurring => _push(const RecurringScreen()),
                    _Choice.debts => _push(const DebtsScreen()),
                    _Choice.budget => _setMonthlyBudget(),
                    _Choice.categoryBudgets => showFormSheet<void>(context, const CategoryBudgetSheet()),
                    _Choice.calculator =>
                      showDialog<void>(context: context, builder: (_) => const CalculatorDialog()),
                    _Choice.export => _export(),
                  },
                ),
              ),
            ),
            if (thisMonth) section(gap: 18, SafeToSpend(onSetBudget: _setMonthlyBudget)),
            section(
              WalletTiles(onManage: () => showFormSheet<void>(context, const ManageWalletsSheet())),
              gap: 16,
            ),
            if (thisMonth) section(const WeekBars()),
            if (thisMonth) SliverToBoxAdapter(child: ComingUp(onAll: () => _push(const RecurringScreen()))),
            SliverToBoxAdapter(
              child: Budgets(
                onMonthly: _setMonthlyBudget,
                onCategories: () => showFormSheet<void>(context, const CategoryBudgetSheet()),
              ),
            ),
            if (thisMonth) SliverToBoxAdapter(child: BetweenFriends(onAll: () => _push(const DebtsScreen()))),
            section(
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SectionHead(
                    thisMonth ? tr('Recent') : DateFormat('MMMM yyyy').format(month),
                    trailing: IconButton(
                      icon: Icon(_searching ? Icons.close_rounded : Icons.search_rounded, color: me.mute),
                      tooltip: _searching ? tr('Close search') : tr('Search transactions...'),
                      onPressed: () => _searching ? _closeSearch() : setState(() => _searching = true),
                    ),
                  ),
                  if (_searching)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: TextField(
                        controller: _search,
                        autofocus: true,
                        onChanged: (v) => ref.read(transactionSearchProvider.notifier).state = v,
                        decoration: InputDecoration(hintText: tr('Search transactions...')),
                      ),
                    ),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final (value, label) in [
                        (TransactionTypeFilter.all, tr('All')),
                        (TransactionTypeFilter.expense, tr('Expense')),
                        (TransactionTypeFilter.income, tr('Income')),
                      ])
                        ChoiceChip(
                          label: Text(label),
                          selected: filter == value,
                          onSelected: (_) => ref.read(transactionTypeFilterProvider.notifier).state = value,
                        ),
                    ],
                  ),
                  if (shown.hasError)
                    EmptyNote(title: tr('Could not load transactions'))
                  else if (shown.hasValue && list.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Text(
                        _search.text.trim().isEmpty
                            ? tr('Nothing yet. Tap + to add what you spend or earn.')
                            : tr('Nothing found'),
                        style: AppTypography.bodyMedium.copyWith(color: me.mute),
                      ),
                    ),
                ],
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: pagePadding),
              sliver: SliverList.builder(
                itemCount: rows.length,
                itemBuilder: (context, i) {
                  final row = rows[i];
                  if (row is DateTime) {
                    return Padding(
                      padding: const EdgeInsets.only(top: 14, bottom: 2),
                      child: Text(
                        dueLabel(row, today),
                        style: AppTypography.bodyMedium.copyWith(fontSize: 14, color: me.mute),
                      ),
                    );
                  }
                  final t = row as Transaction;
                  return Dismissible(
                    key: ValueKey(t.id),
                    direction: DismissDirection.endToStart,
                    background: Container(
                      color: me.bad,
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.only(right: 20),
                      child: Icon(Icons.delete_outline_rounded, color: me.onAccent),
                    ),
                    confirmDismiss: (_) => _canChange(t),
                    onDismissed: (_) => deleteWithUndo(
                      context,
                      ref,
                      type: 'transaction',
                      id: t.id,
                      title: t.title,
                      message: tr('Transaction deleted'),
                      delete: (db) => db.deleteTransaction(t.id),
                    ),
                    child: TransactionRow(
                      t,
                      onTap: () => _edit(t),
                      last: i == rows.length - 1 || rows[i + 1] is DateTime,
                    ),
                  );
                },
              ),
            ),
            section(const MoneyChart()),
            section(const CashflowTrendChart()),
            const SliverToBoxAdapter(child: SizedBox(height: 28)),
          ],
        ),
      ),
    );
  }
}

enum _Choice { transfer, recurring, debts, budget, categoryBudgets, calculator, export }

class _MoneyMenu extends StatelessWidget {
  const _MoneyMenu({required this.onSelected});

  final ValueChanged<_Choice> onSelected;

  @override
  Widget build(BuildContext context) => PopupMenuButton<_Choice>(
        tooltip: tr('Money tools'),
        onSelected: onSelected,
        icon: Icon(Icons.more_horiz_rounded, color: context.me.ink),
        style: IconButton.styleFrom(backgroundColor: context.me.fill, fixedSize: const Size.square(44)),
        itemBuilder: (_) => [
          for (final (value, icon, label) in [
            (_Choice.transfer, Icons.swap_horiz_rounded, tr('Transfer')),
            (_Choice.recurring, Icons.repeat_rounded, tr('Recurring')),
            (_Choice.debts, Icons.handshake_outlined, tr('Debts')),
            (_Choice.budget, Icons.savings_outlined, tr('Set Monthly Budget')),
            (_Choice.categoryBudgets, Icons.donut_small_outlined, tr('Category budgets')),
            (_Choice.calculator, Icons.calculate_outlined, tr('Calculator')),
            (_Choice.export, Icons.file_download_outlined, tr('Export CSV Statement')),
          ])
            PopupMenuItem(
              value: value,
              child: Row(children: [Icon(icon, size: 22), const SizedBox(width: 14), Flexible(child: Text(label))]),
            ),
        ],
      );
}

class MonthlyBudgetDialog extends ConsumerStatefulWidget {
  const MonthlyBudgetDialog({super.key});

  @override
  ConsumerState<MonthlyBudgetDialog> createState() => _MonthlyBudgetDialogState();
}

class _MonthlyBudgetDialogState extends ConsumerState<MonthlyBudgetDialog> {
  late final _month = ref.read(selectedMonthProvider);
  late final _budget = ref.read(monthBudgetProvider).valueOrNull;
  late final _amount = TextEditingController(text: _budget == null ? '' : editableAmount(_budget.budgetAmount));

  String get _key => '${_month.year}-${_month.month.toString().padLeft(2, '0')}';

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _save() {
    final amount = parseAmount(_amount.text);
    if (amount == null || amount <= 0) return showNotice(context, tr('Enter an amount'));
    ref.read(databaseProvider).setBudget(_key, amount);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(tr('Monthly Budget — {0}', [DateFormat('MMMM yyyy').format(_month)])),
        content: TextField(
          controller: _amount,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onSubmitted: (_) => _save(),
          decoration: InputDecoration(hintText: tr('Enter budget amount'), prefixText: '$currencySymbol '),
        ),
        actions: [
          if (_budget != null)
            TextButton(
              style: TextButton.styleFrom(foregroundColor: context.me.bad),
              onPressed: () {
                ref.read(databaseProvider).deleteBudget(_key);
                Navigator.pop(context);
              },
              child: Text(tr('Remove budget')),
            ),
          TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Cancel'))),
          FilledButton(onPressed: _save, child: Text(tr('Save'))),
        ],
      );
}
