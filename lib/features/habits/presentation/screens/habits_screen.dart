import 'package:drift/drift.dart' hide Column;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/l10n/tr.dart';
import '../../../../core/providers/activity_log_provider.dart';
import '../../../../core/providers/today_provider.dart';
import '../../../../core/services/reminder_planner.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/recurrence.dart';
import '../../../../core/widgets/delete_with_undo.dart';
import '../../../../core/widgets/form_sheet.dart';
import '../../../../core/widgets/me_widgets.dart';
import '../../../../core/widgets/notice.dart';
import '../../data/habits_provider.dart';

class HabitsScreen extends ConsumerWidget {
  const HabitsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = context.me;
    final habits = ref.watch(habitsProvider);
    final completions = ref.watch(habitCompletionsProvider);
    final today = ref.watch(todayProvider);

    final Widget body;
    if (habits.hasError || completions.hasError) {
      body = EmptyNote(title: tr('Could not load habits'));
    } else if (!habits.hasValue || !completions.hasValue) {
      body = const Center(child: CircularProgressIndicator());
    } else if (habits.requireValue.isEmpty) {
      body = EmptyNote(
        title: tr('No habits yet'),
        text: tr('Pick one small thing to do every day, or a few times a week.'),
        action: tr('New habit'),
        onAction: () => showFormSheet<void>(context, const _HabitSheet()),
      );
    } else {
      final all = habits.requireValue;
      final done = ref.watch(habitsDoneTodayProvider).valueOrNull ?? const <int>{};
      body = ListView(
        padding: const EdgeInsets.fromLTRB(pagePadding, 4, pagePadding, 100),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  tr('{0} of {1} done today', [all.where((h) => done.contains(h.id)).length, all.length]),
                  style: AppTypography.bodyMedium.copyWith(color: me.mute),
                ),
              ),
              StepBars(done: all.where((h) => done.contains(h.id)).length, total: all.length),
            ],
          ),
          const SizedBox(height: 16),
          ExcludeSemantics(
            child: Row(
              children: [
                for (var i = 6; i >= 0; i--)
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        WeekLetters.name(addDays(today, -i).weekday),
                        style: AppTypography.bodySmall.copyWith(
                          color: i == 0 ? me.accent : me.mute,
                          fontWeight: i == 0 ? FontWeight.w600 : FontWeight.w400,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          for (final habit in all)
            SwipeToDelete(
              id: habit.id,
              onDelete: () => deleteWithUndo(
                context,
                ref,
                type: 'habit',
                id: habit.id,
                title: habit.title,
                message: tr('Habit deleted'),
                delete: (db) => db.deleteHabit(habit.id),
              ),
              child: _HabitRow(habit),
            ),
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(tr('Habits'))),
      body: body,
      floatingActionButton: FloatingActionButton(
        heroTag: 'habits_fab',
        tooltip: tr('New habit'),
        onPressed: () => showFormSheet<void>(context, const _HabitSheet()),
        child: const Icon(Icons.add_rounded),
      ),
    );
  }
}

/// A habit with its last seven days. Any of them can be ticked.
class _HabitRow extends ConsumerWidget {
  const _HabitRow(this.habit);

  final Habit habit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = context.me;
    final today = ref.watch(todayProvider);
    final streak = ref.watch(habitStreakProvider(habit));
    final days = {
      for (final c in ref.watch(habitCompletionsProvider).valueOrNull ?? const <HabitCompletion>[])
        if (c.habitId == habit.id) startOfDay(c.completedDate),
    };
    final weekly = habit.targetDaysPerWeek < 7;
    final monday = addDays(today, 1 - today.weekday);
    final thisWeek = [for (var i = 0; i < 7; i++) addDays(monday, i)].where(days.contains).length;
    final reminder = parseReminderTimes(habit.reminderTime).firstOrNull;
    final color = HabitColors.of(habit.color) ?? me.accent;
    final small = AppTypography.bodyMedium.copyWith(fontSize: 14, color: me.mute);

    return DecoratedBox(
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: me.line))),
      child: Column(
        children: [
          Semantics(
            button: true,
            hint: tr('Edit habit'),
            child: InkWell(
              onTap: () => showFormSheet<void>(context, _HabitSheet(habit: habit)),
              child: Padding(
                padding: const EdgeInsets.only(top: 14, bottom: 8),
                child: Row(
                  children: [
                    if (habit.emoji != noHabitEmoji)
                      Padding(
                        padding: const EdgeInsets.only(right: 10),
                        child: ExcludeSemantics(child: Text(habit.emoji, style: const TextStyle(fontSize: 20))),
                      ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(habit.title, style: AppTypography.labelLarge.copyWith(fontSize: 16, color: me.ink)),
                          Text(
                            [
                              weekly
                                  ? tr('{0} of {1} this week', [thisWeek, habit.targetDaysPerWeek])
                                  : tr('Every day'),
                              if (reminder != null)
                                formatClock(context, TimeOfDay(hour: reminder.hour, minute: reminder.minute)),
                            ].join(', '),
                            style: small,
                          ),
                        ],
                      ),
                    ),
                    if (streak > 0) ...[
                      const SizedBox(width: 12),
                      MergeSemantics(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              '$streak',
                              style: AppTypography.headingMedium.copyWith(color: me.ink, height: 1.15),
                            ),
                            Text(
                              weekly
                                  ? tr(streak == 1 ? 'week in a row' : 'weeks in a row')
                                  : tr(streak == 1 ? 'day in a row' : 'days in a row'),
                              style: small,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Row(
              children: [
                for (var i = 6; i >= 0; i--)
                  Expanded(
                    child: _Day(
                      name: habit.title,
                      day: addDays(today, -i),
                      done: days.contains(addDays(today, -i)),
                      today: i == 0,
                      color: color,
                      onTap: () {
                        final day = addDays(today, -i);
                        HapticFeedback.mediumImpact();
                        ref.read(databaseProvider).setHabitDone(
                              habit.id,
                              // A day that was forgotten counts from noon, today from now.
                              i == 0 ? DateTime.now() : DateTime(day.year, day.month, day.day, 12),
                              !days.contains(day),
                            );
                      },
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Day extends StatelessWidget {
  const _Day({
    required this.name,
    required this.day,
    required this.done,
    required this.today,
    required this.color,
    required this.onTap,
  });

  final String name;
  final DateTime day;
  final bool done;
  final bool today;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final me = context.me;
    return Semantics(
      checked: done,
      button: true,
      label: '$name, ${WeekLetters.name(day.weekday, pattern: 'EEEE')}',
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: done ? color : me.fill,
              borderRadius: BorderRadius.circular(10),
              border: today && !done ? Border.all(color: color, width: 2) : null,
            ),
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.2,
              child: done
                  ? Icon(Icons.check_rounded, size: 20, color: me.onAccent)
                  : Text(
                      '${day.day}',
                      style: AppTypography.labelMedium.copyWith(
                        fontSize: 14,
                        color: today ? me.ink : me.mute,
                        fontWeight: today ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HabitSheet extends ConsumerStatefulWidget {
  const _HabitSheet({this.habit});

  final Habit? habit;

  @override
  ConsumerState<_HabitSheet> createState() => _HabitSheetState();
}

class _HabitSheetState extends ConsumerState<_HabitSheet> {
  late final _titleCtrl = TextEditingController(text: widget.habit?.title);
  late String _emoji = widget.habit?.emoji ?? noHabitEmoji;
  late int _targetDays = widget.habit?.targetDaysPerWeek ?? 7;
  late String _color = widget.habit?.color ?? 'primary';
  late TimeOfDay? _reminderTime = _parseReminderTime(widget.habit?.reminderTime);

  TimeOfDay? _parseReminderTime(String? timeStr) {
    if (timeStr == null || !timeStr.contains(':')) return null;
    final parts = timeStr.split(':');
    if (parts.length != 2) return null;
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null || minute == null) return null;
    return TimeOfDay(hour: hour, minute: minute);
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_titleCtrl.text.trim().isEmpty) return showNotice(context, tr('Enter a name'));
    final db = ref.read(databaseProvider);
    final reminderTimeStr = _reminderTime != null
        ? '${_reminderTime!.hour.toString().padLeft(2, '0')}:${_reminderTime!.minute.toString().padLeft(2, '0')}'
        : null;

    if (widget.habit != null) {
      // Update existing habit
      await db.updateHabit(HabitsCompanion(
        id: Value(widget.habit!.id),
        title: Value(_titleCtrl.text.trim()),
        emoji: Value(_emoji),
        targetDaysPerWeek: Value(_targetDays),
        color: Value(_color),
        reminderTime: Value(reminderTimeStr),
      ));

      ref.read(activityLogProvider.notifier).log(
        entityType: 'habit',
        entityTitle: _titleCtrl.text.trim(),
        action: 'updated',
      );
    } else {
      await db.addHabit(HabitsCompanion(
        title: Value(_titleCtrl.text.trim()),
        emoji: Value(_emoji),
        targetDaysPerWeek: Value(_targetDays),
        color: Value(_color),
        reminderTime: Value(reminderTimeStr),
        createdAt: Value(DateTime.now()),
      ));

      ref.read(activityLogProvider.notifier).log(
        entityType: 'habit',
        entityTitle: _titleCtrl.text.trim(),
        action: 'added',
      );
    }

    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final me = context.me;
    final colors = {
      'primary': tr('Blue'),
      'success': tr('Green'),
      'teal': tr('Teal'),
      'purple': tr('Purple'),
      'pink': tr('Pink'),
      'error': tr('Red'),
      'orange': tr('Orange'),
      'warning': tr('Yellow'),
    };
    return FormSheet(
      title: widget.habit != null ? tr('Edit habit') : tr('New habit'),
      children: [
        TextField(
          controller: _titleCtrl,
          autofocus: widget.habit == null,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(hintText: tr('Habit name')),
        ),
        SheetLabel(
          tr('Days a week'),
          trailing: Text(
            _targetDays == 7 ? tr('Every day') : tr('{0} days per week', [_targetDays]),
            style: AppTypography.bodyMedium.copyWith(fontSize: 14, color: me.mute),
          ),
        ),
        Row(
          children: [
            for (var days = 1; days <= 7; days++)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: _targetDays == days,
                  label: tr('{0} days per week', [days]),
                  excludeSemantics: true,
                  onTap: () => setState(() => _targetDays = days),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() => _targetDays = days),
                    child: Container(
                      height: 44,
                      margin: EdgeInsets.only(right: days == 7 ? 0 : 4),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: days <= _targetDays ? me.soft : me.fill,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '$days',
                        style: AppTypography.labelLarge.copyWith(color: days <= _targetDays ? me.onSoft : me.mute),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        SheetLabel(tr('Color')),
        Wrap(
          children: [
            for (final MapEntry(key: name, value: label) in colors.entries)
              Semantics(
                button: true,
                selected: _color == name,
                label: label,
                excludeSemantics: true,
                onTap: () => setState(() => _color = name),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _color = name),
                  child: SizedBox.square(
                    dimension: 44,
                    child: Center(
                      child: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(color: HabitColors.of(name) ?? me.accent, shape: BoxShape.circle),
                        child: _color == name ? Icon(Icons.check_rounded, size: 18, color: me.onAccent) : null,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        SheetLabel(tr('Icon')),
        Wrap(
          spacing: 4,
          runSpacing: 4,
          children: [
            for (final emoji in habitEmojis)
              Semantics(
                button: true,
                selected: _emoji == emoji,
                label: emoji == noHabitEmoji ? tr('None') : emoji,
                excludeSemantics: true,
                onTap: () => setState(() => _emoji = emoji),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _emoji = emoji),
                  child: Container(
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: _emoji == emoji ? me.soft : null,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: emoji == noHabitEmoji
                        ? Icon(Icons.block_rounded, size: 22, color: _emoji == emoji ? me.onSoft : me.mute)
                        : Text(emoji, style: const TextStyle(fontSize: 20)),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr('Reminder')),
          subtitle: Text(_reminderTime == null ? tr('Off') : formatClock(context, _reminderTime!)),
          trailing: _reminderTime != null
              ? IconButton(
                  tooltip: tr('Clear'),
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => setState(() => _reminderTime = null),
                )
              : Icon(Icons.chevron_right_rounded, color: me.mute),
          onTap: () async {
            final time = await showTimePicker(
              context: context,
              initialTime: _reminderTime ?? const TimeOfDay(hour: 20, minute: 0),
            );
            if (time != null && mounted) setState(() => _reminderTime = time);
          },
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: FilledButton(onPressed: _save, child: Text(tr('Save'))),
        ),
      ],
    );
  }
}
