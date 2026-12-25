import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../main.dart';
import '../widgets/main_shell.dart';
import 'notification_service.dart';
import 'reminder_planner.dart';

/// Opens the screen a tapped notification is about. When the app is locked the
/// screen waits behind the lock.
void openReminderTarget(ReminderTarget target) {
  final context = globalNavigatorKey.currentContext;
  if (context == null) return;
  final navigator = Navigator.of(context)..popUntil((route) => route.isFirst);
  final tab = ProviderScope.containerOf(context).read(shellTabProvider.notifier);
  switch (target.kind) {
    case ReminderKind.todo || ReminderKind.snooze:
      tab.state = ShellTab.tasks;
    case ReminderKind.routine:
      navigator.pushNamed('/routines');
    case ReminderKind.digest:
      tab.state = ShellTab.today;
    case ReminderKind.habit:
      navigator.pushNamed('/habits');
    case ReminderKind.birthday:
      navigator.pushNamed('/birthdays');
    case ReminderKind.debt:
      navigator.pushNamed('/debts');
    case ReminderKind.timer:
      navigator.pushNamed('/pomodoro');
  }
}
