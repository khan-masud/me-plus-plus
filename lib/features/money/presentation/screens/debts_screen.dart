import 'package:drift/drift.dart' hide Column;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:intl/intl.dart';
import '../../../../core/utils/recurrence.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimensions.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/me_widgets.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../widgets/debt_share_reminder_sheet.dart';
import '../../data/money_provider.dart';
import '../../data/debt_provider.dart';
import '../../../../core/widgets/form_sheet.dart';
import '../../../../core/widgets/notice.dart';
import '../widgets/amount_field.dart';
import '../widgets/wallet_picker.dart';
import '../../../../core/l10n/tr.dart';

class DebtsScreen extends ConsumerWidget {
  const DebtsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final filter = ref.watch(debtFilterProvider);
    final filteredDebts = ref.watch(filteredDebtsProvider);
    final summaryAsync = ref.watch(debtSummaryProvider);
    final allDebtsAsync = ref.watch(allDebtsProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Debt Manager')),
        centerTitle: false,
        actions: [
          IconButton(
            icon: Icon(
              filter == DebtFilter.settled ? Icons.account_balance_wallet_rounded : Icons.history_rounded,
              color: filter == DebtFilter.settled ? context.me.good : null,
            ),
            tooltip: filter == DebtFilter.settled ? tr('Show Active Debts') : tr('Settled History'),
            onPressed: () {
              ref.read(debtFilterProvider.notifier).state =
                  filter == DebtFilter.settled ? DebtFilter.all : DebtFilter.settled;
            },
          ),
        ],
      ),
      body: Column(
        children: [
          // Top Summary Overview
          summaryAsync.when(
            data: (summary) => _SummarySection(summary: summary),
            loading: () => const SizedBox(height: 100),
            error: (_, __) => const SizedBox.shrink(),
          ),

          // Modern Filter Pills with Badges
          allDebtsAsync.when(
            data: (allDebts) {
              final activeCount = allDebts.where((d) => !d.isSettled).length;
              final lentCount = allDebts.where((d) => d.type == 'given' && !d.isSettled).length;
              final borrowedCount = allDebts.where((d) => d.type == 'taken' && !d.isSettled).length;
              final now = DateTime.now();
              final startOfToday = DateTime(now.year, now.month, now.day);
              final overdueCount = allDebts.where((d) => !d.isSettled && d.dueDate != null && d.dueDate!.isBefore(startOfToday)).length;
              final settledCount = allDebts.where((d) => d.isSettled).length;

              return Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 8),
                child: SizedBox(
                  height: 48,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: pagePadding),
                    physics: const BouncingScrollPhysics(),
                    children: [
                      _FilterTabPill(
                        label: tr('Active'),
                        count: activeCount,
                        isActive: filter == DebtFilter.all,
                        onTap: () => ref.read(debtFilterProvider.notifier).state = DebtFilter.all,
                      ),
                      _FilterTabPill(
                        label: tr('Lent'),
                        count: lentCount,
                        isActive: filter == DebtFilter.given,
                        onTap: () => ref.read(debtFilterProvider.notifier).state = DebtFilter.given,
                      ),
                      _FilterTabPill(
                        label: tr('Borrowed'),
                        count: borrowedCount,
                        isActive: filter == DebtFilter.taken,
                        onTap: () => ref.read(debtFilterProvider.notifier).state = DebtFilter.taken,
                      ),
                      _FilterTabPill(
                        label: tr('Overdue'),
                        count: overdueCount,
                        isActive: filter == DebtFilter.overdue,
                        onTap: () => ref.read(debtFilterProvider.notifier).state = DebtFilter.overdue,
                      ),
                      _FilterTabPill(
                        label: tr('Settled'),
                        count: settledCount,
                        isActive: filter == DebtFilter.settled,
                        onTap: () => ref.read(debtFilterProvider.notifier).state = DebtFilter.settled,
                      ),
                    ],
                  ),
                ),
              );
            },
            loading: () => const SizedBox(height: 44),
            error: (_, __) => const SizedBox.shrink(),
          ),

          // Debt List
          Expanded(
            child: filteredDebts.when(
              data: (debtList) {
                if (debtList.isEmpty) {
                  return _emptyState(context, filter);
                }
                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(pagePadding, 2, pagePadding, 90),
                  physics: const BouncingScrollPhysics(),
                  itemCount: debtList.length,
                  itemBuilder: (ctx, i) => _DebtTile(debt: debtList[i]),
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.error_outline_rounded, size: 48, color: theme.colorScheme.error),
                      const SizedBox(height: 12),
                      Text(tr('Could not load debts')),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'debt_fab',
        onPressed: () => _showAddDebtSheet(context),
        icon: const Icon(Icons.add_rounded),
        label: Text(tr('New Debt')),
      ),
    );
  }

  Widget _emptyState(BuildContext context, DebtFilter filter) {
    final isSettled = filter == DebtFilter.settled;
    final isLent = filter == DebtFilter.given;
    final isBorrowed = filter == DebtFilter.taken;
    final isOverdue = filter == DebtFilter.overdue;

    String title = tr('No active debts');
    String subtitle = tr('Tap + New Debt to record money lent or borrowed');

    if (isSettled) {
      title = tr('No settled debts');
      subtitle = tr('Settled and repaid debts will appear in this archive');
    } else if (isOverdue) {
      title = tr('No overdue debts');
      subtitle = tr('All your debts and receivables are within their due dates!');
    } else if (isLent) {
      title = tr('No money lent');
      subtitle = tr('Record money you have lent to others');
    } else if (isBorrowed) {
      title = tr('No borrowed debts');
      subtitle = tr('Record loans or money you have borrowed from others');
    }

    return EmptyNote(title: title, text: subtitle);
  }

  void _showAddDebtSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _AddEditDebtSheet(),
    );
  }
}

class _SummarySection extends StatelessWidget {
  final ({double totalGiven, double totalTaken, double givenPaid, double takenPaid, int overdueCount, double overdueAmount}) summary;
  const _SummarySection({required this.summary});

  @override
  Widget build(BuildContext context) {
    final me = context.me;
    final receive = summary.totalGiven - summary.givenPaid;
    final pay = summary.totalTaken - summary.takenPaid;
    Widget side(String label, double amount) => Expanded(
          child: Tile(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: AppTypography.bodyMedium.copyWith(fontSize: 14, color: me.mute)),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(formatMoney(amount), style: AppTypography.headingMedium.copyWith(color: me.ink)),
                ),
              ],
            ),
          ),
        );

    return Padding(
      padding: const EdgeInsets.fromLTRB(pagePadding, 8, pagePadding, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [side(tr('To Receive'), receive), const SizedBox(width: 8), side(tr('To Pay'), pay)]),
          if (summary.overdueCount > 0) ...[
            const SizedBox(height: 10),
            Text(
              tr('{0} Overdue debt{1} ({2})', [summary.overdueCount, summary.overdueCount > 1 ? 's' : '', formatMoney(summary.overdueAmount)]),
              style: AppTypography.bodyMedium.copyWith(fontSize: 14, color: me.bad),
            ),
          ],
        ],
      ),
    );
  }
}

class _FilterTabPill extends StatelessWidget {
  final String label;
  final int count;
  final bool isActive;
  final VoidCallback onTap;

  const _FilterTabPill({required this.label, required this.count, required this.isActive, required this.onTap});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          label: Text(count > 0 ? '$label $count' : label),
          selected: isActive,
          onSelected: (_) => onTap(),
        ),
      );
}

class _DebtTile extends ConsumerWidget {
  final Debt debt;
  const _DebtTile({required this.debt});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = context.me;
    final small = AppTypography.bodyMedium.copyWith(fontSize: 14, color: me.mute);
    final isGiven = debt.type == 'given';
    final remaining = debt.amount - debt.paidAmount;
    final progress = debt.amount > 0 ? (debt.paidAmount / debt.amount).clamp(0.0, 1.0) : 0.0;
    final isOverdue = debt.dueDate != null && debt.dueDate!.isBefore(startOfDay(DateTime.now())) && !debt.isSettled;
    final initial = debt.personName.trim().isEmpty ? '?' : debt.personName.trim().characters.first.toUpperCase();

    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Dismissible(
        key: ValueKey('debt_${debt.id}'),
        direction: DismissDirection.endToStart,
        background: Container(
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.only(right: 20),
          decoration: BoxDecoration(
            color: context.me.bad,
            borderRadius: BorderRadius.circular(AppDimensions.radiusLg),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Icon(Icons.delete_outline_rounded, color: context.me.onAccent, size: 22),
              SizedBox(width: 6),
              Text(tr('Delete'), style: TextStyle(color: context.me.onAccent, fontWeight: FontWeight.bold)),
            ],
          ),
        ),
        confirmDismiss: (_) async {
          return await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: Text(tr('Delete Debt?')),
              content: Text(tr('Delete debt record for "{0}"? All payment records will also be removed.', [debt.personName])),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Cancel'))),
                TextButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: Text(tr('Delete'), style: TextStyle(color: context.me.bad)),
                ),
              ],
            ),
          );
        },
        onDismissed: (_) => ref.read(databaseProvider).deleteDebt(debt.id),
        child: LineRow(
          onTap: () => _showDebtDetail(context, ref),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: me.soft,
                    child: Text(initial, style: AppTypography.labelLarge.copyWith(color: me.onSoft)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          debt.personName,
                          style: AppTypography.bodyLarge.copyWith(color: me.ink, fontWeight: FontWeight.w500),
                        ),
                        Text(
                          [
                            debt.isSettled ? tr('Settled') : (isGiven ? tr('Lent') : tr('Borrowed')),
                            if (debt.dueDate != null && !debt.isSettled)
                              isOverdue
                                  ? tr('Overdue ({0})', [DateFormat('d MMM').format(debt.dueDate!)])
                                  : DateFormat('d MMM').format(debt.dueDate!),
                          ].join(', '),
                          style: small.copyWith(color: isOverdue ? me.bad : me.mute),
                        ),
                        if (debt.note?.trim().isNotEmpty ?? false)
                          Text(debt.note!.trim(), maxLines: 1, overflow: TextOverflow.ellipsis, style: small),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    formatMoney(debt.isSettled ? debt.amount : remaining),
                    style: AppTypography.headingSmall.copyWith(color: debt.isSettled ? me.mute : me.ink),
                  ),
                ],
              ),
              if (!debt.isSettled && debt.paidAmount > 0) ...[
                const SizedBox(height: 10),
                LinearProgressIndicator(
                  value: progress,
                  backgroundColor: me.fill,
                  color: me.accent,
                  minHeight: 6,
                  borderRadius: BorderRadius.circular(3),
                ),
                const SizedBox(height: 4),
                Text(tr('{0}% paid', [(progress * 100).toStringAsFixed(0)]), style: small),
              ],
              if (!debt.isSettled) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: [
                    ActionChip(label: Text(tr('Settle')), onPressed: () => _quickSettle(context, ref, debt)),
                    ActionChip(label: Text(tr('Share Reminder')), onPressed: () => _shareReminder(context, debt)),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _shareReminder(BuildContext context, Debt debt) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => DebtShareReminderSheet(debt: debt),
    );
  }

  void _quickSettle(BuildContext context, WidgetRef ref, Debt debt) {
    final remaining = debt.amount - debt.paidAmount;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Settle Debt?')),
        content: Text(tr('Mark entire debt for "{0}" as fully settled (Remaining {1})?', [debt.personName, formatMoney(remaining)])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Cancel'))),
          FilledButton(
            onPressed: () async {
              final db = ref.read(databaseProvider);
              await db.settleDebt(debt.id);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: Text(tr('Confirm Settle')),
          ),
        ],
      ),
    );
  }

  void _showDebtDetail(BuildContext context, WidgetRef ref) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => _DebtDetailScreen(debtId: debt.id)),
    );
  }

}

class _DebtDetailScreen extends ConsumerWidget {
  final int debtId;
  const _DebtDetailScreen({required this.debtId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final debtsAsync = ref.watch(allDebtsProvider);

    return debtsAsync.when(
      data: (debts) {
        final debt = debts.where((d) => d.id == debtId).firstOrNull;
        if (debt == null) {
          return Scaffold(
            appBar: AppBar(title: Text(tr('Details'))),
            body: Center(child: Text(tr('Debt record not found'))),
          );
        }

        final isGiven = debt.type == 'given';
        final remaining = debt.amount - debt.paidAmount;
        final progress = debt.amount > 0 ? (debt.paidAmount / debt.amount).clamp(0.0, 1.0) : 0.0;
        final paymentsAsync = ref.watch(debtPaymentsProvider(debtId));
        final accentColor = context.me.accent;

        final nameInitials = debt.personName.trim().isNotEmpty
            ? debt.personName.trim().split(' ').take(2).map((e) => e.isNotEmpty ? e[0].toUpperCase() : '').join()
            : 'D';

        return Scaffold(
          appBar: AppBar(
            title: Text(debt.personName),
            actions: [
              IconButton(
                icon: const Icon(Icons.share_outlined),
                tooltip: tr('Share Reminder'),
                onPressed: () {
                  showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    backgroundColor: Colors.transparent,
                    builder: (_) => DebtShareReminderSheet(debt: debt),
                  );
                },
              ),
              IconButton(
                icon: const Icon(Icons.edit_outlined),
                tooltip: tr('Edit Debt'),
                onPressed: () => _showEditSheet(context, debt),
              ),
              if (!debt.isSettled)
                IconButton(
                  icon: const Icon(Icons.check_circle_outline_rounded),
                  tooltip: tr('Mark as Fully Settled'),
                  onPressed: () async {
                    final db = ref.read(databaseProvider);
                    await db.settleDebt(debtId);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(tr('Debt marked as settled'))),
                      );
                    }
                  },
                ),
              if (debt.isSettled)
                IconButton(
                  icon: const Icon(Icons.undo_rounded),
                  tooltip: tr('Reopen Debt'),
                  onPressed: () async {
                    final db = ref.read(databaseProvider);
                    await db.unsettleDebt(debtId);
                  },
                ),
            ],
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            physics: const BouncingScrollPhysics(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Hero Ledger Card
                AppCard(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      // Avatar & Direction Badge
                      Row(
                        children: [
                          Container(
                            width: 52,
                            height: 52,
                            decoration: BoxDecoration(
                              color: (debt.isSettled ? context.me.good : accentColor).withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Center(
                              child: Text(
                                nameInitials,
                                style: AppTypography.headingMedium.copyWith(
                                  color: debt.isSettled ? context.me.good : accentColor,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  debt.personName,
                                  style: AppTypography.headingMedium.copyWith(color: theme.colorScheme.onSurface),
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: (debt.isSettled ? context.me.good : accentColor).withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        debt.isSettled
                                            ? tr('Fully Settled')
                                            : (isGiven ? tr('Lent (Receivable)') : tr('Borrowed (Payable)')),
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                          color: debt.isSettled ? context.me.good : accentColor,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),

                      // Large Formatted Amount
                      Text(
                        formatMoney(debt.amount),
                        style: AppTypography.displayLarge.copyWith(
                          color: theme.colorScheme.onSurface,
                          fontWeight: FontWeight.w800,
                          fontSize: 34,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        debt.isSettled
                            ? tr('All accounts cleared')
                            : (remaining > 0 ? tr('Remaining Balance: {0}', [formatMoney(remaining)]) : tr('Fully Paid')),
                        style: AppTypography.bodyMedium.copyWith(
                          color: debt.isSettled ? context.me.good : theme.colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 18),

                      // 3-Metric Bar
                      Container(
                        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            _DetailMetricColumn(
                              label: tr('Total'),
                              value: formatMoney(debt.amount),
                              color: theme.colorScheme.onSurface,
                            ),
                            _metricDivider(theme),
                            _DetailMetricColumn(
                              label: tr('Paid'),
                              value: formatMoney(debt.paidAmount),
                              color: context.me.good,
                            ),
                            _metricDivider(theme),
                            _DetailMetricColumn(
                              label: tr('Remaining'),
                              value: formatMoney(remaining),
                              color: accentColor,
                            ),
                          ],
                        ),
                      ),

                      // Progress Bar
                      if (!debt.isSettled) ...[
                        const SizedBox(height: 14),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                            value: progress,
                            backgroundColor: theme.colorScheme.outline.withValues(alpha: 0.2),
                            color: context.me.good,
                            minHeight: 6,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Align(
                          alignment: Alignment.centerRight,
                          child: Text(
                            tr('{0}% Repaid', [(progress * 100).toStringAsFixed(0)]),
                            style: AppTypography.labelSmall.copyWith(
                              color: context.me.good,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // Meta Info Grid
                Row(
                  children: [
                    if (debt.dueDate != null)
                      Expanded(
                        child: _MetaInfoCard(
                          icon: Icons.calendar_today_rounded,
                          iconColor: theme.colorScheme.primary,
                          title: tr('Due Date'),
                          value: DateFormat('d MMM, yyyy').format(debt.dueDate!),
                        ),
                      ),
                    if (debt.phone != null && debt.phone!.trim().isNotEmpty) ...[
                      if (debt.dueDate != null) const SizedBox(width: 10),
                      Expanded(
                        child: _MetaInfoCard(
                          icon: Icons.phone_outlined,
                          iconColor: context.me.accent,
                          title: tr('Phone Number'),
                          value: debt.phone!.trim(),
                        ),
                      ),
                    ],
                  ],
                ),

                if (debt.linkedToWallet) ...[
                  const SizedBox(height: 10),
                  AppCard(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: context.me.soft,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(Icons.account_balance_wallet_rounded, size: 16, color: context.me.accent),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(tr('Linked to Wallet'), style: AppTypography.labelMedium.copyWith(fontWeight: FontWeight.w600)),
                              Text(
                                tr('Initial debt and repayments synchronize with your wallet transactions'),
                                style: AppTypography.labelSmall.copyWith(color: theme.colorScheme.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                if (debt.note != null && debt.note!.trim().isNotEmpty) ...[
                  const SizedBox(height: 10),
                  AppCard(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.notes_rounded, size: 18, color: theme.colorScheme.onSurfaceVariant),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            debt.note!.trim(),
                            style: AppTypography.bodyMedium.copyWith(color: theme.colorScheme.onSurface),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: 24),

                // Payment History Ledger
                Row(
                  children: [
                    Text(
                      tr('Payment History'),
                      style: AppTypography.headingSmall.copyWith(
                        color: theme.colorScheme.onSurface,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Spacer(),
                    if (!debt.isSettled)
                      TextButton.icon(
                        onPressed: () => _showAddPaymentSheet(context, ref, debt),
                        icon: const Icon(Icons.add_rounded, size: 16),
                        label: Text(tr('Add Payment')),
                      ),
                  ],
                ),
                const SizedBox(height: 8),

                paymentsAsync.when(
                  data: (payments) {
                    if (payments.isEmpty) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 28),
                        child: Center(
                          child: Column(
                            children: [
                              Icon(Icons.receipt_long_outlined, size: 36, color: theme.colorScheme.outline),
                              const SizedBox(height: 8),
                              Text(
                                tr('No payment records yet'),
                                style: AppTypography.bodyMedium.copyWith(color: theme.colorScheme.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                      );
                    }

                    return Column(
                      children: payments.asMap().entries.map((e) {
                        final p = e.value;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Dismissible(
                            key: ValueKey('payment_${p.id}'),
                            direction: DismissDirection.endToStart,
                            background: Container(
                              alignment: Alignment.centerRight,
                              padding: const EdgeInsets.only(right: 16),
                              decoration: BoxDecoration(
                                color: context.me.bad,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(Icons.delete_outline_rounded, color: context.me.onAccent, size: 20),
                            ),
                            confirmDismiss: (_) => _confirmPaymentDelete(context, p),
                            onDismissed: (_) => ref.read(databaseProvider).deleteDebtPayment(p.id, debtId),
                            child: AppCard(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                              child: Row(
                                children: [
                                  Container(
                                    width: 38,
                                    height: 48,
                                    decoration: BoxDecoration(
                                      color: context.me.good.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Icon(Icons.payments_outlined, size: 18, color: context.me.good),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '+${formatMoney(p.amount)}',
                                          style: AppTypography.labelLarge.copyWith(
                                            color: context.me.good,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        if (p.note != null && p.note!.trim().isNotEmpty)
                                          Text(
                                            p.note!.trim(),
                                            style: AppTypography.labelSmall.copyWith(color: theme.colorScheme.onSurfaceVariant),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                      ],
                                    ),
                                  ),
                                  Text(
                                    DateFormat('d MMM yyyy').format(p.paidAt),
                                    style: AppTypography.labelSmall.copyWith(color: theme.colorScheme.onSurfaceVariant),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    );
                  },
                  loading: () => const Center(child: CircularProgressIndicator()),
                  error: (_, __) => const SizedBox.shrink(),
                ),
                const SizedBox(height: 90),
              ],
            ),
          ),
          floatingActionButton: !debt.isSettled
              ? FloatingActionButton.extended(
                  heroTag: 'payment_fab',
                  onPressed: () => _showAddPaymentSheet(context, ref, debt),
                  backgroundColor: context.me.good,
                  icon: Icon(Icons.payments_outlined, color: context.me.onAccent),
                  label: Text(
                    tr('Record Payment'),
                    style: AppTypography.labelLarge.copyWith(color: context.me.onAccent, fontWeight: FontWeight.w600),
                  ),
                )
              : null,
        );
      },
      loading: () => Scaffold(
        appBar: AppBar(title: Text(tr('Details'))),
        body: const Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Scaffold(
        appBar: AppBar(title: Text(tr('Details'))),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.error_outline_rounded, size: 48, color: Theme.of(context).colorScheme.error),
                const SizedBox(height: 12),
                Text(tr('Could not load debt details')),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _metricDivider(ThemeData theme) {
    return Container(
      width: 1,
      height: 28,
      color: theme.colorScheme.outline.withValues(alpha: 0.25),
    );
  }

  void _showEditSheet(BuildContext context, Debt debt) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AddEditDebtSheet(debt: debt),
    );
  }

  void _showAddPaymentSheet(BuildContext context, WidgetRef ref, Debt debt) {
    showFormSheet<void>(context, _PaymentSheet(debt: debt));
  }

  Future<bool> _confirmPaymentDelete(BuildContext context, DebtPayment payment) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(tr('Delete payment?')),
          content: Text(tr('{0} will be owed again.', [formatMoney(payment.amount)])),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Cancel'))),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Delete'))),
          ],
        ),
      ) ??
      false;
}

class _PaymentSheet extends ConsumerStatefulWidget {
  const _PaymentSheet({required this.debt});

  final Debt debt;

  @override
  ConsumerState<_PaymentSheet> createState() => _PaymentSheetState();
}

class _PaymentSheetState extends ConsumerState<_PaymentSheet> {
  final _amount = TextEditingController();
  final _note = TextEditingController();
  late int? _walletId = widget.debt.walletId;
  DateTime _date = DateTime.now();

  double get _remaining => widget.debt.amount - widget.debt.paidAmount;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final amount = parseAmount(_amount.text);
    if (amount == null || amount <= 0) return showNotice(context, tr('Enter an amount'));
    if (amount > _remaining + 0.005) {
      return showNotice(context, tr('Only {0} is left to pay', [formatMoney(_remaining)]));
    }
    await ref.read(databaseProvider).addDebtPayment(DebtPaymentsCompanion.insert(
          debtId: widget.debt.id,
          amount: amount,
          note: Value(_note.text.trim().isEmpty ? null : _note.text.trim()),
          paidAt: _date,
          walletId: Value(widget.debt.linkedToWallet ? _walletId : null),
        ));
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => FormSheet(
        title: tr('Record payment'),
        subtitle: tr('{0} left', [formatMoney(_remaining)]),
        children: [
          AmountField(controller: _amount, autofocus: true),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              ActionChip(label: Text(tr('All of it')), onPressed: () => _amount.text = editableAmount(_remaining)),
              ActionChip(label: Text(tr('Half')), onPressed: () => _amount.text = editableAmount(_remaining / 2)),
            ],
          ),
          if (widget.debt.linkedToWallet) ...[
            SheetLabel(tr('Wallet')),
            WalletPicker(selected: _walletId, allowNone: false, onChanged: (id) => setState(() => _walletId = id)),
          ],
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.calendar_today_outlined),
            title: Text(DateFormat('EEE, d MMM yyyy').format(_date)),
            onTap: () async {
              final day = await showDatePicker(
                context: context,
                initialDate: _date,
                firstDate: DateTime(2000),
                lastDate: DateTime.now(),
              );
              if (day != null) setState(() => _date = day);
            },
          ),
          TextField(controller: _note, decoration: InputDecoration(labelText: tr('Note (optional)'))),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: FilledButton.styleFrom(backgroundColor: context.me.good),
              onPressed: _save,
              child: Text(tr('Save payment')),
            ),
          ),
        ],
      );
}

class _DetailMetricColumn extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _DetailMetricColumn({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Column(
        children: [
          Text(
            label,
            style: AppTypography.labelSmall.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: AppTypography.labelLarge.copyWith(
              color: color,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}

class _MetaInfoCard extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String value;

  const _MetaInfoCard({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppCard(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 16, color: iconColor),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppTypography.labelSmall.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                Text(
                  value,
                  style: AppTypography.labelMedium.copyWith(
                    color: theme.colorScheme.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> showAddEditDebtModal(BuildContext context, {Debt? debt, DateTime? initialDueDate}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _AddEditDebtSheet(debt: debt, initialDueDate: initialDueDate),
  );
}

class _AddEditDebtSheet extends ConsumerStatefulWidget {
  final Debt? debt;
  final DateTime? initialDueDate;
  const _AddEditDebtSheet({this.debt, this.initialDueDate});

  @override
  ConsumerState<_AddEditDebtSheet> createState() => _AddEditDebtSheetState();
}

class _AddEditDebtSheetState extends ConsumerState<_AddEditDebtSheet> {
  late TextEditingController _nameCtrl;
  late TextEditingController _amountCtrl;
  late TextEditingController _noteCtrl;
  late TextEditingController _phoneCtrl;
  String _type = 'given';
  DateTime? _dueDate;
  bool _linkToWallet = false;
  int? _walletId;

  bool get isEditing => widget.debt != null;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.debt?.personName ?? '');
    _amountCtrl = TextEditingController(
      text: widget.debt != null
          ? widget.debt!.amount.toStringAsFixed(widget.debt!.amount.truncateToDouble() == widget.debt!.amount ? 0 : 2)
          : '',
    );
    _noteCtrl = TextEditingController(text: widget.debt?.note ?? '');
    _phoneCtrl = TextEditingController(text: widget.debt?.phone ?? '');
    _type = widget.debt?.type ?? 'given';
    _dueDate = widget.debt?.dueDate ?? widget.initialDueDate;
    _linkToWallet = widget.debt?.linkedToWallet ?? false;
    _walletId = widget.debt?.walletId;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    final amount = parseAmount(_amountCtrl.text);
    if (name.isEmpty) return showNotice(context, tr('Enter a name'));
    if (amount == null || amount <= 0) return showNotice(context, tr('Enter an amount'));
    if (_linkToWallet && _walletId == null) return showNotice(context, tr('Choose a wallet'));
    final paid = widget.debt?.paidAmount ?? 0;
    if (amount < paid - 0.005) {
      return showNotice(context, tr('{0} is already paid back, so the amount cannot be lower', [formatMoney(paid)]));
    }

    String? textOf(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
    final db = ref.read(databaseProvider);
    final now = DateTime.now();
    final entry = DebtsCompanion(
      personName: Value(name),
      amount: Value(amount),
      type: Value(_type),
      note: Value(textOf(_noteCtrl)),
      phone: Value(textOf(_phoneCtrl)),
      dueDate: Value(_dueDate),
      linkedToWallet: Value(_linkToWallet),
      walletId: Value(_linkToWallet ? _walletId : null),
      updatedAt: Value(now),
    );
    if (isEditing) {
      await db.updateDebt(entry.copyWith(id: Value(widget.debt!.id)));
    } else if (_linkToWallet) {
      await db.addDebtWithWallet(entry.copyWith(createdAt: Value(now)));
    } else {
      await db.addDebt(entry.copyWith(createdAt: Value(now)));
    }

    if (mounted) Navigator.pop(context);
  }

  void _pickContact(BuildContext context) async {
    final db = ref.read(databaseProvider);
    final contacts = await db.select(db.contactEntries).get();

    if (!context.mounted) return;

    if (contacts.isEmpty) {
      showNotice(context, tr('No saved contacts yet. Add them in Birthdays.'));
      return;
    }

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SizedBox(
        height: MediaQuery.of(ctx).size.height * 0.55,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
              child: Text(tr('Select Contact'), style: AppTypography.headingSmall),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView.builder(
                itemCount: contacts.length,
                itemBuilder: (ctx, i) {
                  final c = contacts[i];
                  return ListTile(
                    leading: CircleAvatar(child: Text(c.displayName.isNotEmpty ? c.displayName[0].toUpperCase() : 'C')),
                    title: Text(c.displayName, style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(c.phone),
                    onTap: () {
                      setState(() {
                        _nameCtrl.text = c.displayName;
                        _phoneCtrl.text = c.phone;
                      });
                      Navigator.pop(ctx);
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final isGiven = _type == 'given';

    return Material(
      color: theme.colorScheme.surface,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: EdgeInsets.only(bottom: bottomInset),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Drag handle
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(color: theme.colorScheme.outline, borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                isEditing ? tr('Edit Debt Record') : tr('New Debt Record'),
                style: AppTypography.headingMedium.copyWith(color: theme.colorScheme.onSurface, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),

              // Segmented Type Selector
              Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => _type = 'given'),
                      child: AnimatedContainer(
                        duration: 200.ms,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        decoration: BoxDecoration(
                          color: isGiven ? context.me.bad.withValues(alpha: 0.12) : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.north_east_rounded, size: 18, color: isGiven ? context.me.bad : theme.colorScheme.onSurfaceVariant),
                            const SizedBox(width: 8),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  tr('Lent'),
                                  style: AppTypography.labelMedium.copyWith(
                                    color: isGiven ? context.me.bad : theme.colorScheme.onSurfaceVariant,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Text(
                                  tr('You will receive'),
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: isGiven ? context.me.bad : theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => _type = 'taken'),
                      child: AnimatedContainer(
                        duration: 200.ms,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        decoration: BoxDecoration(
                          color: !isGiven ? context.me.soft : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.south_west_rounded, size: 18, color: !isGiven ? context.me.accent : theme.colorScheme.onSurfaceVariant),
                            const SizedBox(width: 8),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  tr('Borrowed'),
                                  style: AppTypography.labelMedium.copyWith(
                                    color: !isGiven ? context.me.accent : theme.colorScheme.onSurfaceVariant,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Text(
                                  tr('You need to pay'),
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: !isGiven ? context.me.accent : theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Person Name with Contacts picker
              TextField(
                controller: _nameCtrl,
                autofocus: !isEditing,
                decoration: InputDecoration(
                  labelText: tr('Person Name'),
                  hintText: tr('e.g. John Doe'),
                  prefixIcon: const Icon(Icons.person_outline_rounded),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.contacts_rounded),
                    tooltip: tr('Pick from Contacts'),
                    onPressed: () => _pickContact(context),
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Amount
              TextField(
                controller: _amountCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d.,০-৯]'))],
                style: AppTypography.headingLarge.copyWith(color: theme.colorScheme.onSurface, fontWeight: FontWeight.bold),
                decoration: InputDecoration(
                  labelText: tr('Amount'),
                  hintText: '0',
                  prefixText: '$currencySymbol ',
                  prefixStyle: AppTypography.headingLarge.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ),
              const SizedBox(height: 12),

              // Wallet Link Switch Card
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: _linkToWallet
                      ? context.me.soft
                      : theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.account_balance_wallet_rounded,
                      size: 20,
                      color: _linkToWallet ? context.me.accent : theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tr('Link to Wallet'),
                            style: AppTypography.labelLarge.copyWith(
                              color: theme.colorScheme.onSurface,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            isGiven
                                ? tr('Amount will be deducted from your wallet balance')
                                : tr('Amount will be credited to your wallet balance'),
                            style: AppTypography.labelSmall.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: _linkToWallet,
                      onChanged: (v) => setState(() => _linkToWallet = v),
                      activeThumbColor: context.me.accent,
                    ),
                  ],
                ),
              ),
              if (_linkToWallet) ...[
                const SizedBox(height: 8),
                WalletPicker(selected: _walletId, allowNone: false, onChanged: (id) => setState(() => _walletId = id)),
              ],
              const SizedBox(height: 12),

              // Due date
              GestureDetector(
                onTap: () async {
                  final date = await showDatePicker(
                    context: context,
                    initialDate: _dueDate ?? DateTime.now().add(const Duration(days: 7)),
                    firstDate: DateTime(2000),
                    lastDate: DateTime(DateTime.now().year + 20),
                  );
                  if (date != null) setState(() => _dueDate = date);
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                  decoration: BoxDecoration(
                    color: theme.inputDecorationTheme.fillColor,
                    borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.event_outlined, size: 20, color: theme.colorScheme.onSurfaceVariant),
                      const SizedBox(width: 12),
                      Text(
                        _dueDate != null
                            ? DateFormat('EEE, d MMM yyyy').format(_dueDate!)
                            : tr('Set Due Date (Optional)'),
                        style: AppTypography.bodyMedium.copyWith(
                          color: _dueDate != null ? theme.colorScheme.onSurface : theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const Spacer(),
                      if (_dueDate != null)
                        Semantics(button: true, label: tr('Clear due date'), child: GestureDetector(
                          onTap: () => setState(() => _dueDate = null),
                          child: Icon(Icons.close_rounded, size: 18, color: theme.colorScheme.onSurfaceVariant),
                        )),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Phone Number
              TextField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                  labelText: tr('Phone Number (Optional)'),
                  hintText: 'e.g. 01712345678',
                  prefixIcon: Icon(Icons.phone_outlined),
                ),
              ),
              const SizedBox(height: 12),

              // Note
              TextField(
                controller: _noteCtrl,
                decoration: InputDecoration(
                  labelText: tr('Note (Optional)'),
                  hintText: tr('Additional details...'),
                  prefixIcon: Icon(Icons.notes_rounded),
                ),
                maxLines: 2,
              ),
              const SizedBox(height: 22),

              // Save Button
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: _save,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: context.me.accent,
                  ),
                  child: Text(
                    isEditing ? tr('Save Changes') : (isGiven ? tr('Save Lent Debt') : tr('Save Borrowed Debt')),
                    style: AppTypography.labelLarge.copyWith(color: context.me.onAccent, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
