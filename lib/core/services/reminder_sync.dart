import 'package:shared_preferences/shared_preferences.dart';

import '../../providers/notification_preferences_provider.dart';
import '../../providers/currency_provider.dart';
import '../../providers/language_provider.dart';
import '../database/app_database.dart';
import '../utils/money.dart';
import 'notification_service.dart';
import 'reminder_planner.dart';

Future<void> _last = Future.value();

/// Brings the pending notifications in line with the data. Calls run one after
/// another, so two of them never work from different snapshots at once.
Future<void> syncReminders(AppDatabase db) => _last = _last.catchError((_) {}).then((_) => _sync(db));

Future<void> _sync(AppDatabase db) async {
  final prefs = await NotificationPreferencesState.load();
  final input = await loadReminderInput(db, prefs, DateTime.now());
  final service = NotificationService();
  await service.apply(planReminders(input), prefs.alertMode);

  final openTodos = {for (final t in input.todos) if (!t.isCompleted) t.id};
  for (final snooze in await service.pendingSnoozes()) {
    final stillOpen = snooze.target.kind == ReminderKind.habit
        ? input.habits.any((h) => h.id == snooze.target.entityId) &&
            !input.doneHabitIds.contains(snooze.target.entityId)
        : openTodos.contains(snooze.target.entityId);
    if (!stillOpen) await service.cancelSnooze(snooze.target.kind, snooze.target.entityId);
  }
}

Future<ReminderInput> loadReminderInput(AppDatabase db, NotificationPreferencesState prefs, DateTime now) async {
  final store = await SharedPreferences.getInstance();
  // This also runs without the app, for a tapped notification button.
  await loadCurrency();
  await loadLanguage();
  return ReminderInput(
    now: now,
    prefs: prefs,
    userName: (store.getString('profile_name') ?? '').trim(),
    currencySymbol: currencySymbol,
    todos: await (db.select(db.todos)..where((t) => t.isCompleted.equals(false))).get(),
    routines: await db.getAllRoutines(),
    routineItems: await db.watchAllRoutineItems().first,
    doneRoutineItemIds: {for (final c in await db.watchTodayCompletions().first) c.routineItemId},
    habits: await db.select(db.habits).get(),
    doneHabitIds: {for (final c in await db.watchTodayHabitCompletions().first) c.habitId},
    birthdays: await db.getAllBirthdays(),
    debts: await db.getAllDebts(isSettled: false),
  );
}
