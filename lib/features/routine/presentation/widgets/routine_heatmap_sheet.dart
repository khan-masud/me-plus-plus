import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/l10n/tr.dart';
import '../../../../core/providers/today_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/form_sheet.dart';
import '../../../../core/widgets/me_widgets.dart';
import '../../data/routine_provider.dart';

/// A month of a routine: the ring round a day is as full as the routine was.
class RoutineHeatmapSheet extends ConsumerStatefulWidget {
  const RoutineHeatmapSheet({super.key, required this.routine});

  final Routine routine;

  @override
  ConsumerState<RoutineHeatmapSheet> createState() => _RoutineHeatmapSheetState();
}

class _RoutineHeatmapSheetState extends ConsumerState<RoutineHeatmapSheet> {
  late DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  @override
  Widget build(BuildContext context) {
    final me = context.me;
    final today = ref.watch(todayProvider);
    final weekdays = {for (final d in widget.routine.days.split(',')) int.tryParse(d)};
    final streak = ref.watch(routineStreakProvider(widget.routine)).valueOrNull ?? 0;
    final month = ref.watch(
      routineMonthlyHeatmapProvider((routineId: widget.routine.id, year: _month.year, month: _month.month)),
    );
    final parts = month.valueOrNull ?? const <DateTime, double>{};
    final full = parts.values.where((p) => p >= .99).length;
    Widget number(int value, String label) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('$value', style: AppTypography.headingLarge.copyWith(color: me.ink)),
              Text(label, style: AppTypography.bodyMedium.copyWith(fontSize: 14, color: me.mute)),
            ],
          ),
        );

    return FormSheet(
      title: widget.routine.title,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            number(streak, tr(streak == 1 ? 'day in a row' : 'days in a row')),
            number(full, tr(full == 1 ? 'full day this month' : 'full days this month')),
          ],
        ),
        const SizedBox(height: 16),
        if (month.hasError)
          EmptyNote(title: tr('Could not load the history'))
        else
          MonthGrid(
            month: _month,
            onMonth: (m) => setState(() => _month = m),
            day: (day) => FittedBox(
              fit: BoxFit.scaleDown,
              child: RingDay(
                day: day.day,
                part: weekdays.contains(day.weekday) && !day.isAfter(today) ? parts[day] ?? 0 : parts[day],
                selected: false,
                today: day == today,
              ),
            ),
          ),
        const SizedBox(height: 12),
        Text(
          tr('A closed ring is a day on which every step was done.'),
          style: AppTypography.bodyMedium.copyWith(fontSize: 14, color: me.mute),
        ),
      ],
    );
  }
}
