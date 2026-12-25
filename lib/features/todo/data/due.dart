import 'package:intl/intl.dart';

import '../../../core/database/app_database.dart';
import '../../../core/utils/recurrence.dart';
import '../../../core/l10n/tr.dart';

/// A due date at midnight stands for the whole day.
bool isAllDay(DateTime due) => due.hour == 0 && due.minute == 0;

bool isOverdue(Todo todo, DateTime now) {
  final due = todo.dueDate;
  if (due == null || todo.isCompleted) return false;
  return isAllDay(due) ? due.isBefore(startOfDay(now)) : due.isBefore(now);
}

/// Belongs in "Today": due today, or left over from an earlier day.
bool isDueByToday(Todo todo, DateTime now) =>
    !todo.isCompleted && todo.dueDate != null && todo.dueDate!.isBefore(addDays(startOfDay(now), 1));

String dueLabel(DateTime due, DateTime now) {
  final today = startOfDay(now);
  final day = startOfDay(due);
  final name = day == today
      ? tr('Today')
      : day == addDays(today, 1)
          ? tr('Tomorrow')
          : day == addDays(today, -1)
              ? tr('Yesterday')
              : (due.year == now.year ? DateFormat.MMMd() : DateFormat.yMMMd()).format(due);
  return isAllDay(due) ? name : '$name, ${DateFormat.jm().format(due)}';
}

/// Puts [moved] where [target] is in the order of all open tasks, so sorting a
/// filtered list never disturbs the tasks that are not shown.
List<int> reorderTodos(List<Todo> all, Todo moved, Todo target, {required bool after}) {
  final ids = [for (final t in all) t.id]..remove(moved.id);
  ids.insert(ids.indexOf(target.id) + (after ? 1 : 0), moved.id);
  return ids;
}
