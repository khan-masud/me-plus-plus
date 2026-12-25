import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../features/todo/data/due.dart';
import '../database/app_database.dart';
import '../utils/recurrence.dart';
import '../l10n/tr.dart';

const _channel = MethodChannel('com.tod.app/home_widget');

/// What the widget needs for the coming days, so it stays right after midnight
/// without the app running.
///
/// With [private] on (an app lock is set) it only gets the number of tasks,
/// because the home screen can be read by anyone.
Map<String, Object> homeWidgetData(List<Todo> todos, {required DateTime now, required bool private}) {
  final open = todos.where((t) => !t.isCompleted && t.dueDate != null).toList()
    ..sort((a, b) => a.dueDate!.compareTo(b.dueDate!));
  return {
    'title': tr('Today'),
    'empty': tr('Nothing left for today'),
    'hidden': tr('Tasks for today: {n}'),
    'private': private,
    'tasks': [
      for (final t in open.where((t) => t.dueDate!.isBefore(addDays(startOfDay(now), 14))).take(60))
        {
          'title': private ? '' : t.title,
          'time': private || isAllDay(t.dueDate!) ? '' : _clock(t.dueDate!),
          // Local calendar day, comparable as text.
          'day': _day(t.dueDate!),
        },
    ],
  };
}

String _two(int n) => n.toString().padLeft(2, '0');
String _day(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';
String _clock(DateTime d) => '${_two(d.hour)}:${_two(d.minute)}';

Future<void> updateHomeWidget(AppDatabase db, {required bool private}) async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
  final todos = await (db.select(db.todos)..where((t) => t.isCompleted.equals(false) & t.dueDate.isNotNull())).get();
  await _channel.invokeMethod<void>('update', homeWidgetData(todos, now: DateTime.now(), private: private));
}

/// Calls [onAction] with "tasks" or "add_task" when the widget was tapped,
/// also for the tap that started the app.
Future<void> listenForWidgetTaps(void Function(String action) onAction) async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
  _channel.setMethodCallHandler((call) async {
    if (call.method == 'tap') onAction(call.arguments as String);
  });
  final first = await _channel.invokeMethod<String>('takeTap');
  if (first != null) onAction(first);
}
