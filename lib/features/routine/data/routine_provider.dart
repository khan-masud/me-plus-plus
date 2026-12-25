import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/database_provider.dart';
import '../../../core/providers/today_provider.dart';
import '../../../core/utils/recurrence.dart';

enum RoutinePriorityFilter { all, high, medium, low }

final routinePriorityFilterProvider =
    StateProvider<RoutinePriorityFilter>((ref) => RoutinePriorityFilter.all);

// All routines
final routinesProvider = StreamProvider<List<Routine>>((ref) {
  final db = ref.watch(databaseProvider);
  return db.watchAllRoutines();
});

// Items for a specific routine
final routineItemsProvider = StreamProvider.family<List<RoutineItem>, int>((ref, routineId) {
  final db = ref.watch(databaseProvider);
  return db.watchRoutineItems(routineId);
});

final routineSubTasksProvider = StreamProvider.family<List<RoutineSubTask>, int>((ref, routineItemId) {
  final db = ref.watch(databaseProvider);
  return db.watchRoutineSubTasks(routineItemId);
});

// Today's completions
final todayCompletionsProvider = StreamProvider<List<RoutineCompletion>>((ref) {
  final db = ref.watch(databaseProvider);
  ref.watch(todayProvider);
  return db.watchTodayCompletions();
});

// Today's routines (by day of week)
final todayRoutinesProvider = Provider<AsyncValue<List<Routine>>>((ref) {
  final weekday = '${ref.watch(todayProvider).weekday}'; // 1=Monday..7=Sunday
  return ref.watch(routinesProvider).whenData(
      (routines) => routines.where((r) => r.days.split(',').contains(weekday)).toList());
});

final allRoutineItemsProvider =
    StreamProvider<List<RoutineItem>>((ref) => ref.watch(databaseProvider).watchAllRoutineItems());

/// Steps of today's routines that are done, out of all of them.
final todayRoutineProgressProvider = Provider<AsyncValue<({int done, int total})>>((ref) {
  final routines = ref.watch(todayRoutinesProvider);
  final items = ref.watch(allRoutineItemsProvider);
  final completions = ref.watch(todayCompletionsProvider);
  if (!routines.hasValue || !items.hasValue || !completions.hasValue) return const AsyncLoading();
  final routineIds = {for (final r in routines.requireValue) r.id};
  final doneIds = {for (final c in completions.requireValue) c.routineItemId};
  final today = items.requireValue.where((i) => routineIds.contains(i.routineId)).toList();
  return AsyncData((done: today.where((i) => doneIds.contains(i.id)).length, total: today.length));
});

final routineCompletionsProvider = StreamProvider.family<List<RoutineCompletion>, int>(
    (ref, routineId) => ref.watch(databaseProvider).watchRoutineCompletions(routineId));

/// Share of the routine done on each day of a month.
final routineMonthlyHeatmapProvider =
    FutureProvider.family<Map<DateTime, double>, ({int routineId, int year, int month})>((ref, args) async {
  final items = await ref.watch(routineItemsProvider(args.routineId).future);
  final completions = await ref.watch(routineCompletionsProvider(args.routineId).future);
  final days = completedItemsByDay(completions)
    ..removeWhere((day, _) => day.year != args.year || day.month != args.month);
  return {for (final e in days.entries) e.key: (e.value.length / items.length).clamp(0.0, 1.0)};
});

final routineStreakProvider = FutureProvider.family<int, Routine>((ref, routine) async {
  final today = ref.watch(todayProvider);
  final completions = await ref.watch(routineCompletionsProvider(routine.id).future);
  final items = await ref.watch(routineItemsProvider(routine.id).future);
  return routineStreak(
    weekdays: routine.days.split(',').map(int.tryParse).whereType<int>().toSet(),
    itemIds: {for (final i in items) i.id},
    completedByDay: completedItemsByDay(completions),
    today: today,
  );
});

Map<DateTime, Set<int>> completedItemsByDay(List<RoutineCompletion> completions) {
  final days = <DateTime, Set<int>>{};
  for (final c in completions) {
    days.putIfAbsent(startOfDay(c.completedDate), () => {}).add(c.routineItemId);
  }
  return days;
}

/// Scheduled days in a row on which every step was done.
///
/// A step counts from the first day it was ever done, so adding a new step
/// does not break the days before it. Today only counts once it is finished.
int routineStreak({
  required Set<int> weekdays,
  required Set<int> itemIds,
  required Map<DateTime, Set<int>> completedByDay,
  required DateTime today,
}) {
  if (weekdays.isEmpty || itemIds.isEmpty || completedByDay.isEmpty) return 0;
  final firstDone = <int, DateTime>{};
  for (final e in completedByDay.entries) {
    for (final id in e.value) {
      final known = firstDone[id];
      if (known == null || e.key.isBefore(known)) firstDone[id] = e.key;
    }
  }
  final start = completedByDay.keys.reduce((a, b) => a.isBefore(b) ? a : b);
  var streak = 0;
  for (var day = today; !day.isBefore(start); day = addDays(day, -1)) {
    if (!weekdays.contains(day.weekday)) continue;
    final done = completedByDay[day] ?? const <int>{};
    final expected = day == today ? itemIds : itemIds.where((id) => !(firstDone[id] ?? today).isAfter(day));
    if (done.isNotEmpty && expected.every(done.contains)) {
      streak++;
    } else if (day != today) {
      break;
    }
  }
  return streak;
}

/// Steps done since Monday of this week.
final weekRoutineCompletionsProvider = StreamProvider<List<RoutineCompletion>>((ref) {
  final today = ref.watch(todayProvider);
  return ref.watch(databaseProvider).watchRoutineCompletionsSince(addDays(today, 1 - today.weekday));
});
