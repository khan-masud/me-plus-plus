import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/form_sheet.dart';
import '../../../../core/widgets/me_widgets.dart';
import '../../data/focus_timer.dart';
import '../../../../core/l10n/tr.dart';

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
    final me = context.me;
    final timer = ref.watch(focusTimerProvider).valueOrNull ?? const FocusTimerState();
    _tickWhile(timer.isRunning);
    if (timer.finished != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final now = ref.read(focusTimerProvider).valueOrNull;
        if (mounted && now?.finished != null) _showFinished(now!.finished!, now.phase);
      });
    }
    final remaining = timer.remaining(ref.read(clockProvider)());
    // After the fourth session the bars stay full until the long break is over.
    final done = timer.phase == FocusPhase.longBreak
        ? FocusTimerState.sessionsBeforeLongBreak
        : timer.sessions % FocusTimerState.sessionsBeforeLongBreak;

    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Pomodoro')),
        actions: [
          IconButton(
            icon: const Icon(Icons.tune_rounded),
            tooltip: tr('Timer settings'),
            onPressed: () => showFormSheet<void>(context, _SettingsSheet(timer.minutes)),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: pagePadding, vertical: 12),
                  child: Column(
                    children: [
                      Text(timer.phase.label, style: AppTypography.headingMedium.copyWith(color: me.ink)),
                      if (timer.target != null) ...[
                        const SizedBox(height: 8),
                        InputChip(
                          label: Text(timer.target!.title, overflow: TextOverflow.ellipsis),
                          onDeleted: () => _timer.setTarget(null),
                          deleteButtonTooltipMessage: tr('Stop focusing on this'),
                        ),
                      ],
                      const SizedBox(height: 20),
                      TickDial(
                        part: remaining.inMilliseconds / timer.total.inMilliseconds,
                        // One tick for a minute; short breaks would leave too few.
                        ticks: timer.total.inMinutes < 20 ? 60 : timer.total.inMinutes,
                        child: Text(
                          _formatTime(remaining),
                          style: AppTypography.displayLarge.copyWith(
                            color: me.ink,
                            fontSize: 60,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      const SizedBox(height: 28),
                      SizedBox(
                        width: 200,
                        child: StepBars(done: done, total: FocusTimerState.sessionsBeforeLongBreak, wide: true),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        tr('{0} sessions completed', [timer.sessions]),
                        textAlign: TextAlign.center,
                        style: AppTypography.bodyMedium.copyWith(color: me.mute),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(pagePadding, 8, pagePadding, 20),
              child: TimerButtons(
                main: timer.isRunning ? tr('Pause') : tr('Start'),
                onMain: timer.isRunning ? _timer.pause : _timer.start,
                quiet: timer.isRunning,
                left: (icon: Icons.replay_rounded, label: tr('Reset'), onTap: _timer.reset),
                right: (icon: Icons.skip_next_rounded, label: tr('Skip'), onTap: _timer.skip),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsSheet extends ConsumerStatefulWidget {
  const _SettingsSheet(this.minutes);

  final Map<FocusPhase, int> minutes;

  @override
  ConsumerState<_SettingsSheet> createState() => _SettingsSheetState();
}

class _SettingsSheetState extends ConsumerState<_SettingsSheet> {
  late final _minutes = {...widget.minutes};

  @override
  Widget build(BuildContext context) {
    final me = context.me;
    return FormSheet(
      title: tr('Timer settings'),
      children: [
        for (final (phase, min, max) in const [
          (FocusPhase.focus, 5, 60),
          (FocusPhase.shortBreak, 1, 15),
          (FocusPhase.longBreak, 5, 30),
        ]) ...[
          SheetLabel(
            phase.label,
            trailing: Text(
              tr('{0} min', [_minutes[phase]]),
              style: AppTypography.labelLarge.copyWith(color: me.ink),
            ),
          ),
          Slider(
            value: _minutes[phase]!.clamp(min, max).toDouble(),
            min: min.toDouble(),
            max: max.toDouble(),
            divisions: max - min,
            semanticFormatterCallback: (v) => '${phase.label}, ${tr('{0} min', [v.round()])}',
            onChanged: (v) => setState(() => _minutes[phase] = v.round()),
          ),
        ],
        const SizedBox(height: 20),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: () {
              ref.read(focusTimerProvider.notifier).setMinutes(_minutes);
              Navigator.pop(context);
            },
            child: Text(tr('Save')),
          ),
        ),
      ],
    );
  }
}
