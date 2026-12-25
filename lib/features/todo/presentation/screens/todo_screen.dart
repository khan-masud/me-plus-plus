import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/l10n/tr.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/me_widgets.dart';
import '../../../../core/widgets/notice.dart';
import '../../data/due.dart';
import '../../data/todo_provider.dart';
import '../widgets/task_row.dart';

class TodoScreen extends ConsumerStatefulWidget {
  const TodoScreen({super.key});

  @override
  ConsumerState<TodoScreen> createState() => _TodoScreenState();
}

class _TodoScreenState extends ConsumerState<TodoScreen> {
  final _search = TextEditingController();
  bool _searching = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _closeSearch() {
    _search.clear();
    ref.read(todoSearchProvider.notifier).state = '';
    setState(() => _searching = false);
  }

  /// Only within one group and one priority: both decide the order themselves.
  void _move(List<Object> rows, int from, int to) {
    final moved = rows[from];
    // The heading of the first group stays on top.
    if (from == to || to == 0 || moved is! Todo) return;
    final after = to > from;
    var target = rows[to];
    if (target is! Todo) target = rows[after ? to - 1 : to + 1];
    if (target is! Todo || target.id == moved.id) return;
    final now = DateTime.now();
    final group = groupOf(moved, now);
    final otherDay = group.showsDay && moved.dueDate != target.dueDate;
    if (otherDay || group != groupOf(target, now) || moved.isCompleted != target.isCompleted) {
      return showNotice(context, tr('Tap the task to change its date.'), error: false);
    }
    if (moved.priority != target.priority) {
      return showNotice(
        context,
        tr('Tasks are sorted by priority. Change the priority to move it further.'),
        error: false,
      );
    }
    final all = ref.read(allTodosStreamProvider).valueOrNull ?? const <Todo>[];
    ref.read(databaseProvider).updateTodoSortOrders([
      for (final (i, id) in reorderTodos(all, moved, target, after: after).indexed) (id: id, sortOrder: i),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final showDone = ref.watch(showDoneTasksProvider);
    final query = ref.watch(todoSearchProvider);
    final groups = ref.watch(todoGroupsProvider);
    final done = ref.watch(todoCountsProvider).valueOrNull?.completed ?? 0;

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(pagePadding, 20, pagePadding, 8),
              child: _searching
                  ? TextField(
                      controller: _search,
                      autofocus: true,
                      onChanged: (v) => ref.read(todoSearchProvider.notifier).state = v,
                      decoration: InputDecoration(
                        hintText: tr('Search tasks, tags, descriptions...'),
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: IconButton(
                          icon: const Icon(Icons.close_rounded),
                          tooltip: tr('Clear search'),
                          onPressed: _closeSearch,
                        ),
                      ),
                    )
                  : PageTitle(
                      tr('Tasks'),
                      actions: [
                        if (done > 0 || showDone)
                          FilterChip(
                            label: Text(tr('Done')),
                            selected: showDone,
                            onSelected: (v) => ref.read(showDoneTasksProvider.notifier).state = v,
                          ),
                        RoundButton(
                          icon: Icons.search_rounded,
                          label: tr('Search tasks'),
                          onTap: () => setState(() => _searching = true),
                        ),
                      ],
                    ),
            ),
            Expanded(
              child: groups.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (_, __) => EmptyNote(
                  title: tr('Could not load tasks'),
                  action: tr('Try again'),
                  onAction: () => ref.invalidate(allTodosStreamProvider),
                ),
                data: (groups) {
                  if (groups.isEmpty) {
                    if (query.trim().isNotEmpty) {
                      return EmptyNote(title: tr('No matching tasks'), text: tr('Try another word or tag.'));
                    }
                    return showDone
                        ? EmptyNote(title: tr('No completed tasks'), text: tr('Tasks you tick off are kept here.'))
                        : EmptyNote(title: tr('No tasks yet'), text: tr('Tap + to add what you have to do.'));
                  }
                  final rows = <Object>[
                    for (final g in groups) ...[g, ...g.tasks],
                  ];
                  final sortable = !showDone && query.trim().isEmpty;
                  return ReorderableListView.builder(
                    padding: const EdgeInsets.fromLTRB(pagePadding, 4, pagePadding, 24),
                    buildDefaultDragHandles: false,
                    proxyDecorator: (child, _, __) => Material(color: context.me.fill, child: child),
                    itemCount: rows.length,
                    onReorderItem: (from, to) => _move(rows, from, to),
                    itemBuilder: (context, i) {
                      final row = rows[i];
                      if (row is TodoGroup) return _GroupHead(row, first: i == 0, key: ValueKey(row.group));
                      final todo = row as Todo;
                      return ReorderableDelayedDragStartListener(
                        key: ValueKey(todo.id),
                        index: i,
                        enabled: sortable && !todo.isCompleted,
                        child: TaskRow(todo: todo, details: true, showDay: groupOf(todo, DateTime.now()).showsDay),
                      );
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
}

class _GroupHead extends StatelessWidget {
  const _GroupHead(this.group, {super.key, required this.first});

  final TodoGroup group;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final done = group.tasks.where((t) => t.isCompleted).length;
    return Padding(
      padding: EdgeInsets.only(top: first ? 0 : 18),
      child: SectionHead(
        group.group.label,
        color: group.group == TaskGroup.late ? context.me.bad : null,
        trailing: Text(
          group.group == TaskGroup.today
              ? tr('{0} of {1} done', [done, group.tasks.length])
              : '${group.tasks.length}',
          style: AppTypography.bodyMedium.copyWith(fontSize: 14, color: context.me.mute),
        ),
      ),
    );
  }
}
