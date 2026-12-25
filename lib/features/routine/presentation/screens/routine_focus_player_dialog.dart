import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/services/notification_service.dart';
import '../../../../core/services/reminder_planner.dart';
import '../../../../core/widgets/task_checkbox.dart';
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
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    if (_finished) {
      return _buildCelebrationScreen(theme, isDark);
    }

    if (widget.items.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.routine.title)),
        body: Center(child: Text(tr('No items in this routine'))),
      );
    }

    final currentItem = widget.items[_currentIndex];
    final nextItem = (_currentIndex + 1 < widget.items.length) ? widget.items[_currentIndex + 1] : null;
    final progress = (_currentIndex + 1) / widget.items.length;
    final timerProgress = (_secondsRemaining / _stepLength.inSeconds).clamp(0.0, 1.0);
    final subTasksAsync = ref.watch(routineSubTasksProvider(currentItem.id));
    final subTasks = subTasksAsync.valueOrNull ?? [];

    return PopScope(
      onPopInvokedWithResult: (popped, _) {
        if (!popped) return;
        _pause();
        _record();
      },
      child: Scaffold(
      backgroundColor: isDark ? const Color(0xFF090D16) : const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
tooltip: tr('Close'),
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.pop(context),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.routine.title,
              style: AppTypography.headingSmall.copyWith(fontWeight: FontWeight.bold),
            ),
            Text(
              tr('Step {0} of {1}', [_currentIndex + 1, widget.items.length]),
              style: AppTypography.labelSmall.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: Icon(_isRunning ? Icons.pause_circle_outline_rounded : Icons.play_circle_outline_rounded),
            iconSize: 28,
            onPressed: () => setState(_isRunning ? _pause : _resume),
            tooltip: _isRunning ? tr('Pause Timer') : tr('Resume Timer'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Overall Step Progress
            LinearProgressIndicator(
              value: progress,
              backgroundColor: theme.colorScheme.outline.withValues(alpha: 0.15),
              color: AppColors.primary,
              minHeight: 4,
            ),

            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
                physics: const BouncingScrollPhysics(),
                child: Column(
                  children: [
                    // Timer Circle
                    Stack(
                      alignment: Alignment.center,
                      children: [
                        SizedBox(
                          width: 200,
                          height: 200,
                          child: CircularProgressIndicator(
                            value: timerProgress,
                            strokeWidth: 8,
                            backgroundColor: theme.colorScheme.outline.withValues(alpha: 0.15),
                            valueColor: AlwaysStoppedAnimation<Color>(
                              _secondsRemaining == 0 ? AppColors.error : AppColors.primary,
                            ),
                          ),
                        ),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _formatTime(_secondsRemaining),
                              style: AppTypography.displayLarge.copyWith(
                                fontWeight: FontWeight.w800,
                                fontSize: 42,
                                letterSpacing: 2,
                                color: theme.colorScheme.onSurface,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _isRunning ? tr('FOCUSING') : tr('PAUSED'),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 1.5,
                                color: _isRunning ? AppColors.success : AppColors.warning,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ).animate().scale(begin: const Offset(0.9, 0.9), duration: 300.ms),

                    const SizedBox(height: 28),

                    // Current Item Card
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surface,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: AppColors.primary.withValues(alpha: 0.3),
                          width: 1.5,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.primary.withValues(alpha: isDark ? 0.2 : 0.08),
                            blurRadius: 16,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: AppColors.primary.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  tr('CURRENT TASK'),
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.primary,
                                    letterSpacing: 1,
                                  ),
                                ),
                              ),
                              const Spacer(),
                              if (currentItem.startTime != null)
                                Row(
                                  children: [
                                    Icon(Icons.schedule_rounded, size: 14, color: theme.colorScheme.onSurfaceVariant),
                                    const SizedBox(width: 4),
                                    Text(
                                      stepTimeLabel(context, currentItem),
                                      style: AppTypography.labelSmall.copyWith(color: theme.colorScheme.onSurfaceVariant),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            currentItem.title,
                            style: AppTypography.headingMedium.copyWith(
                              color: theme.colorScheme.onSurface,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          if (subTasks.isNotEmpty) ...[
                            const SizedBox(height: 14),
                            const Divider(height: 1),
                            const SizedBox(height: 12),
                            ...subTasks.map((st) => Padding(
                                  padding: const EdgeInsets.only(bottom: 6),
                                  child: Row(
                                    children: [
                                      TaskCheckbox(
                                        checked: st.isCompleted,
                                        label: st.title,
                                        onTap: () =>
                                            ref.read(databaseProvider).toggleRoutineSubTask(st.id, !st.isCompleted),
                                      ),
                                      Expanded(
                                        child: Text(
                                          st.title,
                                          style: AppTypography.bodyMedium.copyWith(
                                            decoration: st.isCompleted ? TextDecoration.lineThrough : null,
                                            color: st.isCompleted
                                                ? theme.colorScheme.onSurfaceVariant
                                                : theme.colorScheme.onSurface,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                )),
                          ],
                        ],
                      ),
                    ),

                    // Next up preview
                    if (nextItem != null) ...[
                      const SizedBox(height: 14),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: theme.colorScheme.outline.withValues(alpha: 0.2)),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.skip_next_rounded, size: 18, color: theme.colorScheme.onSurfaceVariant),
                            const SizedBox(width: 8),
                            Text(
                              tr('Next: '),
                              style: AppTypography.labelSmall.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Expanded(
                              child: Text(
                                nextItem.title,
                                style: AppTypography.labelMedium.copyWith(
                                  color: theme.colorScheme.onSurface,
                                  fontWeight: FontWeight.w600,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),

            // Bottom Action Controls
            Container(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 10,
                    offset: const Offset(0, -4),
                  ),
                ],
              ),
              child: Row(
                children: [
                  OutlinedButton(
                    onPressed: _skipCurrentStep,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: Text(tr('Skip')),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: _completeCurrentStep,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.success,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      icon: const Icon(Icons.check_circle_rounded, color: Colors.white),
                      label: Text(
                        _currentIndex + 1 < widget.items.length ? tr('Complete & Next') : tr('Finish Routine'),
                        style: AppTypography.labelLarge.copyWith(color: Colors.white, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
    );
  }

  Widget _buildCelebrationScreen(ThemeData theme, bool isDark) {
    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF090D16) : const Color(0xFFF8FAFC),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Spacer(),
              Container(
                width: 100,
                height: 100,
                decoration: BoxDecoration(
                  color: AppColors.success.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: const Center(
                  child: Icon(Icons.celebration_rounded, color: AppColors.success, size: 54),
                ),
              ).animate().scale(duration: 500.ms, curve: Curves.elasticOut),
              const SizedBox(height: 24),
              Text(
                _done == widget.items.length ? tr('Routine Completed!') : tr('Session Finished'),
                style: AppTypography.headingLarge.copyWith(
                  color: theme.colorScheme.onSurface,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                widget.routine.title,
                style: AppTypography.bodyMedium.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 28),
              // Session Stat card
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: theme.colorScheme.outline.withValues(alpha: 0.2)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    Column(
                      children: [
                        Text(tr('Steps Done'), style: AppTypography.labelSmall.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                        const SizedBox(height: 4),
                        Text('$_done/${widget.items.length}', style: AppTypography.headingMedium.copyWith(fontWeight: FontWeight.bold, color: AppColors.primary)),
                      ],
                    ),
                    Container(width: 1, height: 32, color: theme.colorScheme.outline.withValues(alpha: 0.2)),
                    Column(
                      children: [
                        Text(tr('Total Time'), style: AppTypography.labelSmall.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                        const SizedBox(height: 4),
                        Text(_formatTime(_spent.inSeconds), style: AppTypography.headingMedium.copyWith(fontWeight: FontWeight.bold, color: AppColors.success)),
                      ],
                    ),
                  ],
                ),
              ),
              const Spacer(),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(context),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: Text(tr('Done'), style: AppTypography.labelLarge.copyWith(color: Colors.white, fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
