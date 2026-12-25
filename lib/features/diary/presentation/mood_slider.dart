import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/mood.dart';
import '../../../core/l10n/tr.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/me_widgets.dart';

/// A face that changes while the slider is dragged.
class MoodSlider extends StatefulWidget {
  const MoodSlider({super.key, required this.mood, required this.onChanged});

  final Mood? mood;
  final ValueChanged<Mood> onChanged;

  @override
  State<MoodSlider> createState() => _MoodSliderState();
}

class _MoodSliderState extends State<MoodSlider> {
  late double _at = (widget.mood ?? Mood.okay).value.toDouble();
  bool _touched = false;

  @override
  void didUpdateWidget(MoodSlider old) {
    super.didUpdateWidget(old);
    if (old.mood != widget.mood) _at = (widget.mood ?? Mood.okay).value.toDouble();
  }

  @override
  Widget build(BuildContext context) {
    final me = context.me;
    final known = widget.mood != null || _touched;
    final mood = Mood.of(_at.round())!;
    return Row(
      children: [
        ExcludeSemantics(
          child: _face(context, _at, size: 60, known: known),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 4),
                child: SectionHead(
                  tr('How was today?'),
                  trailing: known
                      ? Text(mood.label, style: AppTypography.bodyMedium.copyWith(color: me.mute))
                      : null,
                ),
              ),
              SliderTheme(
                data: SliderThemeData(
                  trackHeight: 8,
                  activeTrackColor: known ? me.accent : me.bar,
                  inactiveTrackColor: me.fill,
                  thumbColor: known ? me.accent : me.mute,
                  overlayColor: me.accent.withValues(alpha: .12),
                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 12, elevation: 0, pressedElevation: 0),
                  overlayShape: const RoundSliderOverlayShape(overlayRadius: 20),
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
                ),
                child: Slider(
                  value: _at,
                  min: 1,
                  max: 5,
                  semanticFormatterCallback: (v) => Mood.of(v.round())!.label,
                  onChanged: (v) {
                    if (v.round() != _at.round()) HapticFeedback.selectionClick();
                    setState(() {
                      _at = v;
                      _touched = true;
                    });
                  },
                  onChangeEnd: (v) {
                    setState(() => _at = v.roundToDouble());
                    widget.onChanged(Mood.of(v.round())!);
                  },
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

Widget _face(BuildContext context, double at, {required double size, bool known = true}) => CustomPaint(
      size: Size.square(size),
      painter: _Face(
        at,
        fill: known ? context.me.soft : context.me.fill,
        line: known ? context.me.onSoft : context.me.mute,
      ),
    );

/// The small face of a mood.
class MoodFace extends StatelessWidget {
  const MoodFace(this.mood, {super.key, this.size = 28});

  final Mood mood;
  final double size;

  @override
  Widget build(BuildContext context) =>
      Semantics(label: mood.label, child: _face(context, mood.value.toDouble(), size: size));
}

/// Tapping the chosen mood again takes it back.
class MoodPicker extends StatelessWidget {
  const MoodPicker({super.key, required this.mood, required this.onChanged});

  final Mood? mood;
  final ValueChanged<Mood?> onChanged;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final m in Mood.values)
            Semantics(
              button: true,
              selected: m == mood,
              label: m.label,
              excludeSemantics: true,
              onTap: () => onChanged(m == mood ? null : m),
              child: Tooltip(
                message: m.label,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(m == mood ? null : m),
                  child: SizedBox.square(
                    dimension: 44,
                    child: Center(child: _face(context, m.value.toDouble(), size: m == mood ? 38 : 30, known: m == mood)),
                  ),
                ),
              ),
            ),
        ],
      );
}

class _Face extends CustomPainter {
  const _Face(this.mood, {required this.fill, required this.line});

  final double mood;
  final Color fill;
  final Color line;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    canvas.drawCircle(const Offset(12, 12), 11, Paint()..color = fill);
    final pen = Paint()
      ..color = line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    canvas
      ..drawLine(const Offset(8.6, 9.2), const Offset(8.6, 10.2), pen)
      ..drawLine(const Offset(15.4, 9.2), const Offset(15.4, 10.2), pen);
    final m = mood - 1;
    canvas.drawPath(
      Path()
        ..moveTo(7.8, 16.6 - m * .75)
        ..relativeQuadraticBezierTo(4.2, (m - 1.9) * 2.6, 8.4, 0),
      pen,
    );
  }

  @override
  bool shouldRepaint(_Face old) => old.mood != mood || old.fill != fill || old.line != line;
}
