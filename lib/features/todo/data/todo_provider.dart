import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/database_provider.dart';
import '../../../core/providers/today_provider.dart';
import '../../../core/utils/recurrence.dart';
import '../../../core/l10n/tr.dart';
import 'due.dart';

// Last 5 used tag suggestions (sorted by updatedAt descending)
final usedTagsProvider = StreamProvider<List<String>>((ref) {
  final db = ref.watch(databaseProvider);
  return db.watchAllTodos().map((allTodos) {
    final sorted = List<Todo>.from(allTodos)
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    final Set<String> recentTags = {};
    for (final todo in sorted) {
      try {
        final decoded = jsonDecode(todo.tags);
        if (decoded is List) {
          for (final tag in decoded) {
            final s = tag.toString().trim();
            if (s.isNotEmpty) {
              recentTags.add(s);
              if (recentTags.length >= 5) {
                return recentTags.toList();
              }
            }
          }
        }
      } catch (_) {}
    }
    return recentTags.toList();
  });
});

/// The heading a task stands under.
enum TaskGroup {
  late,
  today,
  tomorrow,
  week(showsDay: true),
  later(showsDay: true),
  someday,
  done(showsDay: true);

  const TaskGroup({this.showsDay = false});

  /// The heading does not say the day, so every row has to.
  final bool showsDay;

  String get label => switch (this) {
        late => tr('Late'),
        today => tr('Today'),
        tomorrow => tr('Tomorrow'),
        week => tr('Next 7 days'),
        later => tr('Later'),
        someday => tr('Someday'),
        done => tr('Done'),
      };
}

class TodoGroup {
  const TodoGroup(this.group, this.tasks);

  final TaskGroup group;
  final List<Todo> tasks;
}

/// What was ticked off today stays in Today until the day is over.
TaskGroup groupOf(Todo t, DateTime now) {
  final today = startOfDay(now);
  final due = t.dueDate;
  if (t.isCompleted) return isSameDay(t.updatedAt, now) ? TaskGroup.today : TaskGroup.done;
  if (due == null) return TaskGroup.someday;
  if (due.isBefore(today)) return TaskGroup.late;
  if (due.isBefore(addDays(today, 1))) return TaskGroup.today;
  if (due.isBefore(addDays(today, 2))) return TaskGroup.tomorrow;
  return due.isBefore(addDays(today, 8)) ? TaskGroup.week : TaskGroup.later;
}

/// Shows the tasks that are done instead of the open ones.
final showDoneTasksProvider = StateProvider<bool>((ref) => false);

// Search state
final todoSearchProvider = StateProvider<String>((ref) => '');

// All todos stream
final allTodosStreamProvider = StreamProvider<List<Todo>>((ref) {
  final db = ref.watch(databaseProvider);
  return db.watchAllTodos();
});

final todoCountsProvider = Provider<AsyncValue<({int overdue, int completed})>>((ref) {
  ref.watch(todayProvider);
  return ref.watch(allTodosStreamProvider).whenData((todos) {
    final now = DateTime.now();
    return (
      overdue: todos.where((t) => isOverdue(t, now)).length,
      completed: todos.where((t) => t.isCompleted).length,
    );
  });
});

/// The visible list under its headings, or every task that matches the search.
final todoGroupsProvider = Provider<AsyncValue<List<TodoGroup>>>((ref) {
  ref.watch(todayProvider);
  final showDone = ref.watch(showDoneTasksProvider);
  final query = ref.watch(todoSearchProvider).toLowerCase().trim();
  return ref.watch(allTodosStreamProvider).whenData((todos) {
    final now = DateTime.now();
    if (query.isEmpty && showDone) {
      final done = todos.where((t) => t.isCompleted).toList()..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      return [if (done.isNotEmpty) TodoGroup(TaskGroup.done, done)];
    }
    final shown = query.isEmpty
        ? todos
        : todos.where((t) => '${t.title}\n${t.description ?? ''}\n${t.tags}'.toLowerCase().contains(query));
    final groups = <TaskGroup, List<Todo>>{};
    for (final t in shown) {
      (groups[groupOf(t, now)] ??= []).add(t);
    }
    if (query.isEmpty) groups.remove(TaskGroup.done);
    for (final group in [TaskGroup.week, TaskGroup.later]) {
      groups[group]?.sort((a, b) {
        final byDate = a.dueDate!.compareTo(b.dueDate!);
        final byPriority = b.priority.compareTo(a.priority);
        return byDate != 0 ? byDate : (byPriority != 0 ? byPriority : a.sortOrder.compareTo(b.sortOrder));
      });
    }
    return [
      for (final group in TaskGroup.values)
        if (groups[group] case final tasks?) TodoGroup(group, tasks),
    ];
  });
});

// --- SUBTASKS ---
final subTasksProvider = StreamProvider.family<List<SubTask>, int>((ref, todoId) {
  final db = ref.watch(databaseProvider);
  return db.watchSubTasks(todoId);
});

// --- FOCUS SESSIONS ---
final focusSessionsProvider = StreamProvider.family<List<FocusSession>, int>((ref, todoId) {
  final db = ref.watch(databaseProvider);
  return db.watchFocusSessions(todoId);
});

final totalFocusTimeProvider = Provider.family<int, int>((ref, todoId) {
  final sessionsAsync = ref.watch(focusSessionsProvider(todoId));
  return sessionsAsync.maybeWhen(
    data: (sessions) => sessions.fold<int>(0, (sum, s) => sum + s.durationSeconds),
    orElse: () => 0,
  );
});
