import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/notice.dart';
import '../../../../core/l10n/tr.dart';

final trashProvider = StreamProvider<List<TrashItem>>((ref) => ref.watch(databaseProvider).watchTrash());

class TrashScreen extends ConsumerWidget {
  const TrashScreen({super.key});

  static ({String label, IconData icon}) _kind(String type) => switch (type) {
        'todo' => (label: tr('Task'), icon: Icons.check_circle_outline_rounded),
        'note' => (label: tr('Note'), icon: Icons.note_alt_outlined),
        'routine' => (label: tr('Routine'), icon: Icons.loop_rounded),
        'routine_item' => (label: tr('Routine step'), icon: Icons.checklist_rounded),
        'transaction' => (label: tr('Transaction'), icon: Icons.receipt_long_outlined),
        'link' => (label: tr('Link'), icon: Icons.link_rounded),
        'habit' => (label: tr('Habit'), icon: Icons.trending_up_rounded),
        'debt' => (label: tr('Debt'), icon: Icons.handshake_outlined),
        'diary' => (label: tr('Diary entry'), icon: Icons.menu_book_outlined),
        _ => (label: tr('Item'), icon: Icons.delete_outline_rounded),
      };

  static String _deletedOn(DateTime at) {
    final now = DateTime.now();
    final days = DateTime.utc(now.year, now.month, now.day).difference(DateTime.utc(at.year, at.month, at.day)).inDays;
    return switch (days) {
      <= 0 => tr('Deleted today'),
      1 => tr('Deleted yesterday'),
      _ => tr('Deleted {0} days ago', [days]),
    };
  }

  Future<bool> _confirm(BuildContext context, String title, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(tr('This cannot be undone.')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: Text(tr('Cancel'))),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(action, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          ],
        ),
      ) ??
      false;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final db = ref.watch(databaseProvider);
    final items = ref.watch(trashProvider).valueOrNull;

    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Trash')),
        actions: [
          if (items != null && items.isNotEmpty)
            TextButton(
              onPressed: () async {
                if (await _confirm(context, tr('Empty the trash?'), tr('Empty trash'))) await db.emptyTrash();
              },
              child: Text(tr('Empty')),
            ),
        ],
      ),
      body: items == null
          ? const Center(child: CircularProgressIndicator())
          : items.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.delete_outline_rounded, size: 48, color: scheme.onSurfaceVariant),
                        const SizedBox(height: 12),
                        Text(tr('Trash is empty'), style: AppTypography.headingSmall.copyWith(color: scheme.onSurface)),
                        const SizedBox(height: 4),
                        Text(
                          tr('What you delete stays here for 30 days.'),
                          textAlign: TextAlign.center,
                          style: AppTypography.bodyMedium.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: 24),
                  itemCount: items.length + 1,
                  itemBuilder: (context, i) {
                    if (i == 0) {
                      return Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                        child: Text(
                          tr('Items are removed for good after 30 days.'),
                          style: AppTypography.bodySmall.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      );
                    }
                    final item = items[i - 1];
                    final kind = _kind(item.entityType);
                    return ListTile(
                      leading: Icon(kind.icon, color: scheme.onSurfaceVariant),
                      title: Text(
                        item.title.trim().isEmpty ? tr('Untitled') : item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text('${kind.label} · ${_deletedOn(item.deletedAt)}'),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: tr('Restore'),
                            icon: const Icon(Icons.restore_rounded),
                            onPressed: () async {
                              final done = await db.restoreFromTrash(item.id);
                              if (!context.mounted) return;
                              done
                                  ? showNotice(context, tr('Restored'), error: false)
                                  : showNotice(context, tr('This cannot be restored, because what it belonged to is gone.'));
                            },
                          ),
                          IconButton(
                            tooltip: tr('Delete for good'),
                            icon: Icon(Icons.delete_forever_outlined, color: scheme.error),
                            onPressed: () async {
                              if (await _confirm(context, tr('Delete for good?'), tr('Delete'))) await db.deleteTrashItem(item.id);
                            },
                          ),
                        ],
                      ),
                    );
                  },
                ),
    );
  }
}
