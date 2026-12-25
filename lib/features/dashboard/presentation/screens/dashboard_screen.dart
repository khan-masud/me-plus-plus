import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/l10n/tr.dart';
import '../../../../core/providers/today_provider.dart';
import '../../../../core/services/update_checker.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/phone.dart';
import '../../../../core/utils/recurrence.dart';
import '../../../../core/widgets/form_sheet.dart';
import '../../../../core/widgets/main_shell.dart';
import '../../../../core/widgets/me_widgets.dart';
import '../../../../providers/dashboard_preferences_provider.dart';
import '../../../birthday/data/birthday_provider.dart';
import '../../../diary/data/diary_provider.dart';
import '../../../diary/data/mood.dart';
import '../../../diary/presentation/mood_slider.dart';
import '../../../habits/data/habits_provider.dart';
import '../../../routine/data/routine_provider.dart';
import '../../../todo/data/due.dart';
import '../../../todo/data/todo_provider.dart';
import '../../../todo/presentation/widgets/task_row.dart';
import '../../data/daily_info_provider.dart';
import '../../data/day_plan.dart';
import '../../data/weather_provider.dart';
import '../widgets/daily_reading.dart';
import '../widgets/day_line.dart';
import '../widgets/habit_tiles.dart';
import '../widgets/weather_timeline.dart';

/// The Today tab.
class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  /// Null stands for today, so the screen moves on at midnight.
  DateTime? _day;

  /// The block that was tapped on the day line.
  String? _picked;
  late final Timer _clock;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(minutes: 1), (_) => setState(() {}));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) UpdateChecker.checkInBackground(context);
    });
  }

  @override
  void dispose() {
    _clock.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    ref
      ..invalidate(allTodosStreamProvider)
      ..invalidate(todayCompletionsProvider)
      ..invalidate(habitCompletionsProvider)
      ..invalidate(allDiaryEntriesProvider)
      ..invalidate(dailyInfoProvider)
      ..invalidate(weatherProvider);
    await Future<void>.delayed(const Duration(milliseconds: 300));
  }

  Future<void> _finish(PlanItem item) async {
    setState(() => _picked = null);
    if (item.todo != null) {
      await toggleTodo(context, ref, item.todo!);
    } else {
      await ref.read(databaseProvider).markRoutineItemCompleted(item.step!.id);
    }
  }

  Future<void> _saveMood(DiaryEntry? entry, Mood mood) async {
    final db = ref.read(databaseProvider);
    final now = DateTime.now();
    if (entry == null) {
      await db.addDiaryEntry(DiaryEntriesCompanion.insert(
        date: startOfDay(now),
        content: '',
        mood: Value(mood.value),
        createdAt: now,
        updatedAt: now,
      ));
    } else {
      await db.updateDiaryEntry(
        DiaryEntriesCompanion(id: Value(entry.id), mood: Value(mood.value), updatedAt: Value(now)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = context.me;
    final today = ref.watch(todayProvider);
    final now = DateTime.now();
    final day = _day ?? today;
    final isToday = isSameDay(day, today);
    final all = ref.watch(allTodosStreamProvider).valueOrNull;
    final tasks = tasksOn(day, all ?? const [], now);
    final prefs = ref.watch(dashboardPreferencesProvider);

    final routineIds = {for (final r in ref.watch(todayRoutinesProvider).valueOrNull ?? const []) r.id};
    final steps = [
      for (final s in ref.watch(allRoutineItemsProvider).valueOrNull ?? const <RoutineItem>[])
        if (routineIds.contains(s.routineId)) s,
    ];
    final stepsDone = {
      for (final c in ref.watch(todayCompletionsProvider).valueOrNull ?? const <RoutineCompletion>[]) c.routineItemId,
    };
    final timed = isToday ? timedPlan(day, tasks, steps, stepsDone) : const <PlanItem>[];
    final next = isToday
        ? timed.where((i) => i.key == _picked && !i.done).firstOrNull ?? nextUp(timed, tasks, now)
        : null;

    final habits = isToday ? ref.watch(habitsProvider).valueOrNull ?? const <Habit>[] : const <Habit>[];
    final birthdays = [
      for (final b in ref.watch(birthdaysProvider).valueOrNull ?? const <Birthday>[])
        if (isSameDay(nextBirthday(b.dateOfBirth, day), day)) b,
    ];
    final diary = ref.watch(allDiaryEntriesProvider).valueOrNull;
    final entry = diary?.where((e) => isSameDay(e.date, today)).firstOrNull;
    const gap = SizedBox(height: 24);

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(pagePadding, 20, pagePadding, 28),
            children: [
              PageTitle(
                isToday ? tr('Today') : DateFormat.EEEE().format(day),
                subtitle: _DateLine(day: day, showWeather: isToday && prefs.showWeather),
                actions: [
                  RoundButton(
                    icon: Icons.search_rounded,
                    label: tr('Search everything'),
                    onTap: () => Navigator.of(context).pushNamed('/search'),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              _WeekStrip(
                today: today,
                selected: day,
                tasks: all ?? const [],
                onPick: (d) => setState(() => _day = isSameDay(d, today) ? null : d),
              ),
              if (timed.isNotEmpty) ...[
                const SizedBox(height: 18),
                DayLine(
                  items: timed,
                  now: now,
                  selected: next?.key,
                  onPick: (item) => setState(() => _picked = item.key),
                ),
              ],
              if (next != null) ...[
                const SizedBox(height: 16),
                _NextCard(key: ValueKey(next.key), item: next, now: now, onDone: () => _finish(next)),
              ],
              for (final b in birthdays) ...[const SizedBox(height: 12), _BirthdayRow(b)],
              gap,
              SectionHead(
                tr('Tasks'),
                action: tr('All tasks'),
                onAction: () => ref.read(shellTabProvider.notifier).state = ShellTab.tasks,
              ),
              if (all != null && tasks.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    isToday ? tr('Nothing is due today.') : tr('Nothing planned for this day.'),
                    style: AppTypography.bodyMedium.copyWith(color: me.mute),
                  ),
                ),
              for (final t in tasks) TaskRow(key: ValueKey(t.id), todo: t),
              if (isToday && steps.isNotEmpty) ...[
                const SizedBox(height: 12),
                _RoutineRow(done: steps.where((s) => stepsDone.contains(s.id)).length, total: steps.length),
              ],
              if (habits.isNotEmpty) ...[
                gap,
                SectionHead(
                  tr('Habits'),
                  action: tr('All habits'),
                  onAction: () => Navigator.of(context).pushNamed('/habits'),
                ),
                const SizedBox(height: 4),
                HabitTiles(habits: habits.take(6).toList()),
              ],
              if (isToday && diary != null && !(entry?.isLocked ?? false)) ...[
                gap,
                MoodSlider(mood: Mood.of(entry?.mood), onChanged: (m) => _saveMood(entry, m)),
              ],
              if (isToday && (prefs.showDailyMotivation || prefs.showDailyEvents)) ...[gap, const DailyReading()],
            ],
          ),
        ),
      ),
    );
  }
}

/// The date, and next to it the weather with more behind a tap.
class _DateLine extends ConsumerWidget {
  const _DateLine({required this.day, required this.showWeather});

  final DateTime day;
  final bool showWeather;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final style = AppTypography.bodyMedium.copyWith(color: context.me.mute);
    final date = Text(DateFormat('EEEE d MMMM').format(day), style: style);
    if (!showWeather) return date;
    final weather = ref.watch(weatherProvider);
    final now = weather.valueOrNull?.current;
    final label = now != null
        ? '${now.temperature.round()}°, ${describeWeather(now.code, isDay: now.isDay).label.toLowerCase()}'
        : weather.hasError
            ? tr('Show the weather')
            : null;
    return Wrap(
      spacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        date,
        if (label != null)
          Semantics(
            button: true,
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => showFormSheet<void>(
                context,
                FormSheet(title: tr('Weather'), children: const [WeatherTimeline()]),
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 32, minWidth: 44),
                child: Center(
                  widthFactor: 1,
                  child: Text(label, style: style.copyWith(color: context.me.accent, fontWeight: FontWeight.w500)),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// This week, Monday first. Every ring closes as the tasks of its day get done.
class _WeekStrip extends StatelessWidget {
  const _WeekStrip({required this.today, required this.selected, required this.tasks, required this.onPick});

  final DateTime today;
  final DateTime selected;
  final List<Todo> tasks;
  final ValueChanged<DateTime> onPick;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final monday = addDays(today, 1 - today.weekday);
    return Row(
      children: [
        for (var i = 0; i < 7; i++)
          Expanded(
            child: Builder(
              builder: (context) {
                final day = addDays(monday, i);
                final part = partDone(day, tasks, now);
                final on = isSameDay(day, selected);
                final percent = part == null ? '' : ', ${tr('{0}% done', [(part * 100).round()])}';
                return Semantics(
                  button: true,
                  selected: on,
                  label: '${DateFormat('EEEE d MMMM').format(day)}$percent',
                  excludeSemantics: true,
                  onTap: () => onPick(day),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onPick(day),
                    child: Column(
                      children: [
                        MediaQuery.withClampedTextScaling(
                          maxScaleFactor: 1.2,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              DateFormat.E().format(day),
                              style: AppTypography.bodySmall.copyWith(color: context.me.mute),
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        FittedBox(
                          child: RingDay(day: day.day, part: part, selected: on, today: isSameDay(day, today)),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

class _NextCard extends StatelessWidget {
  const _NextCard({super.key, required this.item, required this.now, required this.onDone});

  final PlanItem item;
  final DateTime now;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final me = context.me;
    final start = item.start;
    final late = item.todo != null ? isOverdue(item.todo!, now) : item.isOver(now);
    final running = start != null && !start.isAfter(now) && !late;
    final minutes = start == null ? 0 : (start.difference(now).inSeconds / 60).ceil();
    final small = AppTypography.bodyMedium.copyWith(fontSize: 14, color: me.onAccent);
    final time = start == null
        ? null
        : isSameDay(start, now)
            ? DateFormat.jm().format(start)
            : dueLabel(start, now);
    return Container(
      decoration: BoxDecoration(color: me.accent, borderRadius: BorderRadius.circular(20)),
      padding: const EdgeInsets.fromLTRB(8, 16, 8, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        late
                            ? tr('Late')
                            : running
                                ? tr('Now')
                                : time == null
                                    ? tr('Next')
                                    : tr('Next, {0}', [time]),
                        style: small,
                      ),
                    ),
                    if (late && time != null)
                      Text(time, style: small)
                    else if (minutes > 0)
                      Text(
                        minutes < 60
                            ? tr('in {0} min', [minutes])
                            : tr('in {0} h', [(minutes / 60).toStringAsFixed(minutes < 600 && minutes % 60 != 0 ? 1 : 0)]),
                        style: small,
                      ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(item.title, style: AppTypography.headingMedium.copyWith(color: me.onAccent)),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SlideToFinish(label: tr('Slide when done'), onDone: onDone),
        ],
      ),
    );
  }
}

class _RoutineRow extends StatelessWidget {
  const _RoutineRow({required this.done, required this.total});

  final int done;
  final int total;

  @override
  Widget build(BuildContext context) => Tile(
        onTap: () => Navigator.of(context).pushNamed('/routines'),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(tr('Routine'), style: AppTypography.labelLarge.copyWith(color: context.me.ink)),
                  Text(
                    tr('{0} of {1} steps done', [done, total]),
                    style: AppTypography.bodyMedium.copyWith(fontSize: 14, color: context.me.mute),
                  ),
                ],
              ),
            ),
            StepBars(done: done, total: total),
            const SizedBox(width: 4),
            Icon(Icons.chevron_right_rounded, color: context.me.mute),
          ],
        ),
      );
}

class _BirthdayRow extends StatelessWidget {
  const _BirthdayRow(this.person);

  final Birthday person;

  @override
  Widget build(BuildContext context) {
    final number = whatsAppNumber(person.phone);
    return Tile(
      onTap: () => Navigator.of(context).pushNamed('/birthdays'),
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      child: Row(
        children: [
          Icon(Icons.cake_outlined, color: context.me.ink),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              tr('It is {0}\'s birthday', [person.personName]),
              style: AppTypography.labelLarge.copyWith(color: context.me.ink),
            ),
          ),
          if (number != null)
            TextButton(
              onPressed: () {
                final wish = Uri.encodeComponent(
                  tr('Happy Birthday {0}! Wishing you a fantastic year ahead!', [person.personName]),
                );
                launchUrl(Uri.parse('https://wa.me/$number?text=$wish'), mode: LaunchMode.externalApplication);
              },
              child: Text(tr('Wish')),
            )
          else
            const SizedBox(height: 40),
        ],
      ),
    );
  }
}
