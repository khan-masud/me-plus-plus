import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum ReminderAlertMode { ring, ringAndVibration, vibration, silent }

class NotificationPreferencesState {
  final TimeOfDay routineReminderTime;
  final TimeOfDay birthdayReminderTime;
  final ReminderAlertMode alertMode;
  final int incompleteReminderIntervalHours;
  final bool enableDebtReminders;
  final TimeOfDay debtReminderTime;
  final bool debtRemindDayBefore;
  final bool isLoading;

  const NotificationPreferencesState({
    this.routineReminderTime = const TimeOfDay(hour: 7, minute: 0),
    this.birthdayReminderTime = const TimeOfDay(hour: 9, minute: 0),
    this.alertMode = ReminderAlertMode.ringAndVibration,
    this.incompleteReminderIntervalHours = 3,
    this.enableDebtReminders = true,
    this.debtReminderTime = const TimeOfDay(hour: 9, minute: 0),
    this.debtRemindDayBefore = true,
    this.isLoading = true,
  });

  static const _hourKey = 'routine_reminder_hour';
  static const _minuteKey = 'routine_reminder_minute';
  static const _birthdayHourKey = 'birthday_reminder_hour';
  static const _birthdayMinuteKey = 'birthday_reminder_minute';
  static const _alertModeKey = 'notification_alert_mode';
  static const _incompleteIntervalHoursKey = 'incomplete_reminder_interval_hours';
  static const _enableDebtRemindersKey = 'enable_debt_reminders';
  static const _debtReminderHourKey = 'debt_reminder_hour';
  static const _debtReminderMinuteKey = 'debt_reminder_minute';
  static const _debtRemindDayBeforeKey = 'debt_remind_day_before';

  /// 0 turns the summary off.
  static const intervalOptions = [0, 1, 2, 3, 4, 6, 8, 12, 24];

  /// Also used outside the widget tree, by notification buttons.
  static Future<NotificationPreferencesState> load() async {
    final prefs = await SharedPreferences.getInstance();
    TimeOfDay time(String hourKey, String minuteKey, int defaultHour) =>
        TimeOfDay(hour: prefs.getInt(hourKey) ?? defaultHour, minute: prefs.getInt(minuteKey) ?? 0);
    return NotificationPreferencesState(
      routineReminderTime: time(_hourKey, _minuteKey, 7),
      birthdayReminderTime: time(_birthdayHourKey, _birthdayMinuteKey, 9),
      alertMode: ReminderAlertMode.values.asNameMap()[prefs.getString(_alertModeKey)] ??
          ReminderAlertMode.ringAndVibration,
      incompleteReminderIntervalHours: (prefs.getInt(_incompleteIntervalHoursKey) ?? 3).clamp(0, 24),
      enableDebtReminders: prefs.getBool(_enableDebtRemindersKey) ?? true,
      debtReminderTime: time(_debtReminderHourKey, _debtReminderMinuteKey, 9),
      debtRemindDayBefore: prefs.getBool(_debtRemindDayBeforeKey) ?? true,
      isLoading: false,
    );
  }

  NotificationPreferencesState copyWith({
    TimeOfDay? routineReminderTime,
    TimeOfDay? birthdayReminderTime,
    ReminderAlertMode? alertMode,
    int? incompleteReminderIntervalHours,
    bool? enableDebtReminders,
    TimeOfDay? debtReminderTime,
    bool? debtRemindDayBefore,
    bool? isLoading,
  }) {
    return NotificationPreferencesState(
      routineReminderTime: routineReminderTime ?? this.routineReminderTime,
      birthdayReminderTime: birthdayReminderTime ?? this.birthdayReminderTime,
      alertMode: alertMode ?? this.alertMode,
      incompleteReminderIntervalHours:
          incompleteReminderIntervalHours ?? this.incompleteReminderIntervalHours,
      enableDebtReminders: enableDebtReminders ?? this.enableDebtReminders,
      debtReminderTime: debtReminderTime ?? this.debtReminderTime,
      debtRemindDayBefore: debtRemindDayBefore ?? this.debtRemindDayBefore,
      isLoading: isLoading ?? this.isLoading,
    );
  }
}

final notificationPreferencesProvider =
    StateNotifierProvider<NotificationPreferencesNotifier, NotificationPreferencesState>(
  (ref) => NotificationPreferencesNotifier(),
);

class NotificationPreferencesNotifier extends StateNotifier<NotificationPreferencesState> {
  NotificationPreferencesNotifier() : super(const NotificationPreferencesState()) {
    _load();
  }

  Future<void> _load() async {
    final loaded = await NotificationPreferencesState.load();
    if (mounted) state = loaded;
  }

  Future<void> setRoutineReminderTime(TimeOfDay time) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(NotificationPreferencesState._hourKey, time.hour);
    await prefs.setInt(NotificationPreferencesState._minuteKey, time.minute);
    state = state.copyWith(routineReminderTime: time);
  }

  Future<void> setBirthdayReminderTime(TimeOfDay time) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(NotificationPreferencesState._birthdayHourKey, time.hour);
    await prefs.setInt(NotificationPreferencesState._birthdayMinuteKey, time.minute);
    state = state.copyWith(birthdayReminderTime: time);
  }

  Future<void> setAlertMode(ReminderAlertMode mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(NotificationPreferencesState._alertModeKey, mode.name);
    state = state.copyWith(alertMode: mode);
  }

  Future<void> setIncompleteReminderIntervalHours(int hours) async {
    final safeHours = hours.clamp(0, 24);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(NotificationPreferencesState._incompleteIntervalHoursKey, safeHours);
    state = state.copyWith(incompleteReminderIntervalHours: safeHours);
  }

  Future<void> setEnableDebtReminders(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(NotificationPreferencesState._enableDebtRemindersKey, enabled);
    state = state.copyWith(enableDebtReminders: enabled);
  }

  Future<void> setDebtReminderTime(TimeOfDay time) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(NotificationPreferencesState._debtReminderHourKey, time.hour);
    await prefs.setInt(NotificationPreferencesState._debtReminderMinuteKey, time.minute);
    state = state.copyWith(debtReminderTime: time);
  }

  Future<void> setDebtRemindDayBefore(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(NotificationPreferencesState._debtRemindDayBeforeKey, enabled);
    state = state.copyWith(debtRemindDayBefore: enabled);
  }
}