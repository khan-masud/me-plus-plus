import 'package:flutter/material.dart' show TimeOfDay;
import 'package:intl/intl.dart';

import '../../providers/notification_preferences_provider.dart';
import '../database/app_database.dart';
import '../../features/todo/data/due.dart';
import '../utils/recurrence.dart';
import '../l10n/tr.dart';

enum ReminderKind { todo, routine, habit, digest, birthday, debt, snooze, timer }

/// How a reminder comes back after it was shown.
enum ReminderRepeat { none, daily, weekly }

class PlannedReminder {
  const PlannedReminder({
    required this.kind,
    required this.entityId,
    required this.slot,
    required this.at,
    required this.title,
    required this.body,
    this.repeat = ReminderRepeat.none,
  }) : assert(slot >= 0 && slot < 100);

  final ReminderKind kind;
  final int entityId;

  /// Tells apart several reminders of the same item.
  final int slot;
  final DateTime at;
  final String title;
  final String body;
  final ReminderRepeat repeat;

  int get id => reminderId(kind, entityId, slot);
}

/// Unique per kind, item and slot, within Android's 32-bit range.
int reminderId(ReminderKind kind, int entityId, int slot) =>
    (kind.index + 1) * 100000000 + (entityId % 1000000) * 100 + slot;

ReminderKind? reminderKindOf(int id) {
  final index = id ~/ 100000000 - 1;
  return index >= 0 && index < ReminderKind.values.length ? ReminderKind.values[index] : null;
}

/// Everything the reminders depend on.
class ReminderInput {
  const ReminderInput({
    required this.now,
    required this.prefs,
    this.userName = '',
    this.currencySymbol = '৳',
    this.todos = const [],
    this.routines = const [],
    this.routineItems = const [],
    this.doneRoutineItemIds = const {},
    this.habits = const [],
    this.doneHabitIds = const {},
    this.birthdays = const [],
    this.debts = const [],
  });

  final DateTime now;
  final NotificationPreferencesState prefs;
  final String userName;
  final String currencySymbol;
  final List<Todo> todos;
  final List<Routine> routines;
  final List<RoutineItem> routineItems;
  final Set<int> doneRoutineItemIds;
  final List<Habit> habits;
  final Set<int> doneHabitIds;
  final List<Birthday> birthdays;
  final List<Debt> debts;
}

/// Android refuses more than 500 alarms per app.
const _maxReminders = 450;
const _digestDaysAhead = 7;

/// No repeated reminder starts at or after this hour.
const _quietHour = 23;

/// Works out every notification that should be pending right now.
///
/// It is a plain function of the data, so adding, editing, deleting, restoring
/// or undoing anything only needs a new plan; nothing has to be cancelled or
/// rescheduled one by one.
List<PlannedReminder> planReminders(ReminderInput input) {
  final plan = [
    ..._todos(input),
    ..._routines(input),
    ..._habits(input),
    ..._digest(input),
    ..._birthdays(input),
    ..._debts(input),
  ]..sort((a, b) => a.at.compareTo(b.at));
  return plan.length > _maxReminders ? plan.sublist(0, _maxReminders) : plan;
}

List<TimeOfDay> parseReminderTimes(String? serialized) {
  final times = <TimeOfDay>[];
  for (final token in (serialized ?? '').split(',')) {
    final parts = token.trim().split(':');
    if (parts.length != 2) continue;
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null || minute == null || hour < 0 || hour > 23 || minute < 0 || minute > 59) continue;
    times.add(TimeOfDay(hour: hour, minute: minute));
  }
  return times..sort((a, b) => (a.hour * 60 + a.minute).compareTo(b.hour * 60 + b.minute));
}

DateTime _at(DateTime day, TimeOfDay time) => DateTime(day.year, day.month, day.day, time.hour, time.minute);

Set<int> _weekdays(Routine r) => r.days.split(',').map((d) => int.tryParse(d.trim())).whereType<int>().toSet();

Iterable<PlannedReminder> _todos(ReminderInput input) sync* {
  for (final todo in input.todos) {
    final at = todo.remindAt;
    if (todo.isCompleted || at == null || !at.isAfter(input.now)) continue;
    final due = todo.dueDate;
    yield PlannedReminder(
      kind: ReminderKind.todo,
      entityId: todo.id,
      slot: 0,
      at: at,
      title: todo.title,
      body: due == null ? tr('Task reminder') : tr('Due {0}', [dueLabel(due, at)]),
    );
  }
}

/// Routines with their own times. The others are part of the daily summary.
Iterable<PlannedReminder> _routines(ReminderInput input) sync* {
  for (final routine in input.routines) {
    final items = input.routineItems.where((i) => i.routineId == routine.id).toList();
    final doneToday = items.isNotEmpty && items.every((i) => input.doneRoutineItemIds.contains(i.id));
    final times = parseReminderTimes(routine.reminderTime).take(14).toList();
    for (final (timeIndex, time) in times.indexed) {
      for (final weekday in _weekdays(routine)) {
        var day = startOfDay(input.now);
        while (day.weekday != weekday) {
          day = addDays(day, 1);
        }
        if (!_at(day, time).isAfter(input.now) || (doneToday && isSameDay(day, input.now))) day = addDays(day, 7);
        yield PlannedReminder(
          kind: ReminderKind.routine,
          entityId: routine.id,
          slot: timeIndex * 7 + weekday - 1,
          at: _at(day, time),
          title: routine.title,
          body: items.isEmpty ? tr('Time for your routine') : items.map((i) => i.title).join(', '),
          repeat: ReminderRepeat.weekly,
        );
      }
    }
  }
}

Iterable<PlannedReminder> _habits(ReminderInput input) sync* {
  for (final habit in input.habits) {
    for (final (slot, time) in parseReminderTimes(habit.reminderTime).indexed) {
      var at = _at(input.now, time);
      if (!at.isAfter(input.now) || input.doneHabitIds.contains(habit.id)) at = addDays(at, 1);
      yield PlannedReminder(
        kind: ReminderKind.habit,
        entityId: habit.id,
        slot: slot,
        at: at,
        title: '${habit.emoji} ${habit.title}',
        body: tr('Time for your habit'),
        repeat: ReminderRepeat.daily,
      );
    }
  }
}

/// The summary of open work, repeated through the day.
Iterable<PlannedReminder> _digest(ReminderInput input) sync* {
  final hours = input.prefs.incompleteReminderIntervalHours;
  if (hours <= 0) return;
  final start = input.prefs.routineReminderTime;
  final today = startOfDay(input.now);

  for (var offset = 0; offset <= _digestDaysAhead; offset++) {
    final day = addDays(today, offset);
    final isToday = offset == 0;
    final open = [
      for (final t in input.todos)
        if (_belongsInDigest(t, day)) t.title.trim(),
      for (final r in input.routines)
        if (_weekdays(r).contains(day.weekday))
          for (final i in input.routineItems)
            if (i.routineId == r.id && !(isToday && input.doneRoutineItemIds.contains(i.id))) i.title.trim(),
      for (final h in input.habits)
        if (!(isToday && input.doneHabitIds.contains(h.id))) '${h.emoji} ${h.title.trim()}',
    ];
    if (open.isEmpty) continue;

    var at = _at(day, start);
    // Later days get one summary each: what will be open then is a guess.
    final last = isToday ? DateTime(day.year, day.month, day.day, _quietHour) : at;
    for (var slot = offset * 12; isSameDay(at, day) && !at.isAfter(last); at = at.add(Duration(hours: hours))) {
      if (!at.isAfter(input.now)) continue;
      yield PlannedReminder(
        kind: ReminderKind.digest,
        entityId: 0,
        slot: slot++ % 100,
        at: at,
        title: _greeting(input.userName, at.hour),
        body: _digestBody(open),
      );
      if (slot >= offset * 12 + 12) break;
    }
  }
}

/// Tasks without a priority only appear once they are due, as the app never
/// asked for them to be pushed.
bool _belongsInDigest(Todo todo, DateTime day) {
  if (todo.isCompleted) return false;
  final due = todo.dueDate;
  if (due != null) return !startOfDay(due).isAfter(todo.priority > 0 ? addDays(day, 1) : day);
  return todo.priority > 0;
}

String _digestBody(List<String> open) {
  const visible = 6;
  final lines = [
    tr('{0} {1} to do today', [open.length, open.length == 1 ? 'thing' : 'things']),
    for (final title in open.take(visible)) '• $title',
    if (open.length > visible) tr('+ {0} more', [open.length - visible]),
  ];
  return lines.join('\n');
}

String greetingFor(int hour) => switch (hour) {
      >= 5 && < 12 => tr('Good morning'),
      >= 12 && < 17 => tr('Good afternoon'),
      >= 17 && < 21 => tr('Good evening'),
      _ => tr('Good night'),
    };

String _greeting(String name, int hour) => name.isEmpty ? greetingFor(hour) : '${greetingFor(hour)}, $name';

Iterable<PlannedReminder> _birthdays(ReminderInput input) sync* {
  final time = input.prefs.birthdayReminderTime;
  for (final b in input.birthdays) {
    final next = nextBirthday(b.dateOfBirth.toLocal(), input.now);
    // Two years ahead, for phones on which the app stays closed for long.
    for (final (year, date) in [next, nextBirthday(b.dateOfBirth.toLocal(), addDays(next, 1))].indexed) {
      final dayBefore = _at(addDays(date, -1), time);
      final onDay = _at(date, time);
      if (b.remindDayBefore && dayBefore.isAfter(input.now)) {
        yield PlannedReminder(
          kind: ReminderKind.birthday,
          entityId: b.id,
          slot: year * 2,
          at: dayBefore,
          title: tr('🎂 Birthday tomorrow'),
          body: tr('{0}\'s birthday is tomorrow', [b.personName]),
        );
      }
      if (b.remindOnDay && onDay.isAfter(input.now)) {
        yield PlannedReminder(
          kind: ReminderKind.birthday,
          entityId: b.id,
          slot: year * 2 + 1,
          at: onDay,
          title: tr('🎂 Birthday today'),
          body: tr('Today is {0}\'s birthday', [b.personName]),
        );
      }
    }
  }
}

Iterable<PlannedReminder> _debts(ReminderInput input) sync* {
  final prefs = input.prefs;
  if (!prefs.enableDebtReminders) return;
  final money = NumberFormat('#,##0.##');
  for (final debt in input.debts) {
    final due = debt.dueDate;
    final remaining = debt.amount - debt.paidAmount;
    if (debt.isSettled || due == null || remaining <= 0) continue;
    final amount = '${input.currencySymbol}${money.format(remaining)}';
    final what = debt.type == 'given' ? tr('Collect {0} from {1}', [amount, debt.personName]) : tr('Pay {0} to {1}', [amount, debt.personName]);
    for (final (slot, days, title) in [
      if (prefs.debtRemindDayBefore) (0, -1, tr('Due tomorrow')),
      (1, 0, tr('Due today')),
      (2, 3, tr('Overdue by 3 days')),
    ]) {
      final at = _at(addDays(due, days), prefs.debtReminderTime);
      if (!at.isAfter(input.now)) continue;
      yield PlannedReminder(
        kind: ReminderKind.debt,
        entityId: debt.id,
        slot: slot,
        at: at,
        title: title,
        body: what,
      );
    }
  }
}
