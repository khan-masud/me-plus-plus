import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/l10n/tr.dart';
import '../../../../core/providers/activity_log_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/delete_with_undo.dart';
import '../../../../core/widgets/form_sheet.dart';
import '../../../../core/widgets/me_widgets.dart';
import '../../../../core/widgets/task_checkbox.dart';
import '../../data/due.dart';
import '../../data/todo_provider.dart';
import 'add_edit_todo_sheet.dart';

Future<void> toggleTodo(BuildContext context, WidgetRef ref, Todo todo) async {
  HapticFeedback.mediumImpact();
  final messenger = ScaffoldMessenger.of(context);
  final log = ref.read(activityLogProvider.notifier);
  final next = await ref.read(databaseProvider).completeTodoWithRecurrence(todo.id, !todo.isCompleted);
  log.log(type: 'update', entityType: 'task', entityTitle: todo.title);
  if (next?.dueDate != null) {
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(tr('Done. Next time: {0}', [dueLabel(next!.dueDate!, DateTime.now())]))));
  }
}

List<String> todoTags(Todo todo) {
  try {
    final tags = jsonDecode(todo.tags);
    return tags is List ? tags.cast<String>() : const [];
  } catch (_) {
    return const [];
  }
}

/// A task with its steps under it. Tap the text to change it, swipe to delete.
class TaskRow extends ConsumerStatefulWidget {
  const TaskRow({super.key, required this.todo, this.details = false, this.showDay = false});

  final Todo todo;

  /// Shows the description, tags, reminder and so on under the title.
  final bool details;

  /// Shows the date and not only the time.
  final bool showDay;

  @override
  ConsumerState<TaskRow> createState() => _TaskRowState();
}

class _TaskRowState extends ConsumerState<TaskRow> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final me = context.me;
    final todo = widget.todo;
    final now = DateTime.now();
    final late = isOverdue(todo, now);
    final due = todo.dueDate;
    final steps = ref.watch(subTasksProvider(todo.id)).valueOrNull ?? const <SubTask>[];
    final when = due == null || todo.isCompleted
        ? null
        : late || widget.showDay
            ? dueLabel(due, now)
            : isAllDay(due)
                ? null
                : DateFormat.jm().format(due);

    final under = widget.details || late || steps.isNotEmpty;

    return Dismissible(
      key: ValueKey('swipe ${todo.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
        color: me.bad,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        child: Icon(Icons.delete_outline_rounded, color: me.onAccent),
      ),
      onDismissed: (_) => deleteWithUndo(
        context,
        ref,
        type: 'todo',
        id: todo.id,
        entityType: 'task',
        title: todo.title,
        message: tr('Task deleted'),
        delete: (db) => db.deleteTodo(todo.id),
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: me.line))),
        child: Column(
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 60),
              child: Row(
                children: [
                  Transform.translate(
                    offset: const Offset(-9, 0),
                    child: TaskCheckbox(
                      checked: todo.isCompleted,
                      label: todo.title,
                      onTap: () => toggleTodo(context, ref, todo),
                    ),
                  ),
                  Expanded(
                    child: InkWell(
                      onTap: () => showFormSheet<void>(context, AddEditTodoSheet(todo: todo)),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 60),
                        alignment: Alignment.centerLeft,
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              todo.title,
                              style: AppTypography.bodyLarge.copyWith(
                                fontWeight: FontWeight.w500,
                                color: todo.isCompleted ? me.mute : me.ink,
                                decoration: todo.isCompleted ? TextDecoration.lineThrough : null,
                              ),
                            ),
                            if (when != null && under)
                              Text(
                                when,
                                style: AppTypography.bodyMedium.copyWith(
                                  fontSize: 14,
                                  color: late ? me.bad : me.mute,
                                ),
                              ),
                            if (widget.details && !todo.isCompleted) _Details(todo),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (steps.isNotEmpty)
                    StepsToggle(
                      name: todo.title,
                      done: steps.where((s) => s.isCompleted).length,
                      total: steps.length,
                      open: _open,
                      onTap: () => setState(() => _open = !_open),
                    )
                  else if (when != null && !under)
                    Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: Text(
                        when,
                        style: AppTypography.bodyMedium.copyWith(fontSize: 14, color: me.mute),
                      ),
                    ),
                ],
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              alignment: Alignment.topCenter,
              child: !_open
                  ? const SizedBox(width: double.infinity)
                  : Padding(
                      padding: const EdgeInsets.only(left: 35, bottom: 10),
                      child: Column(
                        children: [
                          for (final step in steps)
                            StepLine(
                              title: step.title,
                              done: step.isCompleted,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                ref.read(databaseProvider).toggleSubTask(step.id, !step.isCompleted);
                              },
                            ),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A step under a task or a routine.
class StepLine extends StatelessWidget {
  const StepLine({super.key, required this.title, required this.done, required this.onTap, this.trailing});

  final String title;
  final bool done;
  final VoidCallback onTap;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final me = context.me;
    return Row(
      children: [
        TaskCheckbox(checked: done, label: title, size: 20, onTap: onTap),
        Expanded(
          child: ExcludeSemantics(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  title,
                  style: AppTypography.bodyMedium.copyWith(
                    color: done ? me.mute : me.ink,
                    decoration: done ? TextDecoration.lineThrough : null,
                  ),
                ),
              ),
            ),
          ),
        ),
        if (trailing != null)
          Padding(
            padding: const EdgeInsets.only(left: 8),
            child: Text(trailing!, style: AppTypography.bodyMedium.copyWith(fontSize: 14, color: me.mute)),
          ),
      ],
    );
  }
}

class _Details extends ConsumerWidget {
  const _Details(this.todo);

  final Todo todo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = context.me;
    final focus = ref.watch(totalFocusTimeProvider(todo.id));
    final style = AppTypography.bodyMedium.copyWith(fontSize: 14, color: me.mute);
    final bits = <(IconData, String)>[
      if (todo.priority > 0)
        (Icons.flag_outlined, switch (todo.priority) { 3 => tr('High'), 2 => tr('Medium'), _ => tr('Low') }),
      if (todo.isRecurring)
        (
          Icons.repeat_rounded,
          switch (todo.recurringPattern) {
            'daily' => tr('Daily'),
            'weekdays' => tr('Weekdays'),
            'weekly' => tr('Weekly'),
            'monthly' => tr('Monthly'),
            _ => tr('Recurring'),
          },
        ),
      if (todo.remindAt != null) (Icons.notifications_none_rounded, DateFormat.MMMd().add_jm().format(todo.remindAt!)),
      if (focus > 0) (Icons.timer_outlined, tr('{0}m focus', [(focus / 60).ceil()])),
      for (final tag in todoTags(todo)) (Icons.tag_rounded, tag),
    ];
    final text = todo.description?.trim() ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (text.isNotEmpty) Text(text, maxLines: 2, overflow: TextOverflow.ellipsis, style: style),
        if (bits.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Wrap(
              spacing: 12,
              runSpacing: 2,
              children: [
                for (final (icon, label) in bits)
                  Text.rich(
                    TextSpan(
                      children: [
                        WidgetSpan(
                          alignment: PlaceholderAlignment.middle,
                          child: Padding(
                            padding: const EdgeInsets.only(right: 3),
                            child: Icon(icon, size: 15, color: me.mute),
                          ),
                        ),
                        TextSpan(text: label),
                      ],
                    ),
                    style: style,
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
