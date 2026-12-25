import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/l10n/tr.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../data/day_plan.dart';

/// Today from 6 am to midnight, with a block for everything that has a time.
class DayLine extends StatelessWidget {
  const DayLine({super.key, required this.items, required this.now, required this.selected, required this.onPick});

  final List<PlanItem> items;
  final DateTime now;

  /// [PlanItem.key] of the one that is up next.
  final String? selected;
  final ValueChanged<PlanItem> onPick;

  static double _at(DateTime time) => ((time.hour + time.minute / 60 - 6) / 18).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    final me = context.me;
    final small = AppTypography.bodySmall.copyWith(color: me.mute);
    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth;
        final nowX = width * _at(now);
        Widget block(PlanItem item) {
          final on = item.key == selected;
          final from = _at(item.start!);
          final wide = item.end == null ? 0.0 : (_at(item.end!) - from) * width;
          final w = math.max(40.0, wide);
          return Positioned(
            left: math.min(from * width, width - w),
            width: w,
            top: 0,
            bottom: 0,
            child: Semantics(
              button: !item.done,
              selected: on,
              label: '${item.title}, ${DateFormat.jm().format(item.start!)}${item.done ? ', ${tr('Done')}' : ''}',
              excludeSemantics: true,
              onTap: item.done ? null : () => onPick(item),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: item.done ? null : () => onPick(item),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 1.5, vertical: 7),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    decoration: BoxDecoration(
                      color: on ? me.accent : (item.done ? me.bg : me.bar),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Icon(
                      item.done
                          ? Icons.check_rounded
                          : (item.todo != null ? Icons.circle_outlined : Icons.repeat_rounded),
                      size: 16,
                      color: on ? me.onAccent : (item.done ? me.mute : me.onSoft),
                    ),
                  ),
                ),
              ),
            ),
          );
        }

        Widget mark(String text, double x, TextStyle style) => Positioned(
              left: x,
              child: FractionalTranslation(translation: const Offset(-.5, 0), child: Text(text, style: style)),
            );
        final beforeNow = nowX / width;
        return Column(
          children: [
            SizedBox(
              height: 46,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: ColoredBox(
                  color: me.fill,
                  child: Stack(
                    children: [
                      Positioned(left: 0, top: 0, bottom: 0, width: nowX, child: ColoredBox(color: me.line)),
                      for (final item in items)
                        if (item.key != selected) block(item),
                      for (final item in items)
                        if (item.key == selected) block(item),
                      Positioned(
                        left: (nowX - 1).clamp(0, width - 2),
                        top: 0,
                        bottom: 0,
                        width: 2,
                        child: IgnorePointer(child: ColoredBox(color: me.bad)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
            ExcludeSemantics(
              child: MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.2,
                child: SizedBox(
                  height: 22,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      if (beforeNow > .2) Positioned(left: 0, child: Text(tr('6 am'), style: small)),
                      if ((beforeNow - 2 / 3).abs() > .14) mark(tr('6 pm'), width * 2 / 3, small),
                      if (beforeNow < .8) Positioned(right: 0, child: Text(tr('12 am'), style: small)),
                      mark(
                        tr('Now'),
                        nowX.clamp(16, width - 16),
                        small.copyWith(color: me.bad, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
