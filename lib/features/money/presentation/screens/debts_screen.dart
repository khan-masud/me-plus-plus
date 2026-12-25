import 'package:drift/drift.dart' hide Column;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../core/utils/recurrence.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/me_widgets.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../widgets/debt_share_reminder_sheet.dart';
import '../../data/money_provider.dart';
import '../../data/debt_provider.dart';
import '../../../contacts/presentation/pick_contact.dart';
import '../../../../core/widgets/form_sheet.dart';
import '../../../../core/widgets/notice.dart';
import '../widgets/amount_field.dart';
import '../widgets/wallet_picker.dart';
import '../../../../core/l10n/tr.dart';

class DebtsScreen extends ConsumerWidget {
  const DebtsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filter = ref.watch(debtFilterProvider);
    final filteredDebts = ref.watch(filteredDebtsProvider);
    final summaryAsync = ref.watch(debtSummaryProvider);
    final all = ref.watch(allDebtsProvider).valueOrNull ?? const <Debt>[];

    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Debt manager')),
      ),
      body: Column(
        children: [
          // Top Summary Overview
          summaryAsync.when(
            data: (summary) => _SummarySection(summary: summary),
            loading: () => const SizedBox(height: 100),
            error: (_, __) => const SizedBox.shrink(),
          ),

          ChipStrip(
            chips: [
              for (final (value, label, debts) in [
                (DebtFilter.all, tr('Active'), all.where((d) => !d.isSettled)),
                (DebtFilter.given, tr('Lent'), all.where((d) => d.type == 'given' && !d.isSettled)),
                (DebtFilter.taken, tr('Borrowed'), all.where((d) => d.type == 'taken' && !d.isSettled)),
                (
                  DebtFilter.overdue,
                  tr('Overdue'),
                  all.where((d) => !d.isSettled && (d.dueDate?.isBefore(startOfDay(DateTime.now())) ?? false)),
                ),
                (DebtFilter.settled, tr('Settled'), all.where((d) => d.isSettled)),
              ])
                (
                  label: debts.isEmpty ? label : '$label ${debts.length}',
                  selected: filter == value,
                  onTap: () => ref.read(debtFilterProvider.notifier).state = value,
                ),
            ],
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
              error: (_, __) => EmptyNote(title: tr('Could not load debts')),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'debt_fab',
        tooltip: tr('New debt'),
        onPressed: () => showAddEditDebtModal(context),
        child: const Icon(Icons.add_rounded),
      ),
    );
  }

  Widget _emptyState(BuildContext context, DebtFilter filter) => switch (filter) {
        DebtFilter.settled => EmptyNote(title: tr('No settled debts'), text: tr('What is paid back moves here.')),
        DebtFilter.overdue => EmptyNote(title: tr('Nothing is overdue')),
        DebtFilter.given => EmptyNote(title: tr('No money lent')),
        DebtFilter.taken => EmptyNote(title: tr('No money borrowed')),
        _ => EmptyNote(
            title: tr('No active debts'),
            text: tr('Write down what you lend and borrow, and get reminded in time.'),
            action: tr('New debt'),
            onAction: () => showAddEditDebtModal(context),
          ),
      };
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
          Row(children: [side(tr('To receive'), receive), const SizedBox(width: 8), side(tr('To pay'), pay)]),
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

    return SwipeToDelete(
      id: debt.id,
      confirm: () => _confirmDelete(context),
      onDelete: () => ref.read(databaseProvider).deleteDebt(debt.id),
      child: LineRow(
          onTap: () => _showDebtDetail(context, ref),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PersonMark(debt.personName),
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
                    ActionChip(label: Text(tr('Share reminder')), onPressed: () => _shareReminder(context, debt)),
                  ],
                ),
              ],
            ],
          ),
        ),
    );
  }

  Future<bool?> _confirmDelete(BuildContext context) => showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(tr('Delete debt?')),
          content: Text(
            tr('Delete debt record for "{0}"? All payment records will also be removed.', [debt.personName]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Cancel'))),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(tr('Delete'), style: TextStyle(color: context.me.bad)),
            ),
          ],
        ),
      );

  void _shareReminder(BuildContext context, Debt debt) =>
      showFormSheet<void>(context, DebtShareReminderSheet(debt: debt));

  void _quickSettle(BuildContext context, WidgetRef ref, Debt debt) {
    final remaining = debt.amount - debt.paidAmount;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Settle debt?')),
        content: Text(tr('Mark entire debt for "{0}" as fully settled (Remaining {1})?', [debt.personName, formatMoney(remaining)])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Cancel'))),
          FilledButton(
            onPressed: () async {
              final db = ref.read(databaseProvider);
              await db.settleDebt(debt.id);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: Text(tr('Confirm settle')),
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
    final me = context.me;
    final debts = ref.watch(allDebtsProvider);
    final debt = debts.valueOrNull?.where((d) => d.id == debtId).firstOrNull;
    if (debt == null) {
      return Scaffold(
        appBar: AppBar(),
        body: debts.isLoading
            ? const Center(child: CircularProgressIndicator())
            : EmptyNote(title: tr('Debt record not found')),
      );
    }

    final db = ref.read(databaseProvider);
    final remaining = debt.amount - debt.paidAmount;
    final late = !debt.isSettled && (debt.dueDate?.isBefore(startOfDay(DateTime.now())) ?? false);
    final payments = ref.watch(debtPaymentsProvider(debtId)).valueOrNull ?? const <DebtPayment>[];
    final small = AppTypography.bodyMedium.copyWith(fontSize: 14, color: me.mute);
    final phone = debt.phone?.trim() ?? '';
    final note = debt.note?.trim() ?? '';

    Widget fact(String label, String value, {Color? color}) => LineRow(
          child: Row(
            children: [
              Text(label, style: AppTypography.bodyLarge.copyWith(color: me.mute)),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  value,
                  textAlign: TextAlign.end,
                  style: AppTypography.bodyLarge.copyWith(color: color ?? me.ink),
                ),
              ),
            ],
          ),
        );

    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            tooltip: tr('Edit debt'),
            onPressed: () => showAddEditDebtModal(context, debt: debt),
          ),
          PopupMenuButton<VoidCallback>(
            tooltip: tr('More options'),
            onSelected: (pick) => pick(),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: () => showFormSheet<void>(context, DebtShareReminderSheet(debt: debt)),
                child: Text(tr('Share reminder')),
              ),
              if (debt.isSettled)
                PopupMenuItem(value: () => db.unsettleDebt(debtId), child: Text(tr('Reopen debt')))
              else
                PopupMenuItem(value: () => db.settleDebt(debtId), child: Text(tr('Mark as fully settled'))),
            ],
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(pagePadding, 4, pagePadding, 24),
        children: [
          Text(debt.personName, style: AppTypography.headingLarge.copyWith(color: me.ink)),
          const SizedBox(height: 16),
          Text(
            debt.isSettled ? tr('Settled') : (debt.type == 'given' ? tr('To receive') : tr('To pay')),
            style: AppTypography.bodyMedium.copyWith(color: me.mute),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              formatMoney(debt.isSettled ? debt.amount : remaining),
              style: AppTypography.displayLarge.copyWith(color: me.ink),
            ),
          ),
          if (!debt.isSettled && debt.paidAmount > 0) ...[
            const SizedBox(height: 14),
            LinearProgressIndicator(
              value: debt.amount > 0 ? (debt.paidAmount / debt.amount).clamp(0.0, 1.0) : 0,
              backgroundColor: me.fill,
              color: me.accent,
              minHeight: 8,
              borderRadius: BorderRadius.circular(4),
            ),
            const SizedBox(height: 6),
            Text(tr('{0} of {1} paid back', [formatMoney(debt.paidAmount), formatMoney(debt.amount)]), style: small),
          ],
          const SizedBox(height: 14),
          if (debt.dueDate != null)
            fact(tr('Due date'), DateFormat.yMMMd().format(debt.dueDate!), color: late ? me.bad : null),
          if (phone.isNotEmpty) fact(tr('Phone number'), phone),
          if (debt.linkedToWallet && debt.walletId != null)
            fact(
              tr('Wallet'),
              tr((ref.watch(walletsProvider).valueOrNull ?? const <Wallet>[])
                      .where((w) => w.id == debt.walletId)
                      .firstOrNull
                      ?.name ??
                  'Deleted wallet'),
            ),
          if (note.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Text(note, style: AppTypography.bodyLarge.copyWith(color: me.ink)),
            ),
          const SizedBox(height: 16),
          SectionHead(tr('Payments')),
          if (payments.isEmpty)
            Text(tr('Nothing is paid back yet.'), style: AppTypography.bodyMedium.copyWith(color: me.mute)),
          for (final p in payments)
            SwipeToDelete(
              id: 'payment ${p.id}',
              confirm: () => _confirmPaymentDelete(context, p),
              onDelete: () => db.deleteDebtPayment(p.id, debtId),
              child: LineRow(
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(DateFormat.yMMMd().format(p.paidAt), style: AppTypography.bodyLarge.copyWith(color: me.ink)),
                          if (p.note?.trim().isNotEmpty ?? false) Text(p.note!.trim(), style: small),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(formatMoney(p.amount), style: AppTypography.labelLarge.copyWith(color: me.ink)),
                  ],
                ),
              ),
            ),
        ],
      ),
      bottomNavigationBar: debt.isSettled
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(pagePadding, 8, pagePadding, 16),
                child: FilledButton(
                  onPressed: () => showFormSheet<void>(context, _PaymentSheet(debt: debt)),
                  child: Text(tr('Record payment')),
                ),
              ),
            ),
    );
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
              onPressed: _save,
              child: Text(tr('Save payment')),
            ),
          ),
        ],
      );
}

Future<void> showAddEditDebtModal(BuildContext context, {Debt? debt, DateTime? initialDueDate}) =>
    showFormSheet<void>(context, _AddEditDebtSheet(debt: debt, initialDueDate: initialDueDate));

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

  Future<void> _pickContact() async {
    final contact = await pickContact(context, ref);
    if (contact == null || !mounted) return;
    setState(() {
      _nameCtrl.text = contact.displayName;
      _phoneCtrl.text = contact.phone;
    });
  }

  @override
  Widget build(BuildContext context) {
    final me = context.me;
    final given = _type == 'given';
    return FormSheet(
      title: isEditing ? tr('Edit debt') : tr('New debt'),
      children: [
        SegmentedButton<String>(
          expandedInsets: EdgeInsets.zero,
          showSelectedIcon: false,
          segments: [
            ButtonSegment(value: 'given', label: Text(tr('I lent'))),
            ButtonSegment(value: 'taken', label: Text(tr('I borrowed'))),
          ],
          selected: {_type},
          onSelectionChanged: (v) => setState(() => _type = v.first),
        ),
        const SizedBox(height: 12),
        AmountField(controller: _amountCtrl, autofocus: !isEditing),
        const SizedBox(height: 12),
        TextField(
          controller: _nameCtrl,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            hintText: given ? tr('To whom') : tr('From whom'),
            suffixIcon: IconButton(
              icon: const Icon(Icons.contacts_outlined),
              tooltip: tr('Pick from contacts'),
              onPressed: _pickContact,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Tile(
          padding: const EdgeInsets.fromLTRB(20, 0, 4, 0),
          onTap: () async {
            final date = await showDatePicker(
              context: context,
              initialDate: _dueDate ?? DateTime.now().add(const Duration(days: 7)),
              firstDate: DateTime(2000),
              lastDate: DateTime(DateTime.now().year + 20),
            );
            if (date != null) setState(() => _dueDate = date);
          },
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _dueDate == null ? tr('Due date (optional)') : DateFormat.yMMMEd().format(_dueDate!),
                  style: AppTypography.bodyLarge.copyWith(color: _dueDate == null ? me.mute : me.ink),
                ),
              ),
              if (_dueDate == null)
                const SizedBox(height: 48)
              else
                IconButton(
                  icon: Icon(Icons.close_rounded, size: 20, color: me.mute),
                  tooltip: tr('Clear due date'),
                  onPressed: () => setState(() => _dueDate = null),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _phoneCtrl,
          keyboardType: TextInputType.phone,
          decoration: InputDecoration(hintText: tr('Phone (optional)')),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _noteCtrl,
          minLines: 1,
          maxLines: 3,
          decoration: InputDecoration(hintText: tr('Note (optional)')),
        ),
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _linkToWallet,
          title: Text(given ? tr('Take it out of a wallet') : tr('Put it into a wallet')),
          onChanged: (v) => setState(() => _linkToWallet = v),
        ),
        if (_linkToWallet)
          WalletPicker(selected: _walletId, allowNone: false, onChanged: (id) => setState(() => _walletId = id)),
        const SizedBox(height: 20),
        SizedBox(width: double.infinity, child: FilledButton(onPressed: _save, child: Text(tr('Save')))),
      ],
    );
  }
}
