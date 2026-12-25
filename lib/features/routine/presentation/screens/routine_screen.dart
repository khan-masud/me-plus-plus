import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/l10n/tr.dart';
import '../../../../core/providers/activity_log_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/delete_with_undo.dart';
import '../../../../core/widgets/form_sheet.dart';
import '../../../../core/widgets/me_widgets.dart';
import '../../../../core/widgets/task_checkbox.dart';
import '../../../pomodoro/data/focus_timer.dart';
import '../../../pomodoro/presentation/screens/pomodoro_screen.dart';
import '../../../todo/presentation/widgets/task_row.dart';
import '../../data/routine_provider.dart';
import '../widgets/routine_heatmap_sheet.dart';
import '../widgets/routine_sheets.dart';
import 'routine_focus_player_dialog.dart';

class RoutineScreen extends ConsumerWidget {
  const RoutineScreen({super.key});

  static int? _priority(RoutinePriorityFilter filter) => switch (filter) {
        RoutinePriorityFilter.all => null,
        RoutinePriorityFilter.high => 3,
        RoutinePriorityFilter.medium => 2,
        RoutinePriorityFilter.low => 1,
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(todayRoutinesProvider);
    final filter = ref.watch(routinePriorityFilterProvider);
    final progress = ref.watch(todayRoutineProgressProvider).valueOrNull;
    void add() => showFormSheet<void>(context, const RoutineSheet());

    final Widget body;
    if (today.hasError) {
      body = EmptyNote(title: tr('Could not load routines'));
    } else if (!today.hasValue) {
      body = const Center(child: CircularProgressIndicator());
    } else if (today.requireValue.isEmpty) {
      body = EmptyNote(
        title: tr('No routine for today'),
        text: tr('A routine is a few steps in a row, like what you do every morning.'),
        action: tr('New routine'),
        onAction: add,
      );
    } else {
      final wanted = _priority(filter);
      final routines = [
        for (final r in today.requireValue)
          if (wanted == null || r.priority == wanted) r,
      ]..sort((a, b) {
          final byPriority = b.priority.compareTo(a.priority);
          return byPriority != 0 ? byPriority : a.title.toLowerCase().compareTo(b.title.toLowerCase());
        });
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(pagePadding, 0, pagePadding, 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    tr('{0} of {1} steps done today', [progress?.done ?? 0, progress?.total ?? 0]),
                    style: AppTypography.bodyMedium.copyWith(color: context.me.mute),
                  ),
                ),
                if ((progress?.total ?? 0) > 0) StepBars(done: progress!.done, total: progress.total),
              ],
            ),
          ),
          if (wanted != null || {for (final r in today.requireValue) r.priority}.length > 1)
            ChipStrip(
              chips: [
                for (final (value, label) in [
                  (RoutinePriorityFilter.all, tr('All')),
                  (RoutinePriorityFilter.high, tr('High')),
                  (RoutinePriorityFilter.medium, tr('Medium')),
                  (RoutinePriorityFilter.low, tr('Low')),
                ])
                  (
                    label: label,
                    selected: filter == value,
                    onTap: () => ref.read(routinePriorityFilterProvider.notifier).state = value,
                  ),
              ],
            ),
          Expanded(
            child: routines.isEmpty
                ? EmptyNote(title: tr('No routine with this priority today'))
                : ListView(
                    padding: const EdgeInsets.fromLTRB(pagePadding, 8, pagePadding, 100),
                    children: [for (final r in routines) _RoutineSection(key: ValueKey(r.id), routine: r)],
                  ),
          ),
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Routines')),
        actions: [
          IconButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const _ManageRoutinesScreen())),
            icon: const Icon(Icons.tune_rounded),
            tooltip: tr('Manage Routines'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: body,
      floatingActionButton: FloatingActionButton(
        heroTag: 'routine_fab',
        tooltip: tr('New routine'),
        onPressed: add,
        child: const Icon(Icons.add_rounded),
      ),
    );
  }
}

enum _Choice { step, history, edit }

/// A routine with its steps on a line, because they come one after the other.
class _RoutineSection extends ConsumerWidget {
  const _RoutineSection({super.key, required this.routine});

  final Routine routine;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = context.me;
    final steps = ref.watch(routineItemsProvider(routine.id)).valueOrNull;
    final doneIds = {
      for (final c in ref.watch(todayCompletionsProvider).valueOrNull ?? const <RoutineCompletion>[]) c.routineItemId,
    };
    final streak = ref.watch(routineStreakProvider(routine)).valueOrNull ?? 0;
    final open = [for (final s in steps ?? const <RoutineItem>[]) if (!doneIds.contains(s.id)) s];
    final about = [
      if (routine.description?.trim().isNotEmpty ?? false) routine.description!.trim(),
      if (streak > 0) '$streak ${tr(streak == 1 ? 'day in a row' : 'days in a row')}',
    ].join(', ');

    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(routine.title, style: AppTypography.headingSmall.copyWith(color: me.ink)),
                    ),
                    if (about.isNotEmpty)
                      Text(about, style: AppTypography.bodyMedium.copyWith(fontSize: 14, color: me.mute)),
                  ],
                ),
              ),
              PopupMenuButton<_Choice>(
                icon: Icon(Icons.more_horiz_rounded, color: me.mute),
                tooltip: tr('More for {0}', [routine.title]),
                onSelected: (choice) => showFormSheet<void>(
                  context,
                  switch (choice) {
                    _Choice.step => RoutineItemSheet(routine: routine),
                    _Choice.history => RoutineHeatmapSheet(routine: routine),
                    _Choice.edit => RoutineSheet(routine: routine),
                  },
                ),
                itemBuilder: (_) => [
                  PopupMenuItem(value: _Choice.step, child: Text(tr('Add a step'))),
                  PopupMenuItem(value: _Choice.history, child: Text(tr('History'))),
                  PopupMenuItem(value: _Choice.edit, child: Text(tr('Edit routine'))),
                ],
              ),
            ],
          ),
          if (steps != null && steps.isEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                style: TextButton.styleFrom(padding: EdgeInsets.zero),
                onPressed: () => showFormSheet<void>(context, RoutineItemSheet(routine: routine)),
                child: Text(tr('Add the first step')),
              ),
            )
          else if (steps != null) ...[
            const SizedBox(height: 4),
            for (final (i, step) in steps.indexed)
              _Step(
                key: ValueKey(step.id),
                routine: routine,
                step: step,
                done: doneIds.contains(step.id),
                first: i == 0,
                last: i == steps.length - 1,
                afterDone: i > 0 && doneIds.contains(steps[i - 1].id),
              ),
            if (open.isNotEmpty) ...[
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: me.soft, foregroundColor: me.onSoft),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => RoutineFocusPlayerDialog(routine: routine, items: open),
                      fullscreenDialog: true,
                    ),
                  ),
                  child: Text(
                    tr(open.length == steps.length ? 'Start with a timer' : 'Go on with a timer'),
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _Step extends ConsumerStatefulWidget {
  const _Step({
    super.key,
    required this.routine,
    required this.step,
    required this.done,
    required this.first,
    required this.last,
    required this.afterDone,
  });

  final Routine routine;
  final RoutineItem step;
  final bool done;
  final bool first;
  final bool last;

  /// The step before is done, so the line to here is blue.
  final bool afterDone;

  @override
  ConsumerState<_Step> createState() => _StepState();
}

class _StepState extends ConsumerState<_Step> {
  bool _open = false;

  Future<void> _toggle() async {
    final db = ref.read(databaseProvider);
    final log = ref.read(activityLogProvider.notifier);
    if (widget.done) {
      await db.unmarkRoutineItemCompleted(widget.step.id);
    } else {
      HapticFeedback.mediumImpact();
      await db.markRoutineItemCompleted(widget.step.id);
    }
    log.log(type: 'update', entityType: 'routine', entityTitle: widget.step.title);
  }

  @override
  Widget build(BuildContext context) {
    final me = context.me;
    final step = widget.step;
    final parts = ref.watch(routineSubTasksProvider(step.id)).valueOrNull ?? const <RoutineSubTask>[];
    final time = stepTimeLabel(context, step);
    Widget line({double? top, double? bottom, double? height, required bool blue}) => Positioned(
          left: 12,
          top: top,
          bottom: bottom,
          height: height,
          width: 2,
          child: ColoredBox(color: blue ? me.accent : me.dot),
        );

    return Stack(
      children: [
        if (!widget.first) line(top: 0, height: 16, blue: widget.afterDone),
        if (!widget.last) line(top: 44, bottom: 0, blue: widget.done),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Transform.translate(
                  offset: const Offset(-9, 8),
                  child: TaskCheckbox(checked: widget.done, label: step.title, onTap: _toggle),
                ),
                Expanded(
                  child: Semantics(
                    button: true,
                    expanded: _open,
                    child: InkWell(
                      onTap: () => setState(() => _open = !_open),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 60),
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        alignment: Alignment.centerLeft,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              step.title,
                              style: AppTypography.bodyLarge.copyWith(
                                fontWeight: FontWeight.w500,
                                color: widget.done ? me.mute : me.ink,
                                decoration: widget.done ? TextDecoration.lineThrough : null,
                              ),
                            ),
                            if (time.isNotEmpty)
                              Text(time, style: AppTypography.bodyMedium.copyWith(fontSize: 14, color: me.mute)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                if (parts.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: StepsToggle(
                      name: step.title,
                      done: parts.where((p) => p.isCompleted).length,
                      total: parts.length,
                      open: _open,
                      onTap: () => setState(() => _open = !_open),
                    ),
                  ),
              ],
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              alignment: Alignment.topCenter,
              child: !_open
                  ? const SizedBox(width: double.infinity)
                  : Padding(
                      padding: const EdgeInsets.only(left: 35, bottom: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final part in parts)
                            StepLine(
                              title: part.title,
                              done: part.isCompleted,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                ref.read(databaseProvider).toggleRoutineSubTask(part.id, !part.isCompleted);
                              },
                            ),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              ActionChip(
                                label: Text(tr('Focus timer')),
                                onPressed: () => openFocusTimer(
                                  context,
                                  FocusTarget(title: step.title, routineItemId: step.id),
                                ),
                              ),
                              ActionChip(
                                label: Text(tr('Edit step')),
                                onPressed: () => showFormSheet<void>(
                                  context,
                                  RoutineItemSheet(routine: widget.routine, item: step),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Every routine, whatever day it is on.
class _ManageRoutinesScreen extends ConsumerWidget {
  const _ManageRoutinesScreen();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = context.me;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Manage Routines'))),
      body: ref.watch(routinesProvider).when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, __) => EmptyNote(title: tr('Could not load routines')),
            data: (routines) => routines.isEmpty
                ? EmptyNote(title: tr('No routines created yet'))
                : ListView(
                    padding: const EdgeInsets.fromLTRB(pagePadding, 0, pagePadding, 40),
                    children: [
                      for (final r in routines)
                        LineRow(
                          onTap: () => showFormSheet<void>(context, RoutineSheet(routine: r)),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(r.title, style: AppTypography.labelLarge.copyWith(color: me.ink)),
                                    if (r.description?.isNotEmpty ?? false)
                                      Text(
                                        r.description!,
                                        style: AppTypography.bodyMedium.copyWith(fontSize: 14, color: me.mute),
                                      ),
                                    const SizedBox(height: 4),
                                    WeekLetters(days: {for (final d in r.days.split(',')) int.tryParse(d) ?? 0}),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: tr('Delete'),
                                icon: Icon(Icons.delete_outline_rounded, color: me.mute),
                                onPressed: () => deleteWithUndo(
                                  context,
                                  ref,
                                  type: 'routine',
                                  id: r.id,
                                  title: r.title,
                                  message: tr('Routine "{0}" deleted', [r.title]),
                                  delete: (db) => db.deleteRoutine(r.id),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
          ),
    );
  }
}
