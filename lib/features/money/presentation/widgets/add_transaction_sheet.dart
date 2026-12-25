import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/providers/activity_log_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/delete_with_undo.dart';
import '../../../../core/widgets/form_sheet.dart';
import '../../../../core/widgets/notice.dart';
import '../../../../providers/auth_provider.dart';
import '../../data/last_wallet.dart';
import '../../data/money_provider.dart';
import 'amount_field.dart';
import 'category_picker.dart';
import 'manage_wallets_sheet.dart';
import 'wallet_picker.dart';
import '../../../../core/l10n/tr.dart';

typedef TransactionDraft = ({String type, double? amount, String title, String category, int? walletId});

class AddTransactionSheet extends ConsumerStatefulWidget {
  final Transaction? transaction;
  final DateTime? initialDate;

  /// What was already filled in elsewhere.
  final TransactionDraft? draft;
  const AddTransactionSheet({super.key, this.transaction, this.initialDate, this.draft});

  @override
  ConsumerState<AddTransactionSheet> createState() => _AddTransactionSheetState();
}

class _AddTransactionSheetState extends ConsumerState<AddTransactionSheet> {
  late final _amount = TextEditingController(text: switch (_old?.amount ?? _draft?.amount) { final a? => editableAmount(a), _ => '' });
  late final _title = TextEditingController(text: _old?.title ?? _draft?.title);
  late final _note = TextEditingController(text: _old?.note);
  late String _type = _old?.type ?? _draft?.type ?? 'expense';
  late String _category = _old?.category ?? _draft?.category ?? 'Food';
  late DateTime _date = _old?.date ?? _onDay(widget.initialDate ?? DateTime.now());
  late int? _walletId = _old?.walletId ?? _draft?.walletId;
  late bool _recurring = _old?.isRecurring ?? false;
  late String _pattern = _old?.recurringPattern ?? 'monthly';
  late String? _receipt = _old?.receiptPath;
  bool _saving = false;

  Transaction? get _old => widget.transaction;
  TransactionDraft? get _draft => widget.draft;

  /// Keeps the time of day, so entries of one day stay in order.
  static DateTime _onDay(DateTime day) {
    final now = DateTime.now();
    return DateTime(day.year, day.month, day.day, now.hour, now.minute, now.second);
  }

  @override
  void initState() {
    super.initState();
    if (_old == null) {
      likelyWallet(ref).then((id) {
        if (mounted) setState(() => _walletId ??= id);
      });
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    _title.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final amount = parseAmount(_amount.text);
    if (amount == null || amount <= 0) return showNotice(context, tr('Enter an amount'));
    setState(() => _saving = true);
    final title = _title.text.trim().isEmpty ? _category : _title.text.trim();
    final note = _note.text.trim();
    try {
      await ref.read(databaseProvider).saveTransaction(TransactionsCompanion(
            id: _old == null ? const Value.absent() : Value(_old!.id),
            amount: Value(amount),
            type: Value(_type),
            title: Value(title),
            category: Value(_category),
            note: Value(note.isEmpty ? null : note),
            date: Value(_date),
            walletId: Value(_walletId),
            isRecurring: Value(_recurring),
            recurringPattern: Value(_recurring ? _pattern : null),
            receiptPath: Value(_receipt),
            createdAt: Value(_old?.createdAt ?? DateTime.now()),
          ));
      await rememberWallet(_walletId);
      ref.read(activityLogProvider.notifier).log(
            type: _old == null ? 'add' : 'update',
            entityType: 'transaction',
            entityTitle: title,
          );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showNotice(context, tr('Could not save: {0}', [e]));
    }
  }

  Future<void> _delete() async {
    final tx = _old!;
    final navigator = Navigator.of(context);
    await deleteWithUndo(
      navigator.context,
      ref,
      type: 'transaction',
      id: tx.id,
      title: tx.title,
      message: tr('Transaction deleted'),
      delete: (db) => db.deleteTransaction(tx.id),
    );
    navigator.pop();
  }

  Future<void> _addReceipt() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: Text(tr('Take a photo')),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(tr('Choose from gallery')),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;
    try {
      final photo = await ref
          .read(authProvider.notifier)
          .withoutAutoLock(() => ImagePicker().pickImage(source: source, maxWidth: 1600, imageQuality: 80));
      if (photo == null) return;
      final docs = await getApplicationDocumentsDirectory();
      final relative = p.join('receipts', '${DateTime.now().microsecondsSinceEpoch}.jpg');
      final file = File(p.join(docs.path, relative));
      await file.parent.create(recursive: true);
      await file.writeAsBytes(await photo.readAsBytes());
      if (mounted) setState(() => _receipt = relative);
    } catch (_) {
      if (mounted) showNotice(context, tr('Could not add the photo'));
    }
  }

  @override
  Widget build(BuildContext context) {
    return FormSheet(
      title: _old == null ? tr('New transaction') : tr('Edit transaction'),
      actions: [
        if (_old != null)
          IconButton(
            icon: Icon(Icons.delete_outline_rounded, color: context.me.bad),
            tooltip: tr('Delete'),
            onPressed: _delete,
          ),
      ],
      children: [
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<String>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: 'expense', label: Text(tr('Expense'))),
              ButtonSegment(value: 'income', label: Text(tr('Income'))),
            ],
            selected: {_type},
            onSelectionChanged: (s) => setState(() {
              _type = s.first;
              _category = _type == _old?.type
                  ? _old!.category
                  : (_type == 'income' ? incomeCategories : expenseCategories).first;
            }),
          ),
        ),
        const SizedBox(height: 16),
        AmountField(controller: _amount, autofocus: _old == null),
        const SizedBox(height: 12),
        TextField(
          controller: _title,
          maxLength: 200,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(labelText: tr('Title'), hintText: tr(_category), counterText: ''),
        ),
        SheetLabel(tr('Category')),
        CategoryPicker(type: _type, selected: _category, onChanged: (c) => setState(() => _category = c)),
        SheetLabel(
          tr('Wallet'),
          trailing: TextButton.icon(
            icon: const Icon(Icons.add_rounded, size: 18),
            label: Text(tr('Add wallet')),
            onPressed: () => showFormSheet<void>(context, const AddEditWalletSheet()),
          ),
        ),
        WalletPicker(selected: _walletId, onChanged: (id) => setState(() => _walletId = id)),
        if (_walletId == null)
          Text(tr('No wallet chosen: no balance will change.'), style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.error)),
        const SizedBox(height: 8),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.calendar_today_outlined),
          title: Text(DateFormat('EEE, d MMM yyyy').format(_date)),
          trailing: const Icon(Icons.edit_calendar_outlined, size: 20),
          onTap: () async {
            final day = await showDatePicker(
              context: context,
              initialDate: _date,
              firstDate: DateTime(2000),
              lastDate: DateTime(DateTime.now().year + 5, 12, 31),
            );
            if (day != null) {
              setState(() => _date = DateTime(day.year, day.month, day.day, _date.hour, _date.minute, _date.second));
            }
          },
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          secondary: const Icon(Icons.repeat_rounded),
          title: Text(tr('Recurring')),
          subtitle: Text(tr('Added by itself from now on')),
          value: _recurring,
          onChanged: (v) => setState(() => _recurring = v),
        ),
        if (_recurring)
          Wrap(
            spacing: 8,
            children: [
              for (final (value, label) in [
                ('daily', tr('Daily')),
                ('weekly', tr('Weekly')),
                ('monthly', tr('Monthly')),
                ('yearly', tr('Yearly')),
              ])
                ChoiceChip(
                  label: Text(label),
                  selected: _pattern == value,
                  onSelected: (_) => setState(() => _pattern = value),
                ),
            ],
          ),
        const SizedBox(height: 8),
        TextField(
          controller: _note,
          minLines: 1,
          maxLines: 4,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(labelText: tr('Note (optional)')),
        ),
        const SizedBox(height: 12),
        if (!kIsWeb)
          _receipt == null
              ? OutlinedButton.icon(
                  icon: const Icon(Icons.receipt_long_outlined),
                  label: Text(tr('Add receipt photo')),
                  onPressed: _addReceipt,
                )
              : _ReceiptPreview(path: _receipt!, onRemove: () => setState(() => _receipt = null)),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          height: 50,
          child: FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(tr('Save')),
          ),
        ),
      ],
    );
  }
}

class _ReceiptPreview extends StatelessWidget {
  const _ReceiptPreview({required this.path, required this.onRemove});

  final String path;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: getApplicationDocumentsDirectory(),
        builder: (context, docs) {
          if (!docs.hasData) return const SizedBox(height: 72);
          final file = File(p.join(docs.data!.path, path));
          return ListTile(
            contentPadding: EdgeInsets.zero,
            leading: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.file(
                file,
                width: 56,
                height: 56,
                cacheWidth: 168,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_outlined),
              ),
            ),
            title: Text(tr('Receipt')),
            subtitle: Text(tr('Tap to view')),
            onTap: () => showDialog<void>(
              context: context,
              builder: (_) => Dialog(child: InteractiveViewer(child: Image.file(file))),
            ),
            trailing: IconButton(
              icon: const Icon(Icons.close_rounded),
              tooltip: tr('Remove receipt'),
              onPressed: onRemove,
            ),
          );
        },
      );
}
