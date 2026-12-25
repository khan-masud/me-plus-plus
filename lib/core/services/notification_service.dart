import 'dart:convert';
import 'dart:isolate';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import '../../providers/notification_preferences_provider.dart';
import '../database/app_database.dart';
import 'reminder_planner.dart';
import 'reminder_sync.dart';
import '../l10n/tr.dart';

final notificationServiceProvider = Provider<NotificationService>((ref) => NotificationService());

const actionDone = 'done';
const actionSnooze = 'snooze';
const _snoozeFor = Duration(minutes: 10);

/// Name under which a running app receives button presses from the background.
const _actionPortName = 'meplusplus_notification_actions';

/// What a notification is about; travels in its payload.
class ReminderTarget {
  const ReminderTarget(this.kind, this.entityId, {this.title = '', this.body = '', this.signature = ''});

  final ReminderKind kind;
  final int entityId;
  final String title;
  final String body;

  /// Changes with anything that would make the pending notification outdated.
  final String signature;

  String encode() => jsonEncode({'k': kind.name, 'id': entityId, 't': title, 'b': body, 's': signature});

  static ReminderTarget? decode(String? payload) {
    if (payload == null || payload.isEmpty) return null;
    try {
      final json = jsonDecode(payload) as Map<String, dynamic>;
      return ReminderTarget(
        ReminderKind.values.byName(json['k'] as String),
        json['id'] as int,
        title: json['t'] as String? ?? '',
        body: json['b'] as String? ?? '',
        signature: json['s'] as String? ?? '',
      );
    } catch (_) {
      return null;
    }
  }
}

/// Runs in its own isolate when a button is pressed while the app is closed.
@pragma('vm:entry-point')
Future<void> onBackgroundNotificationAction(NotificationResponse response) async {
  // A running app must do the work itself: its screens listen to its own
  // database connection.
  final app = IsolateNameServer.lookupPortByName(_actionPortName);
  if (app != null) {
    app.send([response.actionId, response.payload]);
    return;
  }
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  final db = AppDatabase();
  try {
    await NotificationService().init();
    await NotificationService().performAction(db, response.actionId, response.payload);
  } finally {
    await db.close();
  }
}

class NotificationService {
  static final NotificationService _instance = NotificationService._();
  factory NotificationService() => _instance;
  NotificationService._();

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  String _timeZone = '';

  /// Bump when a channel's settings change; Android never updates a channel.
  static const _channelVersion = 3;

  static Map<ReminderKind, String> get _channels => {
    ReminderKind.todo: tr('Task reminders'),
    ReminderKind.routine: tr('Routine reminders'),
    ReminderKind.habit: tr('Habit reminders'),
    ReminderKind.digest: tr('Daily summary'),
    ReminderKind.birthday: tr('Birthdays'),
    ReminderKind.debt: tr('Debts'),
    ReminderKind.snooze: tr('Task reminders'),
    ReminderKind.timer: tr('Timers'),
  };

  Future<void> init({void Function(ReminderTarget target)? onOpen}) async {
    if (kIsWeb || _ready) return;
    try {
      tz.initializeTimeZones();
      await refreshTimeZone();
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_stat_notify'),
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
        onDidReceiveNotificationResponse: (response) {
          final target = ReminderTarget.decode(response.payload);
          if (target != null) onOpen?.call(target);
        },
        onDidReceiveBackgroundNotificationResponse: onBackgroundNotificationAction,
      );
      _ready = true;
    } catch (e) {
      debugPrint('Notification setup failed: $e');
    }
  }

  /// The notification that started the app, if any.
  Future<ReminderTarget?> launchTarget() async {
    if (!_ready) return null;
    final details = await _plugin.getNotificationAppLaunchDetails();
    if (details?.didNotificationLaunchApp != true) return null;
    return ReminderTarget.decode(details!.notificationResponse?.payload);
  }

  /// Picks up a changed time zone, for example after a flight.
  Future<void> refreshTimeZone() async {
    try {
      final name = await FlutterTimezone.getLocalTimezone();
      if (name == _timeZone) return;
      tz.setLocalLocation(tz.getLocation(name));
      _timeZone = name;
    } catch (e) {
      debugPrint('Time zone not resolved: $e');
    }
  }

  Future<bool> requestPermission() async {
    if (!_ready) return false;
    try {
      final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
      return await android?.requestNotificationsPermission() ??
          await ios?.requestPermissions(alert: true, badge: true, sound: true) ??
          false;
    } catch (e) {
      debugPrint('Notification permission request failed: $e');
      return false;
    }
  }

  /// Whether Android shows notifications of this app at all.
  Future<bool> areEnabled() async {
    if (!_ready) return true;
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    return await android?.areNotificationsEnabled() ?? true;
  }

  /// Makes the pending notifications match [plan].
  Future<void> apply(List<PlannedReminder> plan, ReminderAlertMode mode) async {
    if (!_ready) return;
    final pending = {for (final p in await _plugin.pendingNotificationRequests()) p.id: p.payload};
    final wanted = {for (final r in plan) r.id: r};

    for (final id in pending.keys) {
      final kind = reminderKindOf(id);
      if (kind == ReminderKind.snooze || kind == ReminderKind.timer) continue;
      if (!wanted.containsKey(id)) await _plugin.cancel(id: id);
    }
    final schedule = await _scheduleMode();
    for (final reminder in wanted.values) {
      final target = ReminderTarget(
        reminder.kind,
        reminder.entityId,
        title: reminder.title,
        body: reminder.body,
        signature: '${reminder.at.toIso8601String()}|${reminder.repeat.name}|${mode.name}|$_timeZone|$_channelVersion',
      );
      if (pending[reminder.id] == target.encode()) continue;
      await _schedule(reminder.id, reminder.at, target, mode, schedule, reminder.repeat);
    }
  }

  Future<AndroidScheduleMode> _scheduleMode() async {
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    return await android?.canScheduleExactNotifications() ?? true
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;
  }

  Future<void> _schedule(
    int id,
    DateTime at,
    ReminderTarget target,
    ReminderAlertMode mode,
    AndroidScheduleMode schedule, [
    ReminderRepeat repeat = ReminderRepeat.none,
  ]) async {
    try {
      await _plugin.zonedSchedule(
        id: id,
        title: target.title,
        body: target.body,
        payload: target.encode(),
        scheduledDate: tz.TZDateTime(tz.local, at.year, at.month, at.day, at.hour, at.minute, at.second),
        notificationDetails: _details(target.kind, target.body, mode),
        androidScheduleMode: schedule,
        matchDateTimeComponents: switch (repeat) {
          ReminderRepeat.none => null,
          ReminderRepeat.daily => DateTimeComponents.time,
          ReminderRepeat.weekly => DateTimeComponents.dayOfWeekAndTime,
        },
      );
    } catch (e) {
      debugPrint('Could not schedule reminder $id: $e');
    }
  }

  NotificationDetails _details(ReminderKind kind, String body, ReminderAlertMode mode) {
    final sound = mode == ReminderAlertMode.ring || mode == ReminderAlertMode.ringAndVibration;
    final vibrate = mode == ReminderAlertMode.vibration || mode == ReminderAlertMode.ringAndVibration;
    final channelKind = kind == ReminderKind.snooze ? ReminderKind.todo : kind;
    return NotificationDetails(
      android: AndroidNotificationDetails(
        '${channelKind.name}_${mode.name}_v$_channelVersion',
        _channels[kind]!,
        importance: mode == ReminderAlertMode.silent ? Importance.low : Importance.high,
        priority: mode == ReminderAlertMode.silent ? Priority.low : Priority.high,
        playSound: sound,
        enableVibration: vibrate,
        silent: mode == ReminderAlertMode.silent,
        styleInformation: BigTextStyleInformation(body),
        category: kind == ReminderKind.timer ? AndroidNotificationCategory.alarm : AndroidNotificationCategory.reminder,
        actions: [
          if (kind == ReminderKind.todo || kind == ReminderKind.snooze || kind == ReminderKind.habit) ...[
            AndroidNotificationAction(actionDone, tr('Done')),
            AndroidNotificationAction(actionSnooze, tr('Remind in 10 min')),
          ],
        ],
      ),
      iOS: DarwinNotificationDetails(presentSound: sound),
    );
  }

  /// Receives button presses while the app is running, until the returned
  /// function is called.
  VoidCallback listenForActions(AppDatabase db) {
    final port = ReceivePort();
    IsolateNameServer.removePortNameMapping(_actionPortName);
    IsolateNameServer.registerPortWithName(port.sendPort, _actionPortName);
    port.listen((message) {
      final [action, payload] = message as List;
      performAction(db, action as String?, payload as String?);
    });
    return () {
      // After a restart the name already belongs to the new listener.
      if (IsolateNameServer.lookupPortByName(_actionPortName) == port.sendPort) {
        IsolateNameServer.removePortNameMapping(_actionPortName);
      }
      port.close();
    };
  }

  Future<void> performAction(AppDatabase db, String? action, String? payload) async {
    final target = ReminderTarget.decode(payload);
    if (target == null) return;
    if (action == actionDone) {
      if (target.kind == ReminderKind.habit) {
        await db.markHabitCompleted(target.entityId);
      } else if (target.kind == ReminderKind.todo) {
        await db.completeTodoWithRecurrence(target.entityId, true);
      }
    } else if (action == actionSnooze) {
      final prefs = await NotificationPreferencesState.load();
      await _schedule(
        reminderId(ReminderKind.snooze, target.entityId, target.kind.index),
        DateTime.now().add(_snoozeFor),
        ReminderTarget(target.kind, target.entityId, title: target.title, body: target.body),
        prefs.alertMode,
        await _scheduleMode(),
      );
    }
    await syncReminders(db);
  }

  Future<void> cancelSnooze(ReminderKind kind, int entityId) async {
    if (_ready) await _plugin.cancel(id: reminderId(ReminderKind.snooze, entityId, kind.index));
  }

  Future<List<({int id, ReminderTarget target})>> pendingSnoozes() async {
    if (!_ready) return const [];
    return [
      for (final p in await _plugin.pendingNotificationRequests())
        if (reminderKindOf(p.id) == ReminderKind.snooze)
          if (ReminderTarget.decode(p.payload) case final target?) (id: p.id, target: target),
    ];
  }

  /// Announces the end of a running timer, also when the app is closed by then.
  Future<void> scheduleTimerEnd(int timerId, DateTime at, String title, String body) async {
    if (!_ready) return;
    final prefs = await NotificationPreferencesState.load();
    await _schedule(
      reminderId(ReminderKind.timer, timerId, 0),
      at,
      ReminderTarget(ReminderKind.timer, timerId, title: title, body: body),
      prefs.alertMode,
      await _scheduleMode(),
    );
  }

  Future<void> cancelTimerEnd(int timerId) async {
    if (_ready) await _plugin.cancel(id: reminderId(ReminderKind.timer, timerId, 0));
  }
}
