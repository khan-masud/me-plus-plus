import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimensions.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../pomodoro/data/focus_timer.dart' show clockProvider;
import '../../data/stopwatch_provider.dart';
import '../../../../core/l10n/tr.dart';

class StopwatchScreen extends ConsumerStatefulWidget {
  const StopwatchScreen({super.key});

  @override
  ConsumerState<StopwatchScreen> createState() => _StopwatchScreenState();
}

class _StopwatchScreenState extends ConsumerState<StopwatchScreen> {
  Timer? _ticker;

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
      _ticker ??= Timer.periodic(const Duration(milliseconds: 50), (_) => setState(() {}));
    }
  }

  String _formatDuration(Duration d) {
    final minutes = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    final millis = (d.inMilliseconds.remainder(1000) ~/ 10).toString().padLeft(2, '0');
    if (d.inHours > 0) {
      final hours = d.inHours.toString().padLeft(2, '0');
      return '$hours:$minutes:$seconds.$millis';
    }
    return '$minutes:$seconds.$millis';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final watch = ref.watch(stopwatchProvider).valueOrNull ?? const StopwatchState();
    final notifier = ref.read(stopwatchProvider.notifier);
    _tickWhile(watch.isRunning);
    final displayed = watch.elapsed(ref.read(clockProvider)());
    final laps = watch.laps;

    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Stopwatch')),
        centerTitle: true,
      ),
      body: Column(
        children: [
          const Spacer(flex: 1),

          // Timer display
          Container(
            width: 260,
            height: 260,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  (watch.isRunning ? AppColors.success : AppColors.primary).withValues(alpha: 0.08),
                  (watch.isRunning ? AppColors.success : AppColors.primary).withValues(alpha: 0.02),
                ],
              ),
              border: Border.all(
                color: (watch.isRunning ? AppColors.success : AppColors.primary).withValues(alpha: 0.3),
                width: 3,
              ),
            ),
            child: Center(
              child: Text(
                _formatDuration(displayed),
                style: AppTypography.displayLarge.copyWith(
                  color: theme.colorScheme.onSurface,
                  fontSize: displayed.inHours > 0 ? 32 : 38,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 2,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ).animate().fadeIn(duration: 400.ms),

          const SizedBox(height: 40),

          // Controls
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Reset / Lap
              _ControlButton(
                icon: watch.isRunning ? Icons.flag_rounded : Icons.refresh_rounded,
                label: watch.isRunning ? tr('Lap') : tr('Reset'),
                color: theme.colorScheme.onSurfaceVariant,
                bgColor: theme.colorScheme.surface,
                onTap: watch.isRunning
                    ? notifier.lap
                    : (displayed > Duration.zero ? notifier.reset : null),
                enabled: watch.isRunning || displayed > Duration.zero,
              ),
              const SizedBox(width: 24),
              // Start / Stop
              _ControlButton(
                icon: watch.isRunning ? Icons.pause_rounded : Icons.play_arrow_rounded,
                label: watch.isRunning ? tr('Stop') : tr('Start'),
                color: Colors.white,
                bgColor: watch.isRunning ? AppColors.error : AppColors.success,
                onTap: watch.isRunning ? notifier.stop : notifier.start,
                large: true,
              ),
            ],
          ),

          const Spacer(flex: 1),

          // Laps list
          if (laps.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Text(tr('Laps'), style: AppTypography.headingSmall.copyWith(color: theme.colorScheme.onSurface)),
                  const Spacer(),
                  Text(tr('{0} laps', [laps.length]), style: AppTypography.labelMedium.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              flex: 2,
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                physics: const BouncingScrollPhysics(),
                itemCount: laps.length,
                itemBuilder: (context, i) {
                  final lapDuration = i == laps.length - 1
                      ? laps[i]
                      : laps[i] - laps[i + 1];

                  // Find best/worst
                  Duration? bestLap;
                  Duration? worstLap;
                  if (laps.length > 2) {
                    final diffs = <Duration>[];
                    for (int j = 0; j < laps.length; j++) {
                      diffs.add(j == laps.length - 1 ? laps[j] : laps[j] - laps[j + 1]);
                    }
                    diffs.sort();
                    bestLap = diffs.first;
                    worstLap = diffs.last;
                  }

                  final isBest = bestLap != null && lapDuration == bestLap;
                  final isWorst = worstLap != null && lapDuration == worstLap;

                  return AppCard(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    child: Row(
                      children: [
                        Container(
                          width: 32, height: 32,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: (isBest ? AppColors.success : isWorst ? AppColors.error : AppColors.primary)
                                .withValues(alpha: 0.1),
                          ),
                          child: Center(
                            child: Text(
                              '${laps.length - i}',
                              style: AppTypography.labelMedium.copyWith(
                                color: isBest ? AppColors.success : isWorst ? AppColors.error : AppColors.primary,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _formatDuration(lapDuration),
                                style: AppTypography.labelLarge.copyWith(
                                  color: isBest ? AppColors.success : isWorst ? AppColors.error : theme.colorScheme.onSurface,
                                ),
                              ),
                              Text(
                                tr('Total: {0}', [_formatDuration(laps[i])]),
                                style: AppTypography.labelSmall.copyWith(color: theme.colorScheme.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                        if (isBest)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppColors.success.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
                            ),
                            child: Text(tr('Fastest'), style: AppTypography.labelSmall.copyWith(color: AppColors.success)),
                          ),
                        if (isWorst)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppColors.error.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
                            ),
                            child: Text(tr('Slowest'), style: AppTypography.labelSmall.copyWith(color: AppColors.error)),
                          ),
                      ],
                    ),
                  ).animate().fadeIn(delay: (50 * i).ms, duration: 200.ms);
                },
              ),
            ),
          ] else
            const Spacer(flex: 2),

          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

class _ControlButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final Color bgColor;
  final VoidCallback? onTap;
  final bool large;
  final bool enabled;

  const _ControlButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.bgColor,
    this.onTap,
    this.large = false,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final size = large ? 68.0 : 52.0;

    return Opacity(
      opacity: enabled ? 1.0 : 0.3,
      child: GestureDetector(
        onTap: enabled ? onTap : null,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: bgColor,
                border: large ? null : Border.all(color: theme.colorScheme.outline),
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
      ),
    );
  }
}
