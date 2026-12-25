import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/database_provider.dart';
import '../../../core/providers/today_provider.dart';
import '../../../core/utils/money.dart';
import '../../../core/utils/recurrence.dart';

export '../../../core/utils/money.dart';

// Expense categories
const List<String> expenseCategories = [
  'Food', 'Transport', 'Shopping', 'Bills',
  'Health', 'Education', 'Entertainment',
  'Debt Given', 'Debt Repaid', 'Other',
];

// Income categories
const List<String> incomeCategories = [
  'Salary', 'Freelance', 'Gift',
  'Debt Received', 'Debt Settled', 'Other',
];

// Clean Material Outline Category Icons (100% Emoji-Free)
const Map<String, IconData> categoryMaterialIcons = {
  'Food': Icons.restaurant_outlined,
  'Transport': Icons.directions_car_outlined,
  'Shopping': Icons.shopping_bag_outlined,
  'Bills': Icons.receipt_long_outlined,
  'Health': Icons.medical_services_outlined,
  'Education': Icons.school_outlined,
  'Entertainment': Icons.sports_esports_outlined,
  'Salary': Icons.account_balance_wallet_outlined,
  'Freelance': Icons.laptop_mac_outlined,
  'Gift': Icons.card_giftcard_outlined,
  'Debt Given': Icons.arrow_outward_rounded,
  'Debt Repaid': Icons.payments_outlined,
  'Debt Received': Icons.arrow_downward_rounded,
  'Debt Settled': Icons.check_circle_outline_rounded,
  'Debt Payment Received': Icons.arrow_downward_rounded,
  'Debt Payment Made': Icons.payments_outlined,
  'Other': Icons.category_outlined,
};

IconData categoryIcon(String category) => categoryMaterialIcons[category] ?? Icons.label_outline_rounded;

// ==================== WALLETS ====================

// Helper to resolve icon from stored string key
IconData getWalletIcon(String? iconKey) {
  return switch (iconKey) {
    'payments_rounded' || 'cash' => Icons.payments_outlined,
    'account_balance_rounded' || 'bank' => Icons.account_balance_outlined,
    'phone_android_rounded' || 'mobile' => Icons.phone_android_outlined,
    'credit_card_rounded' || 'card' => Icons.credit_card_outlined,
    'savings_rounded' || 'savings' => Icons.savings_outlined,
    'currency_exchange_rounded' || 'exchange' => Icons.currency_exchange_rounded,
    'attach_money_rounded' || 'money' => Icons.attach_money_rounded,
    'paid_outlined' || 'paid' => Icons.paid_outlined,
    _ => Icons.account_balance_wallet_outlined,
  };
}

// Helper to resolve theme color from stored string key
Color getWalletColor(String? colorKey, {Color fallback = const Color(0xFF6366F1)}) {
  return switch (colorKey) {
    'green' => const Color(0xFF10B981),
    'blue' => const Color(0xFF0EA5E9),
    'pink' => const Color(0xFFEC4899),
    'orange' => const Color(0xFFF97316),
    'purple' => const Color(0xFF8B5CF6),
    'teal' => const Color(0xFF14B8A6),
    'amber' => const Color(0xFFF59E0B),
    'red' => const Color(0xFFEF4444),
    _ => fallback,
  };
}

final walletsProvider = StreamProvider<List<Wallet>>((ref) {
  final db = ref.watch(databaseProvider);
  return db.watchAllWallets();
});

final walletTransfersProvider =
    StreamProvider<List<WalletTransfer>>((ref) => ref.watch(databaseProvider).watchWalletTransfers());

final customCategoriesProvider =
    StreamProvider<List<CustomCategory>>((ref) => ref.watch(databaseProvider).watchCustomCategories());

final recurringRulesProvider =
    StreamProvider<List<RecurringRule>>((ref) => ref.watch(databaseProvider).watchRecurringRules());

/// Counts as earned or spent. Loans and repayments only move money around.
bool isEarnedOrSpent(Transaction t) => !debtCategories.contains(t.category);

// All transactions stream (for lifetime wallet balances)
final allTransactionsProvider = StreamProvider<List<Transaction>>((ref) {
  final db = ref.watch(databaseProvider);
  return db.watchTransactions();
});

// Map of wallet ID to computed balance: opening balance + income - expense ± transfers
final walletBalancesProvider = Provider<AsyncValue<Map<int, double>>>((ref) {
  final walletsAsync = ref.watch(walletsProvider);
  final txAsync = ref.watch(allTransactionsProvider);
  final transfers = ref.watch(walletTransfersProvider).valueOrNull ?? const [];

  if (!walletsAsync.hasValue || !txAsync.hasValue) {
    return const AsyncValue.loading();
  }
  if (walletsAsync.hasError) return AsyncValue.error(walletsAsync.error!, walletsAsync.stackTrace!);
  if (txAsync.hasError) return AsyncValue.error(txAsync.error!, txAsync.stackTrace!);

  final wallets = walletsAsync.value ?? [];
  final txList = txAsync.value ?? [];

  final Map<int, double> balances = {};
  for (final w in wallets) {
    balances[w.id] = w.initialBalance;
  }
  for (final tx in txList) {
    if (tx.walletId != null && balances.containsKey(tx.walletId!)) {
      if (tx.type == 'income') {
        balances[tx.walletId!] = balances[tx.walletId!]! + tx.amount;
      } else if (tx.type == 'expense') {
        balances[tx.walletId!] = balances[tx.walletId!]! - tx.amount;
      }
    }
  }
  for (final t in transfers) {
    if (balances.containsKey(t.fromWalletId)) balances[t.fromWalletId!] = balances[t.fromWalletId]! - t.amount;
    if (balances.containsKey(t.toWalletId)) balances[t.toWalletId!] = balances[t.toWalletId]! + t.amount;
  }
  return AsyncValue.data(balances);
});

// Selected wallet filter (null = all wallets)
final selectedWalletIdProvider = StateProvider<int?>((ref) => null);

// Active month filter
final selectedMonthProvider = StateProvider<DateTime>((ref) => DateTime.now());

// Transaction type filter
enum TransactionTypeFilter { all, income, expense }
final transactionTypeFilterProvider = StateProvider<TransactionTypeFilter>((ref) => TransactionTypeFilter.all);

// Transaction search query
final transactionSearchProvider = StateProvider<String>((ref) => '');

// Month transactions stream
final monthTransactionsProvider = StreamProvider<List<Transaction>>((ref) {
  final db = ref.watch(databaseProvider);
  final month = ref.watch(selectedMonthProvider);
  return db.watchMonthTransactions(month.year, month.month);
});

// Filtered transactions (by type, wallet, and search)
final filteredTransactionsProvider = Provider<AsyncValue<List<Transaction>>>((ref) {
  final txAsync = ref.watch(monthTransactionsProvider);
  final filter = ref.watch(transactionTypeFilterProvider);
  final selectedWalletId = ref.watch(selectedWalletIdProvider);
  final searchQuery = ref.watch(transactionSearchProvider).toLowerCase();

  return txAsync.whenData((txList) {
    List<Transaction> result = txList;

    if (selectedWalletId != null) {
      result = result.where((t) => t.walletId == selectedWalletId).toList();
    }

    if (searchQuery.isNotEmpty) {
      result = result.where((t) => 
        t.title.toLowerCase().contains(searchQuery) ||
        (t.note?.toLowerCase().contains(searchQuery) ?? false) ||
        t.category.toLowerCase().contains(searchQuery)
      ).toList();
    }

    switch (filter) {
      case TransactionTypeFilter.all:
        return result;
      case TransactionTypeFilter.income:
        return result.where((t) => t.type == 'income').toList();
      case TransactionTypeFilter.expense:
        return result.where((t) => t.type == 'expense').toList();
    }
  });
});

// Month stats (income, expense, balance) for current wallet/filters
final monthStatsProvider = Provider<AsyncValue<({double income, double expense, double balance})>>((ref) {
  final txAsync = ref.watch(monthTransactionsProvider);
  final selectedWalletId = ref.watch(selectedWalletIdProvider);

  return txAsync.whenData((txList) {
    double income = 0;
    double expense = 0;
    for (final tx in txList) {
      if (selectedWalletId != null && tx.walletId != selectedWalletId) continue;
      if (!isEarnedOrSpent(tx)) continue;
      if (tx.type == 'income') {
        income += tx.amount;
      } else {
        expense += tx.amount;
      }
    }
    return (income: income, expense: expense, balance: income - expense);
  });
});

// Daily burn rate (average daily expense for active month)
final dailyBurnRateProvider = Provider<AsyncValue<double>>((ref) {
  final statsAsync = ref.watch(monthStatsProvider);
  final month = ref.watch(selectedMonthProvider);

  return statsAsync.whenData((stats) {
    final now = DateTime.now();
    int days;
    if (month.year == now.year && month.month == now.month) {
      days = now.day;
    } else {
      days = DateTime(month.year, month.month + 1, 0).day;
    }
    if (days <= 0) days = 1;
    return stats.expense / days;
  });
});

// Today's spending
final todaySpentProvider = StreamProvider<double>((ref) {
  ref.watch(todayProvider);
  final db = ref.watch(databaseProvider);
  return db.watchTodayTransactions().map((txList) {
    return txList
        .where((t) => t.type == 'expense' && isEarnedOrSpent(t))
        .fold<double>(0, (sum, t) => sum + t.amount);
  });
});

// Category breakdown for current month
final categoryBreakdownProvider = Provider<AsyncValue<List<({String category, double amount})>>>((ref) {
  final txAsync = ref.watch(monthTransactionsProvider);
  final selectedWalletId = ref.watch(selectedWalletIdProvider);

  return txAsync.whenData((txList) {
    final Map<String, double> categoryTotals = {};
    for (final tx in txList.where((t) => t.type == 'expense' && isEarnedOrSpent(t))) {
      if (selectedWalletId != null && tx.walletId != selectedWalletId) continue;
      categoryTotals[tx.category] = (categoryTotals[tx.category] ?? 0) + tx.amount;
    }
    final sorted = categoryTotals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return sorted.map((e) => (
      category: e.key,
      amount: e.value,
    )).toList();
  });
});

// ==================== BUDGETS ====================

// Monthly overall budget
final monthBudgetProvider = StreamProvider<MonthlyBudget?>((ref) {
  final db = ref.watch(databaseProvider);
  final month = ref.watch(selectedMonthProvider);
  final monthStr = '${month.year}-${month.month.toString().padLeft(2, '0')}';
  return db.watchBudget(monthStr);
});

/// Spent this month from all wallets: a budget does not depend on the filter.
final monthSpentProvider = Provider<AsyncValue<double>>((ref) => ref.watch(monthTransactionsProvider).whenData((txs) =>
    txs.where((t) => t.type == 'expense' && isEarnedOrSpent(t)).fold(0.0, (sum, t) => sum + t.amount)));

// Budget progress (0.0 to 1.0+)
final budgetProgressProvider = Provider<AsyncValue<double?>>((ref) {
  final budgetAsync = ref.watch(monthBudgetProvider);
  final spent = ref.watch(monthSpentProvider);

  return spent.whenData((spent) {
    final budget = budgetAsync.valueOrNull;
    if (budget == null) return null;
    if (budget.budgetAmount <= 0) return null;
    return spent / budget.budgetAmount;
  });
});

// Category budgets for active month
final categoryBudgetsProvider = StreamProvider<List<CategoryBudget>>((ref) {
  final db = ref.watch(databaseProvider);
  final month = ref.watch(selectedMonthProvider);
  final monthStr = '${month.year}-${month.month.toString().padLeft(2, '0')}';
  return db.watchCategoryBudgets(monthStr);
});

// Category budget progress records
typedef CategoryBudgetStatus = ({
  String category,
  double budgetAmount,
  double spentAmount,
  double progress,
  String alertLevel, // 'safe', 'warning', 'exceeded'
});

final categoryBudgetProgressListProvider = Provider<AsyncValue<List<CategoryBudgetStatus>>>((ref) {
  final catBudgetsAsync = ref.watch(categoryBudgetsProvider);
  final txAsync = ref.watch(monthTransactionsProvider);

  return catBudgetsAsync.whenData((budgets) {
    final txList = txAsync.valueOrNull ?? [];
    final Map<String, double> categorySpend = {};
    for (final tx in txList.where((t) => t.type == 'expense' && isEarnedOrSpent(t))) {
      categorySpend[tx.category] = (categorySpend[tx.category] ?? 0) + tx.amount;
    }

    return budgets.map((b) {
      final spent = categorySpend[b.category] ?? 0;
      final progress = b.budgetAmount > 0 ? (spent / b.budgetAmount) : 0.0;
      final alertLevel = progress >= 1.0
          ? 'exceeded'
          : (progress >= 0.75 ? 'warning' : 'safe');

      return (
        category: b.category,
        budgetAmount: b.budgetAmount,
        spentAmount: spent,
        progress: progress,
        alertLevel: alertLevel,
      );
    }).toList();
  });
});

// ==================== 6-MONTH CASHFLOW ====================
final cashflow6MonthsProvider = StreamProvider<List<({String month, double income, double expense, double net})>>(
  (ref) => (ref..watch(todayProvider)).watch(databaseProvider).watchCashflowLast6Months().map((months) => [
        for (final m in months) (month: m.month, income: m.income, expense: m.expense, net: m.income - m.expense),
      ]),
);

// ==================== THIS WEEK ====================
/// Spent on every day of this week, Monday first.
final weekSpentProvider = Provider<AsyncValue<List<double>>>((ref) {
  final today = ref.watch(todayProvider);
  final walletId = ref.watch(selectedWalletIdProvider);
  final monday = addDays(today, 1 - today.weekday);
  return ref.watch(allTransactionsProvider).whenData((all) {
    final days = List.filled(7, 0.0);
    for (final t in all) {
      if (t.type != 'expense' || !isEarnedOrSpent(t) || (walletId != null && t.walletId != walletId)) continue;
      if (t.date.isBefore(monday) || !t.date.isBefore(addDays(monday, 7))) continue;
      days[t.date.weekday - 1] += t.amount;
    }
    return days;
  });
});

/// What can be spent each day until the end of the month without going over:
/// what is left of the budget (or of the income, without one), less what is
/// still going to be paid, shared over the days that are left. Null when there
/// is nothing to count from, or when another month is open.
final safeToSpendProvider = Provider<double?>((ref) {
  final today = ref.watch(todayProvider);
  final month = ref.watch(selectedMonthProvider);
  final spent = ref.watch(monthSpentProvider).valueOrNull;
  if (spent == null || month.year != today.year || month.month != today.month) return null;
  final budget = ref.watch(monthBudgetProvider).valueOrNull?.budgetAmount ?? 0;
  final income = (ref.watch(monthTransactionsProvider).valueOrNull ?? const <Transaction>[])
      .where((t) => t.type == 'income' && isEarnedOrSpent(t))
      .fold(0.0, (sum, t) => sum + t.amount);
  if (budget <= 0 && income <= 0) return null;

  final nextMonth = DateTime(today.year, today.month + 1);
  var coming = 0.0;
  for (final rule in ref.watch(recurringRulesProvider).valueOrNull ?? const <RecurringRule>[]) {
    if (!rule.isActive || rule.type != 'expense') continue;
    var next = rule.nextDate;
    while (next.isBefore(nextMonth)) {
      coming += rule.amount;
      next = nextOccurrence(next, rule.pattern, anchor: rule.anchorDate);
    }
  }
  final left = (budget > 0 ? budget : income) - spent - coming;
  final days = daysInMonth(today.year, today.month) - today.day + 1;
  return left <= 0 ? 0 : left / days;
});

/// Things that were entered again and again lately, most often first.
final oftenAddedProvider = Provider.family<List<Transaction>, String>((ref, type) {
  final since = addDays(ref.watch(todayProvider), -90);
  final counts = <String, ({Transaction latest, int count})>{};
  for (final t in ref.watch(allTransactionsProvider).valueOrNull ?? const <Transaction>[]) {
    if (t.type != type || t.isRecurring || !isEarnedOrSpent(t) || t.date.isBefore(since)) continue;
    final key = '${t.title.toLowerCase()} ${t.amount} ${t.category}';
    final seen = counts[key];
    counts[key] = (latest: seen?.latest ?? t, count: (seen?.count ?? 0) + 1);
  }
  final often = counts.values.where((c) => c.count > 1).toList()..sort((a, b) => b.count.compareTo(a.count));
  return [for (final c in often.take(3)) c.latest];
});
