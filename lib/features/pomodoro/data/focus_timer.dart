import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/database_provider.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/l10n/tr.dart';

enum FocusPhase {
  focus('Focus time'),
  shortBreak('Short break'),
  longBreak('Long break');

  const FocusPhase(this._label);
  final String _label;
  String get label => tr(_label);
}

/// What the focus time is spent on, when started from a task or routine step.
class FocusTarget {
  const FocusTarget({required this.title, this.todoId, this.routineItemId});

  final String title;
  final int? todoId;
  final int? routineItemId;

  @override
  bool operator ==(Object other) =>
      other is FocusTarget && other.todoId == todoId && other.routineItemId == routineItemId;

  @override
  int get hashCode => Object.hash(todoId, routineItemId);
}

/// The timer is described by points in time, never by counted ticks, so it is
/// right after the screen was closed or the phone put the app to sleep.
class FocusTimerState {
  const FocusTimerState({
    this.minutes = const {FocusPhase.focus: 25, FocusPhase.shortBreak: 5, FocusPhase.longBreak: 15},
    this.phase = FocusPhase.focus,
    this.sessions = 0,
    this.left = const Duration(minutes: 25),
    this.endsAt,
    this.startedAt,
    this.target,
    this.finished,
  });

  static const sessionsBeforeLongBreak = 4;

  final Map<FocusPhase, int> minutes;
  final FocusPhase phase;

  /// Focus phases finished without skipping.
  final int sessions;

  /// Time left while paused. Use [remaining] to show it.
  final Duration left;
  final DateTime? endsAt;
  final DateTime? startedAt;
  final FocusTarget? target;

  /// The phase that has just run out, until the user has seen it.
  final FocusPhase? finished;

  bool get isRunning => endsAt != null;
  Duration get total => Duration(minutes: minutes[phase]!);

  Duration remaining(DateTime now) {
    if (endsAt == null) return left;
    final rest = endsAt!.difference(now);
    return rest.isNegative ? Duration.zero : rest;
  }

  Map<String, Object?> toJson() => {
        'minutes': [for (final p in FocusPhase.values) minutes[p]],
        'phase': phase.name,
        'sessions': sessions,
        'left': left.inSeconds,
        'endsAt': endsAt?.toIso8601String(),
        'startedAt': startedAt?.toIso8601String(),
        'target': target == null ? null : [target!.title, target!.todoId, target!.routineItemId],
        'finished': finished?.name,
      };

  factory FocusTimerState.fromJson(Map<String, dynamic> json) {
    final target = json['target'] as List?;
    final finished = json['finished'] as String?;
    return FocusTimerState(
      minutes: Map.fromIterables(FocusPhase.values, (json['minutes'] as List).cast<int>()),
      phase: FocusPhase.values.byName(json['phase'] as String),
      sessions: json['sessions'] as int,
      left: Duration(seconds: json['left'] as int),
      endsAt: DateTime.tryParse(json['endsAt'] as String? ?? ''),
      startedAt: DateTime.tryParse(json['startedAt'] as String? ?? ''),
      target: target == null
          ? null
          : FocusTarget(
              title: target[0] as String, todoId: target[1] as int?, routineItemId: target[2] as int?),
      finished: finished == null ? null : FocusPhase.values.byName(finished),
    );
  }

  FocusTimerState copyWith({
    Map<FocusPhase, int>? minutes,
    FocusPhase? phase,
    int? sessions,
    Duration? left,
    DateTime? Function()? endsAt,
    DateTime? Function()? startedAt,
    FocusTarget? Function()? target,
    FocusPhase? Function()? finished,
  }) =>
      FocusTimerState(
        minutes: minutes ?? this.minutes,
        phase: phase ?? this.phase,
        sessions: sessions ?? this.sessions,
        left: left ?? this.left,
        endsAt: endsAt == null ? this.endsAt : endsAt(),
        startedAt: startedAt == null ? this.startedAt : startedAt(),
        target: target == null ? this.target : target(),
        finished: finished == null ? this.finished : finished(),
      );
}

/// Overridden in tests.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

final focusTimerProvider = AsyncNotifierProvider<FocusTimer, FocusTimerState>(FocusTimer.new);

class FocusTimer extends AsyncNotifier<FocusTimerState> {
  static const _key = 'focus_timer';
  static const _notificationId = 1;

  Timer? _end;
  late AppDatabase _db;

  DateTime get _now => ref.read(clockProvider)();

  @override
  Future<FocusTimerState> build() async {
    _db = ref.watch(databaseProvider);
    // Timers do not run while the phone sleeps.
    final lifecycle = AppLifecycleListener(onResume: checkEnd);
    ref.onDispose(() {
      lifecycle.dispose();
      _end?.cancel();
    });
    final prefs = await SharedPreferences.getInstance();
    var saved = const FocusTimerState();
    try {
      final raw = prefs.getString(_key);
      if (raw != null) saved = FocusTimerState.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      // An unreadable timer is not worth keeping the screen closed for.
    }
    if (saved.isRunning && !saved.endsAt!.isAfter(_now)) return _finish(saved);
    _watch(saved);
    return saved;
  }

  void _watch(FocusTimerState s) {
    _end?.cancel();
    if (s.isRunning) _end = Timer(s.remaining(_now), checkEnd);
  }

  Future<void> _set(FocusTimerState next) async {
    state = AsyncData(next);
    _watch(next);
    await _save(next);
  }

  Future<void> _save(FocusTimerState s) async =>
      (await SharedPreferences.getInstance()).setString(_key, jsonEncode(s.toJson()));

  /// Moves on when the running phase is over.
  Future<void> checkEnd() async {
    final s = state.valueOrNull;
    if (s == null || !s.isRunning) return;
    if (s.endsAt!.isAfter(_now)) return _watch(s);
    // Taken off first: a second call must not record the session twice.
    state = AsyncData(s.copyWith(endsAt: () => null, left: Duration.zero));
    await _set(await _finish(s));
  }

  Future<FocusTimerState> _finish(FocusTimerState s) async {
    if (s.phase == FocusPhase.focus) await _record(s, s.total, s.endsAt!);
    final next = _next(s, counted: true).copyWith(finished: () => s.phase);
    await _save(next);
    return next;
  }

  FocusTimerState _next(FocusTimerState s, {required bool counted}) {
    final wasFocus = s.phase == FocusPhase.focus;
    final sessions = wasFocus && counted ? s.sessions + 1 : s.sessions;
    final phase = !wasFocus
        ? FocusPhase.focus
        : counted && sessions % FocusTimerState.sessionsBeforeLongBreak == 0
            ? FocusPhase.longBreak
            : FocusPhase.shortBreak;
    return s.copyWith(
      phase: phase,
      sessions: sessions,
      left: Duration(minutes: s.minutes[phase]!),
      endsAt: () => null,
      startedAt: () => null,
    );
  }

  Future<void> _record(FocusTimerState s, Duration spent, DateTime end) async {
    if (spent.inSeconds < 1) return;
    final target = s.target;
    // The task may have been deleted while the timer ran.
    final todoExists = target?.todoId != null && await _db.getTodo(target!.todoId!) != null;
    final itemExists = target?.routineItemId != null && await _db.getRoutineItem(target!.routineItemId!) != null;
    await _db.addFocusSession(FocusSessionsCompanion.insert(
      durationSeconds: spent.inSeconds,
      startTime: s.startedAt ?? end.subtract(spent),
      endTime: end,
      todoId: Value(todoExists ? target.todoId : null),
      routineItemId: Value(itemExists ? target.routineItemId : null),
    ));
  }

  Future<void> _recordUnfinished(FocusTimerState s) async {
    if (s.phase == FocusPhase.focus && s.startedAt != null) {
      await _record(s, s.total - s.remaining(_now), _now);
    }
  }

  Future<void> start() async {
    final s = await future;
    if (s.isRunning) return;
    final endsAt = _now.add(s.left);
    await _set(s.copyWith(endsAt: () => endsAt, startedAt: () => s.startedAt ?? _now, finished: () => null));
    final isFocus = s.phase == FocusPhase.focus;
    await NotificationService().scheduleTimerEnd(
      _notificationId,
      endsAt,
      isFocus ? tr('Focus session complete') : tr('Break is over'),
      isFocus ? (s.target?.title ?? tr('Time for a break')) : tr('Ready for the next session?'),
    );
  }

  Future<void> pause() async {
    final s = await future;
    if (!s.isRunning) return;
    await _set(s.copyWith(left: s.remaining(_now), endsAt: () => null));
    await NotificationService().cancelTimerEnd(_notificationId);
  }

  /// Back to the start of this phase. Focus time already spent is kept.
  Future<void> reset() async {
    final s = await future;
    await _recordUnfinished(s);
    await _set(s.copyWith(left: s.total, endsAt: () => null, startedAt: () => null));
    await NotificationService().cancelTimerEnd(_notificationId);
  }

  /// On to the next phase. A skipped focus phase is not a completed session.
  Future<void> skip() async {
    final s = await future;
    await _recordUnfinished(s);
    await _set(_next(s, counted: false));
    await NotificationService().cancelTimerEnd(_notificationId);
  }

  Future<void> setTarget(FocusTarget? target) async {
    final s = await future;
    if (s.target == target) return;
    await _recordUnfinished(s);
    await _set(s.copyWith(
      target: () => target,
      phase: FocusPhase.focus,
      left: Duration(minutes: s.minutes[FocusPhase.focus]!),
      endsAt: () => null,
      startedAt: () => null,
      finished: () => null,
    ));
    await NotificationService().cancelTimerEnd(_notificationId);
  }

  Future<void> setMinutes(Map<FocusPhase, int> minutes) async {
    final s = await future;
    // A phase that has begun keeps its length.
    await _set(s.copyWith(minutes: s.startedAt == null ? minutes : {...minutes, s.phase: s.minutes[s.phase]!},
        left: s.startedAt == null ? Duration(minutes: minutes[s.phase]!) : null));
  }

  Future<void> acknowledge() async => _set((await future).copyWith(finished: () => null));
}
