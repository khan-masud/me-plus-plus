import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter/material.dart' show TimeOfDay;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tod/core/database/app_database.dart';
import 'package:tod/core/services/reminder_planner.dart';
import 'package:tod/core/services/reminder_sync.dart';
import 'package:tod/providers/notification_preferences_provider.dart';

import 'support/test_database.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;
  // A Wednesday.
  final now = DateTime(2026, 12, 23, 10);
  const noDigest = NotificationPreferencesState(incompleteReminderIntervalHours: 0);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = memoryDatabase();
  });
  tearDown(() => db.close());

  Future<List<PlannedReminder>> plan([NotificationPreferencesState prefs = noDigest, DateTime? at]) async =>
      planReminders(await loadReminderInput(db, prefs, at ?? now));

  Future<int> todo(String title, {DateTime? remindAt, DateTime? due, int priority = 0, String? every}) =>
      db.addTodo(TodosCompanion.insert(
        title: title,
        remindAt: Value(remindAt),
        dueDate: Value(due),
        priority: Value(priority),
        isRecurring: Value(every != null),
        recurringPattern: Value(every),
        createdAt: now,
        updatedAt: now,
      ));

  test('ids never collide between kinds, items and slots', () {
    final ids = <int>{};
    for (final kind in ReminderKind.values) {
      for (final entity in [0, 1, 2, 99, 100, 7000]) {
        for (var slot = 0; slot < 100; slot++) {
          final id = reminderId(kind, entity, slot);
          expect(ids.add(id), isTrue);
          expect(id, lessThan(1 << 31));
          expect(reminderKindOf(id), kind);
        }
      }
    }
  });

  test('a task without a priority is still reminded, a finished one is not', () async {
    final id = await todo('Call', remindAt: DateTime(2026, 12, 23, 12));
    expect((await plan()).single.title, 'Call');
    await db.completeTodoWithRecurrence(id, true);
    expect(await plan(), isEmpty);
  });

  test('completing a repeating task reminds of the next one', () async {
    final id = await todo('Water', due: DateTime(2026, 12, 23, 18), remindAt: DateTime(2026, 12, 23, 17), every: 'daily');
    await db.completeTodoWithRecurrence(id, true);
    final next = (await plan()).single;
    expect(next.entityId, isNot(id));
    expect(next.at.hour, 17);
    expect(next.at.isAfter(now), isTrue);
  });

  test('routines repeat weekly on their days and skip today once done', () async {
    final id = await db.addRoutine(RoutinesCompanion.insert(
        title: 'Gym', days: const Value('3,5'), reminderTime: const Value('18:00,06:30'), createdAt: now));
    final item = await db.addRoutineItem(RoutineItemsCompanion.insert(routineId: id, title: 'Run'));
    var all = await plan();
    expect(all.length, 4);
    expect(all.every((r) => r.repeat == ReminderRepeat.weekly && r.at.isAfter(now)), isTrue);
    expect(all.first.at, DateTime(2026, 12, 23, 18));
    all = planReminders(ReminderInput(
      now: now,
      prefs: noDigest,
      routines: await db.getAllRoutines(),
      routineItems: await db.watchAllRoutineItems().first,
      doneRoutineItemIds: {item},
    ));
    expect(all.where((r) => r.at.day == 23), isEmpty);
    expect(all.length, 4);
  });

  test('a habit is reminded daily', () async {
    await db.addHabit(HabitsCompanion.insert(title: 'Read', reminderTime: const Value('09:00'), createdAt: now));
    final r = (await plan()).single;
    expect(r.repeat, ReminderRepeat.daily);
    expect(r.at, DateTime(2026, 12, 24, 9));
  });

  test('the summary repeats today and comes back on later days', () async {
    await todo('Report', priority: 3);
    final all = await plan(const NotificationPreferencesState(incompleteReminderIntervalHours: 3));
    expect(all.where((r) => r.at.day == 23).map((r) => r.at.hour), [13, 16, 19, 22]);
    expect(all.where((r) => r.at.day == 24).map((r) => r.at.hour), [7]);
    expect(all.last.at.day, 30);
    expect(all.map((r) => r.id).toSet().length, all.length);
    expect(all.first.body, contains('Report'));
    expect(await plan(), isEmpty, reason: '0 turns it off');
    final daily = await plan(const NotificationPreferencesState(incompleteReminderIntervalHours: 24));
    expect(daily.first.at, DateTime(2026, 12, 24, 7));
  });

  test('birthdays on 29 February are reminded every year', () async {
    await db.addBirthday(BirthdaysCompanion.insert(
      personName: 'Leap',
      dateOfBirth: DateTime(2000, 2, 29),
      remindDayBefore: const Value(true),
      remindOnDay: const Value(true),
      createdAt: now,
      updatedAt: now,
    ));
    final all = await plan();
    expect(all.map((r) => (r.at.year, r.at.month, r.at.day)), [(2027, 2, 27), (2027, 2, 28), (2028, 2, 28), (2028, 2, 29)]);
  });

  test('debts show what is left and stop when settled', () async {
    final id = await db.addDebt(DebtsCompanion.insert(
        personName: 'Rafi', amount: 150000, type: 'given', dueDate: Value(DateTime(2026, 12, 25)), createdAt: now, updatedAt: now));
    await db.addDebtPayment(DebtPaymentsCompanion.insert(debtId: id, amount: 50000, paidAt: now));
    final all = await plan(noDigest.copyWith(debtReminderTime: const TimeOfDay(hour: 9, minute: 0)));
    expect(all.map((r) => r.at.day), [24, 25, 28]);
    expect(all.first.body, contains('100,000'));
    await db.settleDebt(id);
    expect(await plan(), isEmpty);
  });

  test('stays below the alarm limit of Android and keeps the nearest', () async {
    for (var i = 0; i < 500; i++) {
      await todo('t$i', remindAt: now.add(Duration(hours: 500 - i)));
    }
    final all = await plan();
    expect(all.length, 450);
    expect(all.first.title, 't499');
  });
}
