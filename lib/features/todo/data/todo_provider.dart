import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/database_provider.dart';
import '../../../core/providers/today_provider.dart';
import '../../../core/utils/recurrence.dart';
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

// Smart Filter state (TickTick / Todoist standard)
enum TodoFilter { today, upcoming, overdue, all, completed }

final todoFilterProvider = StateProvider<TodoFilter>((ref) => TodoFilter.today);

// Search state
final todoSearchProvider = StateProvider<String>((ref) => '');

// All todos stream
final allTodosStreamProvider = StreamProvider<List<Todo>>((ref) {
  final db = ref.watch(databaseProvider);
  return db.watchAllTodos();
});

bool _inFilter(Todo t, TodoFilter filter, DateTime now) {
  final afterToday = addDays(startOfDay(now), 1);
  return switch (filter) {
    TodoFilter.today => isDueByToday(t, now),
    TodoFilter.upcoming => !t.isCompleted &&
        t.dueDate != null &&
        !t.dueDate!.isBefore(afterToday) &&
        t.dueDate!.isBefore(addDays(afterToday, 7)),
    TodoFilter.overdue => isOverdue(t, now),
    TodoFilter.all => !t.isCompleted,
    TodoFilter.completed => t.isCompleted,
  };
}

final todoCountsProvider =
    Provider<AsyncValue<({int today, int upcoming, int overdue, int all, int completed})>>((ref) {
  ref.watch(todayProvider);
  return ref.watch(allTodosStreamProvider).whenData((todos) {
    final now = DateTime.now();
    int count(TodoFilter f) => todos.where((t) => _inFilter(t, f, now)).length;
    return (
      today: count(TodoFilter.today),
      upcoming: count(TodoFilter.upcoming),
      overdue: count(TodoFilter.overdue),
      all: count(TodoFilter.all),
      completed: count(TodoFilter.completed),
    );
  });
});

/// The visible list: the chosen tab, or every task that matches the search.
final filteredTodosProvider = Provider<AsyncValue<List<Todo>>>((ref) {
  ref.watch(todayProvider);
  final filter = ref.watch(todoFilterProvider);
  final query = ref.watch(todoSearchProvider).toLowerCase().trim();
  return ref.watch(allTodosStreamProvider).whenData((todos) {
    if (query.isNotEmpty) {
      return todos
          .where((t) => '${t.title}\n${t.description ?? ''}\n${t.tags}'.toLowerCase().contains(query))
          .toList();
    }
    final now = DateTime.now();
    return todos.where((t) => _inFilter(t, filter, now)).toList();
  });
});

/// Open tasks, and how far today's work is: what is due by now plus what was
/// finished today.
final todoStatsProvider = Provider<AsyncValue<({int open, ({int done, int total}) today})>>((ref) {
  final today = ref.watch(todayProvider);
  return ref.watch(allTodosStreamProvider).whenData((todos) {
    final done = todos.where((t) => t.isCompleted && isSameDay(t.updatedAt, today)).length;
    final due = todos.where((t) => isDueByToday(t, today)).length;
    return (open: todos.where((t) => !t.isCompleted).length, today: (done: done, total: done + due));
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
