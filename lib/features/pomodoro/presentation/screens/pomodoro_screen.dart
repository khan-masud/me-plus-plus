import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'dart:math' as math;
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimensions.dart';
import '../../../../core/theme/app_typography.dart';
import '../../data/focus_timer.dart';
import '../../../../core/l10n/tr.dart';

extension on FocusPhase {
  Color get color => switch (this) {
        FocusPhase.focus => AppColors.error,
        FocusPhase.shortBreak => AppColors.success,
        FocusPhase.longBreak => AppColors.info,
      };

  IconData get icon => switch (this) {
        FocusPhase.focus => Icons.local_fire_department_rounded,
        FocusPhase.shortBreak => Icons.coffee_rounded,
        FocusPhase.longBreak => Icons.self_improvement_rounded,
      };
}

/// Opens the focus timer for a task or a routine step.
Future<void> openFocusTimer(BuildContext context, FocusTarget target) => Navigator.of(context)
    .push(MaterialPageRoute<void>(builder: (_) => PomodoroScreen(target: target)));

class PomodoroScreen extends ConsumerStatefulWidget {
  const PomodoroScreen({super.key, this.target});

  final FocusTarget? target;

  @override
  ConsumerState<PomodoroScreen> createState() => _PomodoroScreenState();
}

class _PomodoroScreenState extends ConsumerState<PomodoroScreen> {
  Timer? _ticker;

  FocusTimer get _timer => ref.read(focusTimerProvider.notifier);

  @override
  void initState() {
    super.initState();
    if (widget.target != null) WidgetsBinding.instance.addPostFrameCallback((_) => _switchTarget());
  }

  /// A timer that is running for something else is only replaced on request.
  Future<void> _switchTarget() async {
    final target = widget.target!;
    final current = await ref.read(focusTimerProvider.future);
    if (!mounted || current.target == target) return;
    if (current.isRunning) {
      final replace = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(tr('A timer is running')),
          content: Text(tr('Stop it and focus on "{0}" instead? The time so far is saved.', [target.title])),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Keep it running'))),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Switch'))),
          ],
        ),
      );
      if (replace != true) return;
    }
    await _timer.setTarget(target);
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  void _tickWhile(bool running) {
    if (!running) {
      _ticker?.cancel();
      _ticker = null;
    } else {
      _ticker ??= Timer.periodic(const Duration(milliseconds: 500), (_) => setState(() {}));
    }
  }

  void _showFinished(FocusPhase finished, FocusPhase next) {
    HapticFeedback.heavyImpact();
    _timer.acknowledge();
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: Icon(next.icon, color: next.color),
        title: Text(finished == FocusPhase.focus ? tr('Session complete') : tr('Break is over')),
        content: Text(switch (next) {
          FocusPhase.focus => tr('Ready to focus again?'),
          FocusPhase.shortBreak => tr('Take a short break.'),
          FocusPhase.longBreak => tr('Great work! You have earned a long break.'),
        }),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Later'))),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              _timer.start();
            },
            child: Text(tr('Start {0}', [next.label])),
          ),
        ],
      ),
    );
  }

  String _formatTime(Duration left) {
    // Rounded up, so a fresh timer shows its full length.
    final seconds = (left.inMilliseconds / 1000).ceil();
    return '${'${seconds ~/ 60}'.padLeft(2, '0')}:${'${seconds % 60}'.padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final timer = ref.watch(focusTimerProvider).valueOrNull ?? const FocusTimerState();
    _tickWhile(timer.isRunning);
    if (timer.finished != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final now = ref.read(focusTimerProvider).valueOrNull;
        if (mounted && now?.finished != null) _showFinished(now!.finished!, now.phase);
      });
    }
    final phaseColor = timer.phase.color;
    final remaining = timer.remaining(ref.read(clockProvider)());
    final roundDone = timer.sessions % FocusTimerState.sessionsBeforeLongBreak;

    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Pomodoro')),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.tune_rounded),
            tooltip: tr('Timer settings'),
            onPressed: () => _showSettings(timer.minutes),
          ),
        ],
      ),
      body: Column(
        children: [
          const Spacer(),

          // Phase indicator
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            decoration: BoxDecoration(
              color: phaseColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(timer.phase.icon, size: 18, color: phaseColor),
                const SizedBox(width: 8),
                Text(timer.phase.label, style: AppTypography.labelLarge.copyWith(color: phaseColor)),
              ],
            ),
          ),
          if (timer.target != null) ...[
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: InputChip(
                label: Text(timer.target!.title, overflow: TextOverflow.ellipsis),
                onDeleted: () => _timer.setTarget(null),
                deleteButtonTooltipMessage: tr('Stop focusing on this'),
              ),
            ),
          ],
          const SizedBox(height: 24),

          // Circular timer
          SizedBox(
            width: 260,
            height: 260,
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Background ring
                CustomPaint(
                  size: const Size(260, 260),
                  painter: _RingPainter(
                    progress: 1 - remaining.inMilliseconds / timer.total.inMilliseconds,
                    color: phaseColor,
                    bgColor: theme.colorScheme.outline.withValues(alpha: 0.3),
                  ),
                ),
                // Timer text
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _formatTime(remaining),
                      style: AppTypography.displayLarge.copyWith(
                        color: theme.colorScheme.onSurface,
                        fontSize: 52,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      tr('Session {0}', [timer.sessions + 1]),
                      style: AppTypography.labelMedium.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 40),

          // Controls
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Reset
              _PomodoroButton(
                icon: Icons.refresh_rounded,
                label: tr('Reset'),
                color: theme.colorScheme.onSurfaceVariant,
                bgColor: theme.colorScheme.surface,
                borderColor: theme.colorScheme.outline,
                onTap: _timer.reset,
              ),
              const SizedBox(width: 20),
              // Play/Pause
              _PomodoroButton(
                icon: timer.isRunning ? Icons.pause_rounded : Icons.play_arrow_rounded,
                label: timer.isRunning ? tr('Pause') : tr('Start'),
                color: Colors.white,
                bgColor: phaseColor,
                onTap: timer.isRunning ? _timer.pause : _timer.start,
                large: true,
              ),
              const SizedBox(width: 20),
              // Skip
              _PomodoroButton(
                icon: Icons.skip_next_rounded,
                label: tr('Skip'),
                color: theme.colorScheme.onSurfaceVariant,
                bgColor: theme.colorScheme.surface,
                borderColor: theme.colorScheme.outline,
                onTap: _timer.skip,
              ),
            ],
          ),

          const Spacer(),

          // Session indicators
          Padding(
            padding: const EdgeInsets.only(bottom: 32),
            child: Column(
              children: [
                Text(
                  tr('{0} sessions completed', [timer.sessions]),
                  style: AppTypography.labelMedium.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(FocusTimerState.sessionsBeforeLongBreak, (i) {
                    final isCompleted = i < roundDone;
                    final isCurrent = i == roundDone && timer.phase == FocusPhase.focus;
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: AnimatedContainer(
                        duration: 300.ms,
                        width: isCurrent ? 28 : 12,
                        height: 12,
                        decoration: BoxDecoration(
                          color: isCompleted ? AppColors.error : isCurrent ? phaseColor.withValues(alpha: 0.5) : theme.colorScheme.outline,
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                    );
                  }),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showSettings(Map<FocusPhase, int> minutes) {
    int tempFocus = minutes[FocusPhase.focus]!;
    int tempShort = minutes[FocusPhase.shortBreak]!;
    int tempLong = minutes[FocusPhase.longBreak]!;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final theme = Theme.of(ctx);
          return Container(
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            ),
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: theme.colorScheme.outline, borderRadius: BorderRadius.circular(2)))),
                const SizedBox(height: 20),
                Text(tr('Timer Settings'), style: AppTypography.headingMedium.copyWith(color: theme.colorScheme.onSurface)),
                const SizedBox(height: 20),
                _DurationSlider(
                  label: tr('Focus Duration'),
                  value: tempFocus,
                  min: 5,
                  max: 60,
                  color: AppColors.error,
                  onChanged: (v) => setSheetState(() => tempFocus = v),
                ),
                _DurationSlider(
                  label: tr('Short Break'),
                  value: tempShort,
                  min: 1,
                  max: 15,
                  color: AppColors.success,
                  onChanged: (v) => setSheetState(() => tempShort = v),
                ),
                _DurationSlider(
                  label: tr('Long Break'),
                  value: tempLong,
                  min: 5,
                  max: 30,
                  color: AppColors.info,
                  onChanged: (v) => setSheetState(() => tempLong = v),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () {
                      _timer.setMinutes({
                        FocusPhase.focus: tempFocus,
                        FocusPhase.shortBreak: tempShort,
                        FocusPhase.longBreak: tempLong,
                      });
                      Navigator.pop(ctx);
                    },
                    child: Text(tr('Save'), style: AppTypography.labelLarge.copyWith(color: Colors.white)),
                  ),
                ),
                const SizedBox(height: 8),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _PomodoroButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final Color bgColor;
  final Color? borderColor;
  final VoidCallback onTap;
  final bool large;

  const _PomodoroButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.bgColor,
    this.borderColor,
    required this.onTap,
    this.large = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final size = large ? 68.0 : 52.0;

    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: bgColor,
              border: borderColor != null ? Border.all(color: borderColor!) : null,
              boxShadow: large ? [
                BoxShadow(color: bgColor.withValues(alpha: 0.3), blurRadius: 12, offset: const Offset(0, 4)),
              ] : null,
            ),
            child: Icon(icon, size: large ? 32 : 24, color: color),
          ),
          const SizedBox(height: 6),
          Text(label, style: AppTypography.labelSmall.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        ],
      ),
    );
  }
}

class _DurationSlider extends StatelessWidget {
  final String label;
  final int value;
  final int min;
  final int max;
  final Color color;
  final ValueChanged<int> onChanged;

  const _DurationSlider({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.color,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(label, style: AppTypography.labelLarge.copyWith(color: theme.colorScheme.onSurface)),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
                ),
                child: Text('${value}m', style: AppTypography.labelMedium.copyWith(color: color)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          SliderTheme(
            data: SliderThemeData(
              activeTrackColor: color,
              inactiveTrackColor: color.withValues(alpha: 0.15),
              thumbColor: color,
              overlayColor: color.withValues(alpha: 0.1),
            ),
            child: Slider(
              value: value.toDouble(),
              min: min.toDouble(),
              max: max.toDouble(),
              divisions: max - min,
              onChanged: (v) => onChanged(v.round()),
            ),
          ),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double progress;
  final Color color;
  final Color bgColor;

  _RingPainter({required this.progress, required this.color, required this.bgColor});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 8;
    const strokeWidth = 8.0;

    // Background ring
    final bgPaint = Paint()
      ..color = bgColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(center, radius, bgPaint);

    // Progress arc
    final progressPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * progress,
      false,
      progressPaint,
    );
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) =>
      progress != oldDelegate.progress || color != oldDelegate.color;
}
