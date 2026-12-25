import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/l10n/tr.dart';
import '../../../../core/providers/today_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/recurrence.dart';
import '../../../habits/data/habits_provider.dart';

/// One tile for every habit. A tap ticks it off for today.
class HabitTiles extends ConsumerWidget {
  const HabitTiles({super.key, required this.habits});

  final List<Habit> habits;

  @override
  Widget build(BuildContext context, WidgetRef ref) => LayoutBuilder(
        builder: (context, box) {
          final roomy = box.maxWidth >= 310 && MediaQuery.textScalerOf(context).scale(10) < 11.5;
          final columns = math.min(roomy ? 3 : 2, math.max(2, habits.length));
          final width = (box.maxWidth - 8 * (columns - 1)) / columns;
          return Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [for (final h in habits) SizedBox(width: width.floorToDouble(), child: _HabitTile(h))],
          );
        },
      );
}

class _HabitTile extends ConsumerWidget {
  const _HabitTile(this.habit);

  final Habit habit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = context.me;
    final today = ref.watch(todayProvider);
    final completions = ref.watch(habitCompletionsProvider).valueOrNull ?? const <HabitCompletion>[];
    final days = {for (final c in completions) if (c.habitId == habit.id) startOfDay(c.completedDate)};
    final done = days.contains(today);
    final streak = ref.watch(habitStreakProvider(habit));
    final daily = habit.targetDaysPerWeek >= 7;
    final streakText = switch ((streak, daily)) {
      (0, _) => tr('Not yet'),
      (1, true) => tr('1 day'),
      (_, true) => tr('{0} days', [streak]),
      (1, false) => tr('1 week'),
      _ => tr('{0} weeks', [streak]),
    };
    final color = HabitColors.of(habit.color) ?? me.accent;

    void toggle() {
      HapticFeedback.mediumImpact();
      final db = ref.read(databaseProvider);
      done ? db.unmarkHabitCompleted(habit.id) : db.markHabitCompleted(habit.id);
    }

    final radius = BorderRadius.circular(16);
    return Semantics(
      checked: done,
      button: true,
      label: '${habit.title}, $streakText',
      excludeSemantics: true,
      onTap: toggle,
      child: Material(
        color: done ? me.soft : me.fill,
        borderRadius: radius,
        child: InkWell(
          onTap: toggle,
          borderRadius: radius,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  habit.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.labelLarge.copyWith(color: done ? me.onSoft : me.ink),
                ),
                Text(
                  streakText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.bodyMedium.copyWith(fontSize: 14, color: done ? me.onSoft : me.mute),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    for (var i = 6; i >= 0; i--)
                      Expanded(
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          height: 16,
                          margin: EdgeInsets.only(right: i == 0 ? 0 : 3),
                          decoration: BoxDecoration(
                            color: days.contains(addDays(today, -i)) ? color : (done ? me.bar : me.dot),
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
