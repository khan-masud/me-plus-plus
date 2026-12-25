import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/database_provider.dart';
import '../../../core/providers/today_provider.dart';
import '../../../core/utils/recurrence.dart';

// All habits
final habitsProvider = StreamProvider<List<Habit>>((ref) {
  final db = ref.watch(databaseProvider);
  return db.watchAllHabits();
});

final habitCompletionsProvider =
    StreamProvider<List<HabitCompletion>>((ref) => ref.watch(databaseProvider).watchHabitCompletions());

/// Ids of the habits done today.
final habitsDoneTodayProvider = Provider<AsyncValue<Set<int>>>((ref) {
  final today = ref.watch(todayProvider);
  return ref.watch(habitCompletionsProvider).whenData(
      (all) => {for (final c in all) if (isSameDay(c.completedDate, today)) c.habitId});
});

/// Days in a row for a daily habit, weeks in a row for one with a weekly goal.
final habitStreakProvider = Provider.family<int, Habit>((ref, habit) {
  final today = ref.watch(todayProvider);
  final all = ref.watch(habitCompletionsProvider).valueOrNull ?? const [];
  return habitStreak(
    {for (final c in all) if (c.habitId == habit.id) startOfDay(c.completedDate)},
    targetPerWeek: habit.targetDaysPerWeek,
    today: today,
  );
});

int habitStreak(Set<DateTime> days, {required int targetPerWeek, required DateTime today}) {
  var streak = 0;
  if (targetPerWeek >= 7) {
    var day = days.contains(today) ? today : addDays(today, -1);
    while (days.contains(day)) {
      streak++;
      day = addDays(day, -1);
    }
    return streak;
  }
  int doneInWeek(DateTime monday) =>
      [for (var i = 0; i < 7; i++) addDays(monday, i)].where(days.contains).length;
  // The running week adds to the streak once its goal is met, but does not
  // break it before it is over.
  var monday = addDays(today, 1 - today.weekday);
  if (doneInWeek(monday) >= targetPerWeek) streak++;
  monday = addDays(monday, -7);
  while (doneInWeek(monday) >= targetPerWeek) {
    streak++;
    monday = addDays(monday, -7);
  }
  return streak;
}

/// What a habit without an icon has in the database.
const noHabitEmoji = '🎯';

const List<String> habitEmojis = [
  '🎯', '💪', '📚', '🏃', '🧘', '💧', '🥗', '😴',
  '✍️', '🎵', '🧩', '🌱', '💊', '🚶', '📝', '🎨',
];
