import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/app_database.dart';
import '../../core/database/database_provider.dart';
import '../../core/l10n/tr.dart';
import '../../core/providers/activity_log_provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/recurrence.dart';
import '../../core/widgets/form_sheet.dart';
import '../../core/widgets/me_widgets.dart';
import '../../core/widgets/notice.dart';
import '../money/data/last_wallet.dart';
import '../money/data/money_provider.dart';
import '../money/presentation/widgets/add_transaction_sheet.dart';
import '../money/presentation/widgets/category_picker.dart';
import '../money/presentation/widgets/wallet_picker.dart';
import '../notes/presentation/screens/note_editor_screen.dart';
import '../todo/presentation/widgets/add_edit_todo_sheet.dart';

enum AddKind { task, expense, income, note }

Future<void> showAddSheet(BuildContext context, {AddKind kind = AddKind.task}) =>
    showFormSheet<void>(context, AddSheet(kind: kind));

/// Adds the usual things with a few taps. Everything else is behind "More
/// options", which opens the full form with what was already typed.
class AddSheet extends ConsumerStatefulWidget {
  const AddSheet({super.key, this.kind = AddKind.task});

  final AddKind kind;

  @override
  ConsumerState<AddSheet> createState() => _AddSheetState();
}

class _AddSheetState extends ConsumerState<AddSheet> {
  late AddKind _kind = widget.kind;
  final _text = TextEditingController();
  final _amount = TextEditingController();
  int? _dueIn = 0;
  late String _category = _firstCategory;
  int? _walletId;
  bool _saving = false;

  bool get _isMoney => _kind == AddKind.expense || _kind == AddKind.income;
  String get _type => _kind == AddKind.income ? 'income' : 'expense';
  String get _firstCategory => (_kind == AddKind.income ? incomeCategories : expenseCategories).first;
  DateTime? get _due => _dueIn == null ? null : addDays(startOfDay(DateTime.now()), _dueIn!);

  @override
  void initState() {
    super.initState();
    likelyWallet(ref).then((id) {
      if (mounted) setState(() => _walletId ??= id);
    });
  }

  @override
  void dispose() {
    _text.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final text = _text.text.trim();
    final amount = parseAmount(_amount.text);
    if (_isMoney && (amount == null || amount <= 0)) return showNotice(context, tr('Enter an amount'));
    if (!_isMoney && text.isEmpty) {
      return showNotice(context, _kind == AddKind.task ? tr('Enter a title') : tr('Write something first'));
    }
    _saving = true;
    final db = ref.read(databaseProvider);
    final now = DateTime.now();
    var title = text;
    final String entity;
    switch (_kind) {
      case AddKind.task:
        entity = 'task';
        await db.addTodo(
          TodosCompanion.insert(title: text, dueDate: Value(_due), createdAt: now, updatedAt: now),
        );
      case AddKind.note:
        entity = 'note';
        final lines = text.split('\n');
        title = lines.first.characters.take(100).toString();
        await db.addNote(NotesCompanion.insert(
          title: title,
          content: Value(lines.length > 1 || title != lines.first ? text : ''),
          createdAt: now,
          updatedAt: now,
        ));
      case AddKind.expense || AddKind.income:
        entity = 'transaction';
        if (title.isEmpty) title = _category;
        await db.saveTransaction(TransactionsCompanion.insert(
          amount: amount!,
          type: _type,
          title: title,
          category: _category,
          date: now,
          walletId: Value(_walletId),
          createdAt: now,
        ));
        await rememberWallet(_walletId);
    }
    ref.read(activityLogProvider.notifier).log(type: 'add', entityType: entity, entityTitle: title);
    HapticFeedback.mediumImpact();
    if (mounted) Navigator.pop(context);
  }

  void _more() {
    final navigator = Navigator.of(context)..pop();
    final text = _text.text.trim();
    switch (_kind) {
      case AddKind.task:
        showFormSheet<void>(navigator.context, AddEditTodoSheet(initialTitle: text, initialDueDate: _due));
      case AddKind.note:
        navigator.push(MaterialPageRoute<void>(builder: (_) => NoteEditorScreen(initialContent: text)));
      case AddKind.expense || AddKind.income:
        showFormSheet<void>(
          navigator.context,
          AddTransactionSheet(
            draft: (type: _type, amount: parseAmount(_amount.text), title: text, category: _category, walletId: _walletId),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = context.me;
    final often = _isMoney ? ref.watch(oftenAddedProvider(_type)) : const <Transaction>[];
    return FormSheet(
      title: tr('Add'),
      children: [
        Row(
          children: [
            for (final (kind, label) in [
              (AddKind.task, tr('Task')),
              (AddKind.expense, tr('Expense')),
              (AddKind.income, tr('Income')),
              (AddKind.note, tr('Note')),
            ])
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(left: kind == AddKind.task ? 0 : 6),
                  child: Semantics(
                    selected: _kind == kind,
                    button: true,
                    child: Tile(
                      color: _kind == kind ? me.accent : null,
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
                      onTap: () => setState(() {
                        _kind = kind;
                        _category = _firstCategory;
                      }),
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            label,
                            style: AppTypography.labelLarge.copyWith(color: _kind == kind ? me.onAccent : me.ink),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 14),
        if (_isMoney) ...[
          TextField(
            key: const ValueKey('amount'),
            controller: _amount,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d.,০-৯]'))],
            style: AppTypography.displayLarge.copyWith(color: me.ink),
            decoration: InputDecoration(
              filled: false,
              isDense: true,
              contentPadding: EdgeInsets.zero,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              hintText: '0',
              hintStyle: AppTypography.displayLarge.copyWith(color: me.mute),
              prefixText: currencySymbol,
              prefixStyle: AppTypography.displayLarge.copyWith(color: me.mute),
              semanticCounterText: tr('Amount'),
            ),
          ),
          if (often.isNotEmpty) ...[
            SheetLabel(tr('You often add')),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (i, t) in often.indexed) ...[if (i > 0) const SizedBox(width: 8), Expanded(child: _quick(t))],
              ],
            ),
          ],
          const SizedBox(height: 14),
          TextField(
            key: const ValueKey('name'),
            controller: _text,
            maxLength: 200,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(hintText: tr('What was it for?'), counterText: ''),
          ),
          SheetLabel(tr('Category')),
          CategoryPicker(
            type: _type,
            selected: _category,
            onChanged: (c) => setState(() => _category = c),
            short: true,
          ),
          SheetLabel(tr('Wallet')),
          WalletPicker(selected: _walletId, onChanged: (id) => setState(() => _walletId = id)),
        ] else
          TextField(
            key: ValueKey(_kind),
            controller: _text,
            autofocus: true,
            minLines: _kind == AddKind.note ? 4 : 1,
            maxLines: _kind == AddKind.note ? 8 : 3,
            maxLength: _kind == AddKind.note ? null : 200,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              hintText: _kind == AddKind.note ? tr('Write a note') : tr('What needs to be done?'),
              counterText: '',
            ),
          ),
        if (_kind == AddKind.task) ...[
          SheetLabel(tr('When')),
          Wrap(
            spacing: 8,
            children: [
              for (final (days, label) in [(0, tr('Today')), (1, tr('Tomorrow')), (null, tr('Someday'))])
                ChoiceChip(
                  label: Text(label),
                  selected: _dueIn == days,
                  onSelected: (_) => setState(() => _dueIn = days),
                ),
            ],
          ),
        ],
        const SizedBox(height: 20),
        SizedBox(width: double.infinity, child: FilledButton(onPressed: _save, child: Text(tr('Save')))),
        const SizedBox(height: 4),
        SizedBox(width: double.infinity, child: TextButton(onPressed: _more, child: Text(tr('More options')))),
      ],
    );
  }

  Widget _quick(Transaction t) {
    final me = context.me;
    final on = _text.text == t.title && parseAmount(_amount.text) == t.amount;
    final color = on ? me.onSoft : me.ink;
    return Semantics(
      selected: on,
      button: true,
      child: Tile(
        color: on ? me.soft : null,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        onTap: () => setState(() {
          _text.text = t.title;
          _amount.text = editableAmount(t.amount);
          _category = t.category;
          _walletId = t.walletId ?? _walletId;
        }),
        child: SizedBox(
          width: double.infinity,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr(t.title),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.bodyMedium.copyWith(color: color),
              ),
              Text(
                formatMoney(t.amount),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.labelLarge.copyWith(color: color, fontSize: 16),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
