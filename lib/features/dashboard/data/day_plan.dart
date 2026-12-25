import '../../../core/database/app_database.dart';
import '../../../core/utils/recurrence.dart';
import '../../todo/data/due.dart';

/// Something in the plan of a day: a task, or a step of a routine.
class PlanItem {
  const PlanItem({required this.title, required this.done, this.start, this.end, this.todo, this.step});

  final String title;
  final bool done;

  /// Null for a task that is due on the day without a time.
  final DateTime? start;
  final DateTime? end;
  final Todo? todo;
  final RoutineItem? step;

  String get key => todo != null ? 'todo ${todo!.id}' : 'step ${step!.id}';

  bool isOver(DateTime now) => start != null && (end ?? start!).isBefore(now);
}

DateTime? _clock(DateTime day, String? time) {
  final parts = time?.split(':').map(int.tryParse).toList();
  if (parts == null || parts.length != 2 || parts.contains(null)) return null;
  return DateTime(day.year, day.month, day.day, parts[0]!, parts[1]!);
}

/// What belongs to [day]: today also has everything that is late, and what was
/// ticked off today whenever it was due.
List<Todo> tasksOn(DateTime day, List<Todo> all, DateTime now) {
  final isToday = isSameDay(day, now);
  final tasks = all.where((t) {
    final due = t.dueDate;
    if (due != null && isSameDay(due, day)) return true;
    return isToday && (t.isCompleted ? isSameDay(t.updatedAt, now) : isDueByToday(t, now));
  }).toList();
  int when(Todo t) {
    final due = t.dueDate;
    if (due == null) return 1 << 62;
    // Without a time, a task comes after the ones that have one.
    return (isAllDay(due) ? addDays(due, 1) : due).millisecondsSinceEpoch;
  }

  return tasks..sort((a, b) {
    if (a.isCompleted != b.isCompleted) return a.isCompleted ? 1 : -1;
    final byTime = when(a).compareTo(when(b));
    return byTime != 0 ? byTime : b.priority.compareTo(a.priority);
  });
}

/// The part of the tasks of [day] that is done, or null without tasks.
double? partDone(DateTime day, List<Todo> all, DateTime now) {
  final tasks = tasksOn(day, all, now);
  return tasks.isEmpty ? null : tasks.where((t) => t.isCompleted).length / tasks.length;
}

/// Tasks and routine steps that have a time today, in order.
List<PlanItem> timedPlan(DateTime day, List<Todo> tasks, List<RoutineItem> steps, Set<int> stepsDone) => [
      for (final t in tasks)
        if (t.dueDate case final due? when isSameDay(due, day) && !isAllDay(due))
          PlanItem(title: t.title, done: t.isCompleted, start: due, todo: t),
      for (final s in steps)
        if (_clock(day, s.startTime) case final start?)
          PlanItem(
            title: s.title,
            done: stepsDone.contains(s.id),
            start: start,
            end: switch (_clock(day, s.endTime)) { final end? when end.isAfter(start) => end, _ => null },
            step: s,
          ),
    ]..sort((a, b) => a.start!.compareTo(b.start!));

/// What to do now: the next item with a time, else the first open task.
PlanItem? nextUp(List<PlanItem> timed, List<Todo> tasks, DateTime now) {
  for (final item in timed) {
    if (!item.done && !item.isOver(now)) return item;
  }
  final open = tasks.where((t) => !t.isCompleted).firstOrNull;
  if (open == null) return timed.where((i) => !i.done).firstOrNull;
  return PlanItem(title: open.title, done: false, start: isAllDay(open.dueDate!) ? null : open.dueDate, todo: open);
}
