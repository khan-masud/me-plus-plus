import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/tr.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';

/// Space between the screen edge and what is on it.
const pagePadding = 20.0;

/// The title of a main screen, with round buttons on the right.
class PageTitle extends StatelessWidget {
  const PageTitle(this.title, {super.key, this.subtitle, this.actions = const []});

  final String title;
  final Widget? subtitle;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(title, style: AppTypography.displayMedium.copyWith(color: context.me.ink)),
                ),
                if (subtitle != null) subtitle!,
              ],
            ),
          ),
          for (final action in actions) Padding(padding: const EdgeInsets.only(left: 8), child: action),
        ],
      );
}

class RoundButton extends StatelessWidget {
  const RoundButton({super.key, required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => IconButton(
        icon: Icon(icon, size: 22),
        tooltip: label,
        onPressed: onTap,
        style: IconButton.styleFrom(
          backgroundColor: context.me.fill,
          foregroundColor: context.me.ink,
          fixedSize: const Size.square(44),
        ),
      );
}

/// A section heading, with one link on the right when there is more to see.
class SectionHead extends StatelessWidget {
  const SectionHead(this.title, {super.key, this.action, this.onAction, this.trailing, this.color});

  final String title;
  final String? action;
  final VoidCallback? onAction;
  final Widget? trailing;
  final Color? color;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 40),
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(title, style: AppTypography.headingSmall.copyWith(color: color ?? context.me.ink)),
              ),
            ),
            if (trailing != null) trailing!,
            if (action != null)
              Semantics(
                label: '$title, $action',
                button: true,
                excludeSemantics: true,
                onTap: onAction,
                child: TextButton(
                  onPressed: onAction,
                  style: TextButton.styleFrom(
                    foregroundColor: context.me.mute,
                    padding: const EdgeInsets.only(left: 12),
                    minimumSize: const Size(44, 40),
                    alignment: Alignment.centerRight,
                  ),
                  child: Text(action!),
                ),
              ),
          ],
        ),
      );
}

/// A flat rounded box that can be tapped.
class Tile extends StatelessWidget {
  const Tile({super.key, required this.child, this.onTap, this.color, this.padding = const EdgeInsets.all(14)});

  final Widget child;
  final VoidCallback? onTap;
  final Color? color;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(16);
    return Material(
      color: color ?? context.me.fill,
      borderRadius: radius,
      child: InkWell(onTap: onTap, borderRadius: radius, child: Padding(padding: padding, child: child)),
    );
  }
}

/// A row with a hairline under it.
class LineRow extends StatelessWidget {
  const LineRow({super.key, required this.child, this.onTap, this.last = false});

  final Widget child;
  final VoidCallback? onTap;
  final bool last;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 60),
          decoration: last ? null : BoxDecoration(border: Border(bottom: BorderSide(color: context.me.line))),
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: child,
        ),
      );
}

/// One small bar for every step, blue once it is done. More than five steps
/// share one longer bar.
class StepBars extends StatelessWidget {
  const StepBars({super.key, required this.done, required this.total, this.wide = false});

  final int done;
  final int total;

  /// Fills the width instead of the end of a row.
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final me = context.me;
    Widget bar(double? width, Color color) => Container(
          width: width,
          height: 5,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
        );
    if (wide) {
      return Row(
        children: [
          for (var i = 0; i < total; i++)
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(left: i == 0 ? 0 : 3),
                child: bar(null, i < done ? me.accent : me.bar),
              ),
            ),
        ],
      );
    }
    if (total > 5) {
      return Stack(children: [bar(56, me.bar), if (done > 0) bar(math.max(5, 56 * done / total), me.accent)]);
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < total; i++)
          Padding(padding: EdgeInsets.only(left: i == 0 ? 0 : 3), child: bar(12, i < done ? me.accent : me.bar)),
      ],
    );
  }
}

/// The bars of a row and the arrow that opens its steps.
class StepsToggle extends StatelessWidget {
  const StepsToggle({
    super.key,
    required this.name,
    required this.done,
    required this.total,
    required this.open,
    required this.onTap,
  });

  final String name;
  final int done;
  final int total;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        expanded: open,
        label: '$name, ${tr('{0} of {1} steps done', [done, total])}',
        excludeSemantics: true,
        onTap: onTap,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(11),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 11),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                StepBars(done: done, total: total),
                const SizedBox(width: 6),
                AnimatedRotation(
                  turns: open ? .5 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: Icon(Icons.keyboard_arrow_down_rounded, size: 22, color: context.me.mute),
                ),
              ],
            ),
          ),
        ),
      );
}

/// Has to be dragged to the end, so a pocket cannot finish a task.
class SlideToFinish extends StatefulWidget {
  const SlideToFinish({super.key, required this.label, required this.onDone});

  final String label;
  final VoidCallback onDone;

  @override
  State<SlideToFinish> createState() => _SlideToFinishState();
}

class _SlideToFinishState extends State<SlideToFinish> {
  static const _knob = 60.0;
  double _at = 0;
  bool _held = false;

  @override
  Widget build(BuildContext context) {
    final me = context.me;
    return Semantics(
      button: true,
      label: widget.label,
      excludeSemantics: true,
      onTap: widget.onDone,
      child: LayoutBuilder(
        builder: (context, box) {
          final way = box.maxWidth - _knob - 8;
          final done = _at > .88;
          return GestureDetector(
            onHorizontalDragStart: (_) => setState(() => _held = true),
            onHorizontalDragUpdate: (d) {
              final before = _at > .88;
              setState(() => _at = (_at + d.delta.dx / way).clamp(0.0, 1.0));
              if (!before && _at > .88) HapticFeedback.mediumImpact();
            },
            onHorizontalDragCancel: () => setState(() => _held = false),
            onHorizontalDragEnd: (_) {
              if (_at > .88) widget.onDone();
              setState(() {
                _held = false;
                _at = 0;
              });
            },
            child: Container(
              constraints: const BoxConstraints(minHeight: 52),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: .17),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: _knob + 8, vertical: 6),
                    child: Opacity(
                      opacity: (1 - _at * 2.2).clamp(0.0, 1.0),
                      child: Text(
                        widget.label,
                        textAlign: TextAlign.center,
                        style: AppTypography.labelLarge.copyWith(color: me.onAccent, fontWeight: FontWeight.w500),
                      ),
                    ),
                  ),
                  AnimatedPositioned(
                    duration: _held ? Duration.zero : const Duration(milliseconds: 250),
                    curve: Curves.easeOut,
                    left: 4 + way * _at,
                    top: 4,
                    bottom: 4,
                    width: _knob,
                    child: DecoratedBox(
                      decoration: BoxDecoration(color: me.onAccent, borderRadius: BorderRadius.circular(11)),
                      child: Icon(done ? Icons.check_rounded : Icons.chevron_right_rounded, color: me.accent, size: 26),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// A date with a ring round it that closes as the day gets done.
class RingDay extends StatelessWidget {
  const RingDay({super.key, required this.day, required this.part, required this.selected, required this.today});

  final int day;

  /// Null when nothing was planned.
  final double? part;
  final bool selected;
  final bool today;

  @override
  Widget build(BuildContext context) {
    final me = context.me;
    return SizedBox.square(
      dimension: 42,
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: part ?? 0),
        duration: const Duration(milliseconds: 350),
        builder: (context, value, child) => CustomPaint(
          painter: _Ring(value, track: part == null ? null : me.line, arc: me.accent),
          child: child,
        ),
        child: Container(
          margin: const EdgeInsets.all(5),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: selected ? me.accent : null, shape: BoxShape.circle),
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.2,
            child: Text(
              '$day',
              style: AppTypography.labelLarge.copyWith(
                color: selected ? me.onAccent : (today ? me.accent : me.ink),
                height: 1,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Ring extends CustomPainter {
  const _Ring(this.part, {required this.track, required this.arc});

  final double part;
  final Color? track;
  final Color arc;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    final rect = (Offset.zero & size).deflate(1.5);
    if (track != null) canvas.drawOval(rect, paint..color = track!);
    if (part > 0) canvas.drawArc(rect, -math.pi / 2, 2 * math.pi * part.clamp(0, 1), false, paint..color = arc);
  }

  @override
  bool shouldRepaint(_Ring old) => old.part != part || old.track != track || old.arc != arc;
}

/// Says what is missing and offers the way to change that.
class EmptyNote extends StatelessWidget {
  const EmptyNote({super.key, required this.title, this.text, this.action, this.onAction});

  final String title;
  final String? text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                textAlign: TextAlign.center,
                style: AppTypography.headingSmall.copyWith(color: context.me.ink),
              ),
              if (text != null) ...[
                const SizedBox(height: 6),
                Text(
                  text!,
                  textAlign: TextAlign.center,
                  style: AppTypography.bodyMedium.copyWith(color: context.me.mute),
                ),
              ],
              if (action != null) ...[
                const SizedBox(height: 18),
                FilledButton(onPressed: onAction, child: Text(action!)),
              ],
            ],
          ),
        ),
      );
}
