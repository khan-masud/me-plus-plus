import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/database_provider.dart';
import '../../pomodoro/data/focus_timer.dart' show clockProvider;

class StopwatchState {
  const StopwatchState({this.before = Duration.zero, this.since, this.laps = const []});

  /// Time measured before the current run.
  final Duration before;
  final DateTime? since;

  /// Total time at each lap, newest first.
  final List<Duration> laps;

  bool get isRunning => since != null;
  Duration elapsed(DateTime now) => since == null ? before : before + now.difference(since!);
}

final stopwatchProvider = AsyncNotifierProvider<StopwatchNotifier, StopwatchState>(StopwatchNotifier.new);

class StopwatchNotifier extends AsyncNotifier<StopwatchState> {
  static const _key = 'stopwatch';

  DateTime get _now => ref.read(clockProvider)();

  @override
  Future<StopwatchState> build() async {
    final prefs = await SharedPreferences.getInstance();
    try {
      final json = jsonDecode(prefs.getString(_key) ?? '') as Map<String, dynamic>;
      return StopwatchState(
        before: Duration(milliseconds: json['before'] as int),
        since: DateTime.tryParse(json['since'] as String? ?? ''),
        laps: [for (final ms in json['laps'] as List) Duration(milliseconds: ms as int)],
      );
    } catch (_) {
      return const StopwatchState();
    }
  }

  Future<void> _set(StopwatchState s) async {
    state = AsyncData(s);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key,
      jsonEncode({
        'before': s.before.inMilliseconds,
        'since': s.since?.toIso8601String(),
        'laps': [for (final l in s.laps) l.inMilliseconds],
      }),
    );
  }

  Future<void> start() async {
    final s = await future;
    if (!s.isRunning) await _set(StopwatchState(before: s.before, since: _now, laps: s.laps));
  }

  /// Each run is recorded on its own, so stopping twice never counts the same
  /// time again.
  Future<void> stop() async {
    final s = await future;
    if (!s.isRunning) return;
    final now = _now;
    final run = now.difference(s.since!);
    await _set(StopwatchState(before: s.before + run, laps: s.laps));
    if (run.inSeconds < 1) return;
    await ref.read(databaseProvider).addFocusSession(FocusSessionsCompanion.insert(
          sessionType: const Value('stopwatch'),
          durationSeconds: run.inSeconds,
          startTime: s.since!,
          endTime: now,
        ));
  }

  Future<void> reset() => _set(const StopwatchState());

  Future<void> lap() async {
    final s = await future;
    if (s.isRunning) {
      await _set(StopwatchState(before: s.before, since: s.since, laps: [s.elapsed(_now), ...s.laps]));
    }
  }
}
