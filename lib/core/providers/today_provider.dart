import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../utils/recurrence.dart';

/// The start of the current day. Providers that show "today" watch this, so
/// they move on at midnight and when the app comes back a day later.
final todayProvider = NotifierProvider<TodayNotifier, DateTime>(TodayNotifier.new);

class TodayNotifier extends Notifier<DateTime> {
  Timer? _midnight;

  @override
  DateTime build() {
    final lifecycle = AppLifecycleListener(onResume: refresh);
    ref.onDispose(() {
      lifecycle.dispose();
      _midnight?.cancel();
    });
    _schedule();
    return startOfDay(DateTime.now());
  }

  void refresh() {
    final today = startOfDay(DateTime.now());
    if (today != state) state = today;
    _schedule();
  }

  void _schedule() {
    _midnight?.cancel();
    final now = DateTime.now();
    _midnight = Timer(addDays(startOfDay(now), 1).difference(now) + const Duration(seconds: 1), refresh);
  }
}
