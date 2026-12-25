import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/me_widgets.dart';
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
    final me = context.me;
    final watch = ref.watch(stopwatchProvider).valueOrNull ?? const StopwatchState();
    final notifier = ref.read(stopwatchProvider.notifier);
    _tickWhile(watch.isRunning);
    final elapsed = watch.elapsed(ref.read(clockProvider)());
    final laps = watch.laps;
    final started = elapsed > Duration.zero;
    // Newest first; every entry is the time at which the lap ended.
    final times = [for (var i = 0; i < laps.length; i++) i == laps.length - 1 ? laps[i] : laps[i] - laps[i + 1]];
    final sorted = [...times]..sort();
    final mute = AppTypography.bodyMedium.copyWith(color: me.mute);
    const digits = [FontFeature.tabularFigures()];

    final dial = TickDial(
      part: started ? (elapsed.inMilliseconds % 60000) / 60000 : 0,
      size: laps.isEmpty ? 272 : 220,
      child: Text(
        _formatDuration(elapsed),
        style: AppTypography.displayLarge.copyWith(color: me.ink, fontFeatures: digits),
      ),
    );

    return Scaffold(
      appBar: AppBar(title: Text(tr('Stopwatch'))),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: laps.isEmpty
                  ? Center(child: SingleChildScrollView(child: dial))
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(pagePadding, 8, pagePadding, 12),
                      children: [
                        Center(child: dial),
                        const SizedBox(height: 16),
                        SectionHead(tr('Laps')),
                        for (final (i, time) in times.indexed)
                          LineRow(
                            child: Row(
                              children: [
                                SizedBox(width: 34, child: Text('${laps.length - i}', style: mute)),
                                Expanded(
                                  child: Text(
                                    _formatDuration(time),
                                    style: AppTypography.labelLarge.copyWith(color: me.ink, fontFeatures: digits),
                                  ),
                                ),
                                if (laps.length > 2 && time == sorted.first)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 12),
                                    child: Text(tr('Fastest'), style: mute.copyWith(color: me.accent)),
                                  )
                                else if (laps.length > 2 && time == sorted.last)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 12),
                                    child: Text(tr('Slowest'), style: mute),
                                  ),
                                Text(_formatDuration(laps[i]), style: mute.copyWith(fontFeatures: digits)),
                              ],
                            ),
                          ),
                      ],
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(pagePadding, 8, pagePadding, 20),
              child: TimerButtons(
                main: watch.isRunning ? tr('Stop') : tr('Start'),
                onMain: watch.isRunning ? notifier.stop : notifier.start,
                quiet: watch.isRunning,
                left: (
                  icon: Icons.replay_rounded,
                  label: tr('Reset'),
                  onTap: started && !watch.isRunning ? notifier.reset : null,
                ),
                right: (icon: Icons.flag_outlined, label: tr('Lap'), onTap: watch.isRunning ? notifier.lap : null),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
