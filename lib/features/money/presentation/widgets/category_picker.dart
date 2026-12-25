import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/database/database_provider.dart';
import '../../../../core/widgets/notice.dart';
import '../../data/money_provider.dart';

class CategoryPicker extends ConsumerWidget {
  const CategoryPicker({super.key, required this.type, required this.selected, required this.onChanged});

  final String type;
  final String selected;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final custom = (ref.watch(customCategoriesProvider).valueOrNull ?? const []).where((c) => c.type == type).toList();
    final names = [
      ...type == 'income' ? incomeCategories : expenseCategories,
      for (final c in custom) c.name,
    ];
    // Entries made by a debt, or with a category deleted since, keep theirs.
    if (!names.contains(selected)) names.add(selected);

    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final name in names)
          GestureDetector(
            onLongPress: () {
              final match = custom.where((c) => c.name == name).firstOrNull;
              if (match != null) _confirmDelete(context, ref, match.id, name);
            },
            child: ChoiceChip(
              avatar: Icon(categoryIcon(name), size: 16),
              label: Text(name),
              selected: selected == name,
              showCheckmark: false,
              onSelected: (_) => onChanged(name),
            ),
          ),
        ActionChip(
          avatar: const Icon(Icons.add_rounded, size: 16),
          label: const Text('New'),
          tooltip: 'Add your own category. Long press one of yours to delete it.',
          onPressed: () => _add(context, ref, names),
        ),
      ],
    );
  }

  Future<void> _add(BuildContext context, WidgetRef ref, List<String> existing) async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New category'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 30,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'Rent, Pets, Tuition…'),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, controller.text), child: const Text('Add')),
        ],
      ),
    );
    final clean = name?.trim() ?? '';
    if (clean.isEmpty) return;
    final same = existing.where((n) => n.toLowerCase() == clean.toLowerCase()).firstOrNull;
    if (same == null) await ref.read(databaseProvider).addCustomCategory(clean, type);
    onChanged(same ?? clean);
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref, int id, String name) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete "$name"?'),
        content: const Text('Entries that already use it keep their category.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(databaseProvider).deleteCustomCategory(id);
    if (context.mounted) showNotice(context, 'Category deleted', error: false);
  }
}
