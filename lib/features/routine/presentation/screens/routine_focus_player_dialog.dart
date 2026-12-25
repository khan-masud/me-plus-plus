import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/services/notification_service.dart';
import '../../../../core/services/reminder_planner.dart';
import '../../../../core/widgets/me_widgets.dart';
import '../../../todo/presentation/widgets/task_row.dart';
import '../../data/routine_provider.dart';
import '../widgets/routine_sheets.dart';
import '../../../../core/l10n/tr.dart';

class RoutineFocusPlayerDialog extends ConsumerStatefulWidget {
  final Routine routine;
  final List<RoutineItem> items;

  const RoutineFocusPlayerDialog({
    super.key,
    required this.routine,
    required this.items,
  });

  @override
  ConsumerState<RoutineFocusPlayerDialog> createState() => _RoutineFocusPlayerDialogState();
}

class _RoutineFocusPlayerDialogState extends ConsumerState<RoutineFocusPlayerDialog> {
  static const _notificationId = 2;

  int _currentIndex = 0;
  late Duration _stepLength;
  Timer? _ticker;

  // Points in time instead of counted ticks: the screen may be off for most of
  // a step.
  Duration _spent = Duration.zero;
  Duration _spentOnStep = Duration.zero;
  DateTime? _runningSince;

  int _done = 0;
  bool _finished = false;
  bool _recorded = false;
  final _startedAt = DateTime.now();

  bool get _isRunning => _runningSince != null;
  Duration get _currentRun => _isRunning ? DateTime.now().difference(_runningSince!) : Duration.zero;
  int get _secondsRemaining {
    final left = _stepLength - _spentOnStep - _currentRun;
    return left.isNegative ? 0 : (left.inMilliseconds / 1000).ceil();
  }

  @override
  void initState() {
    super.initState();
    _startStep();
    _ticker = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (_isRunning) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    NotificationService().cancelTimerEnd(_notificationId);
    super.dispose();
  }

  static Duration _lengthOf(RoutineItem item) {
    final start = parseReminderTimes(item.startTime).firstOrNull;
    final end = parseReminderTimes(item.endTime).firstOrNull;
    if (start == null || end == null) return const Duration(minutes: 5);
    final minutes = (end.hour - start.hour) * 60 + end.minute - start.minute;
    return Duration(minutes: minutes > 0 ? minutes : 5);
  }

  void _startStep() {
    if (widget.items.isEmpty) return;
    _stepLength = _lengthOf(widget.items[_currentIndex]);
    _spentOnStep = Duration.zero;
    _resume();
  }

  void _resume() {
    _runningSince = DateTime.now();
    final left = _stepLength - _spentOnStep;
    if (left > Duration.zero) {
      NotificationService().scheduleTimerEnd(
        _notificationId,
        DateTime.now().add(left),
        tr('Time is up'),
        widget.items[_currentIndex].title,
      );
    }
  }

  void _pause() {
    final run = _currentRun;
    _spent += run;
    _spentOnStep += run;
    _runningSince = null;
    NotificationService().cancelTimerEnd(_notificationId);
  }

  Future<void> _completeCurrentStep() async {
    HapticFeedback.mediumImpact();
    final db = ref.read(databaseProvider);
    await db.markRoutineItemCompleted(widget.items[_currentIndex].id);
    _done++;
    if (mounted) _next();
  }

  void _next() {
    _pause();
    setState(() {
      if (_currentIndex + 1 < widget.items.length) {
        _currentIndex++;
        _startStep();
      } else {
        _finished = true;
      }
    });
    if (_finished) {
      HapticFeedback.heavyImpact();
      _record();
    }
  }

  void _skipCurrentStep() {
    HapticFeedback.lightImpact();
    _next();
  }

  /// Also called when the screen is closed half way, so the time is not lost.
  void _record() {
    if (_recorded || _spent.inSeconds < 10) return;
    _recorded = true;
    ref.read(databaseProvider).addFocusSession(FocusSessionsCompanion.insert(
          durationSeconds: _spent.inSeconds,
          startTime: _startedAt,
          endTime: DateTime.now(),
        ));
  }

  String _formatTime(int totalSeconds) {
    final m = totalSeconds ~/ 60;
    final s = totalSeconds % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final me = context.me;
    if (_finished) return _doneScreen(context);
    if (widget.items.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.routine.title)),
        body: EmptyNote(title: tr('No items in this routine')),
      );
    }

    final step = widget.items[_currentIndex];
    final last = _currentIndex + 1 == widget.items.length;
    final parts = ref.watch(routineSubTasksProvider(step.id)).valueOrNull ?? const <RoutineSubTask>[];
    final left = _secondsRemaining;
    final time = stepTimeLabel(context, step);

    return PopScope(
      onPopInvokedWithResult: (popped, _) {
        if (!popped) return;
        _pause();
        _record();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: tr('Close'),
            icon: const Icon(Icons.close_rounded),
            onPressed: () => Navigator.pop(context),
          ),
          title: Text(widget.routine.title, style: AppTypography.headingSmall.copyWith(color: me.ink)),
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: pagePadding),
            child: Column(
              children: [
                Semantics(
                  label: tr('Step {0} of {1}', [_currentIndex + 1, widget.items.length]),
                  child: StepBars(done: _currentIndex, total: widget.items.length, wide: true),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Column(
                      children: [
                        TickDial(
                          part: left / _stepLength.inSeconds,
                          size: 240,
                          color: left == 0 ? me.bad : null,
                          child: Column(
                            children: [
                              Text(
                                _formatTime(left),
                                style: AppTypography.displayLarge.copyWith(
                                  color: me.ink,
                                  fontSize: 48,
                                  fontFeatures: const [FontFeature.tabularFigures()],
                                ),
                              ),
                              Text(
                                left == 0
                                    ? tr('Time is up')
                                    : _isRunning
                                        ? tr('Step {0} of {1}', [_currentIndex + 1, widget.items.length])
                                        : tr('Paused'),
                                style: AppTypography.bodyMedium.copyWith(color: me.mute),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),
                        Text(
                          step.title,
                          textAlign: TextAlign.center,
                          style: AppTypography.headingLarge.copyWith(color: me.ink),
                        ),
                        if (time.isNotEmpty)
                          Text(time, style: AppTypography.bodyMedium.copyWith(color: me.mute)),
                        if (parts.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          for (final part in parts)
                            StepLine(
                              title: part.title,
                              done: part.isCompleted,
                              onTap: () => ref.read(databaseProvider).toggleRoutineSubTask(part.id, !part.isCompleted),
                            ),
                        ],
                      ],
                    ),
                  ),
                ),
                if (!last)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      tr('Then: {0}', [widget.items[_currentIndex + 1].title]),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.bodyMedium.copyWith(color: me.mute),
                    ),
                  ),
                TimerButtons(
                  main: last ? tr('Finish') : tr('Done, next'),
                  onMain: _completeCurrentStep,
                  left: (
                    icon: _isRunning ? Icons.pause_rounded : Icons.play_arrow_rounded,
                    label: _isRunning ? tr('Pause Timer') : tr('Resume Timer'),
                    onTap: () => setState(_isRunning ? _pause : _resume),
                  ),
                  right: (icon: Icons.skip_next_rounded, label: tr('Skip'), onTap: _skipCurrentStep),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _doneScreen(BuildContext context) {
    final me = context.me;
    final all = widget.items.length;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(pagePadding),
          child: Column(
            children: [
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        TickDial(
                          part: _done / all,
                          size: 220,
                          child: Text(
                            tr('{0} of {1}', [_done, all]),
                            style: AppTypography.displayMedium.copyWith(color: me.ink),
                          ),
                        ),
                        const SizedBox(height: 24),
                        Text(
                          _done == all ? tr('{0} is done', [widget.routine.title]) : tr('That was it for now'),
                          textAlign: TextAlign.center,
                          style: AppTypography.headingLarge.copyWith(color: me.ink),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          tr('It took {0}', [_formatTime(_spent.inSeconds)]),
                          style: AppTypography.bodyLarge.copyWith(color: me.mute),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              TimerButtons(main: tr('Close'), onMain: () => Navigator.pop(context)),
            ],
          ),
        ),
      ),
    );
  }
}
