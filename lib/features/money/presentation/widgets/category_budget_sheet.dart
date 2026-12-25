import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/l10n/tr.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/form_sheet.dart';
import '../../../../core/widgets/me_widgets.dart';
import '../../../../core/widgets/notice.dart';
import '../../data/money_provider.dart';
import 'amount_field.dart';

/// Monthly limits for single categories.
class CategoryBudgetSheet extends ConsumerWidget {
  const CategoryBudgetSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = context.me;
    final month = ref.watch(selectedMonthProvider);
    final limits = ref.watch(categoryBudgetProgressListProvider);
    final small = AppTypography.bodyMedium.copyWith(fontSize: 14, color: me.mute);

    return FormSheet(
      title: tr('Category budgets'),
      subtitle: DateFormat.yMMMM().format(month),
      children: [
        if (limits.hasError)
          EmptyNote(title: tr('Could not load the budgets'))
        else if (limits.valueOrNull?.isEmpty ?? false)
          EmptyNote(
            title: tr('No limits yet'),
            text: tr('Set a limit for food, transport or bills, and see here how much of it is used.'),
          )
        else
          for (final item in limits.valueOrNull ?? const <CategoryBudgetStatus>[])
            LineRow(
              onTap: () => showFormSheet<void>(context, _LimitSheet(category: item.category, limit: item.budgetAmount)),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(categoryIcon(item.category), size: 22, color: me.mute),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(tr(item.category), style: AppTypography.bodyLarge.copyWith(color: me.ink)),
                        ),
                        const SizedBox(width: 10),
                        Text(formatMoney(item.spentAmount), style: AppTypography.labelLarge.copyWith(color: me.ink)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(
                      value: item.progress.clamp(0.0, 1.0),
                      backgroundColor: me.fill,
                      color: item.alertLevel == 'exceeded' ? me.bad : me.accent,
                      minHeight: 6,
                      borderRadius: BorderRadius.circular(3),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      item.spentAmount > item.budgetAmount
                          ? tr('Over budget by {0}', [formatMoney(item.spentAmount - item.budgetAmount)])
                          : tr('{0} left of {1}', [
                              formatMoney(item.budgetAmount - item.spentAmount),
                              formatMoney(item.budgetAmount),
                            ]),
                      style: small.copyWith(color: item.spentAmount > item.budgetAmount ? me.bad : null),
                    ),
                  ],
                ),
              ),
            ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: () => showFormSheet<void>(context, const _LimitSheet()),
            child: Text(tr('Add a limit')),
          ),
        ),
      ],
    );
  }
}

class _LimitSheet extends ConsumerStatefulWidget {
  const _LimitSheet({this.category, this.limit});

  /// Null for a new limit.
  final String? category;
  final double? limit;

  @override
  ConsumerState<_LimitSheet> createState() => _LimitSheetState();
}

class _LimitSheetState extends ConsumerState<_LimitSheet> {
  late final _amount = TextEditingController(text: widget.limit == null ? '' : editableAmount(widget.limit!));
  late String? _category = widget.category;

  String get _month {
    final month = ref.read(selectedMonthProvider);
    return '${month.year}-${month.month.toString().padLeft(2, '0')}';
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _save() {
    final amount = parseAmount(_amount.text);
    if (_category == null) return showNotice(context, tr('Choose a category'));
    if (amount == null || amount <= 0) return showNotice(context, tr('Enter an amount'));
    ref.read(databaseProvider).setCategoryBudget(_month, _category!, amount);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final categories = [
      ...expenseCategories.where((c) => !debtCategories.contains(c)),
      for (final c in ref.watch(customCategoriesProvider).valueOrNull ?? const <CustomCategory>[])
        if (c.type == 'expense') c.name,
    ];
    return FormSheet(
      title: widget.category == null ? tr('Add a limit') : tr(widget.category!),
      subtitle: tr('For one month'),
      actions: [
        if (widget.category != null)
          IconButton(
            icon: const Icon(Icons.delete_outline_rounded),
            tooltip: tr('Remove limit'),
            onPressed: () {
              ref.read(databaseProvider).deleteCategoryBudget(_month, widget.category!);
              Navigator.pop(context);
            },
          ),
      ],
      children: [
        AmountField(controller: _amount, autofocus: true),
        if (widget.category == null) ...[
          SheetLabel(tr('Category')),
          Wrap(
            spacing: 8,
            children: [
              for (final c in categories)
                ChoiceChip(
                  label: Text(tr(c)),
                  selected: _category == c,
                  onSelected: (_) => setState(() => _category = c),
                ),
            ],
          ),
        ],
        const SizedBox(height: 20),
        SizedBox(width: double.infinity, child: FilledButton(onPressed: _save, child: Text(tr('Save')))),
      ],
    );
  }
}
