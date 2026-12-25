import 'package:flutter/material.dart';

import '../../../core/l10n/tr.dart';

/// How a day felt. The number is what the database stores.
enum Mood {
  awful(1, 'Awful', Icons.sentiment_very_dissatisfied_rounded, Color(0xFFDC2626)),
  bad(2, 'Bad', Icons.sentiment_dissatisfied_rounded, Color(0xFFEA580C)),
  okay(3, 'Okay', Icons.sentiment_neutral_rounded, Color(0xFFB45309)),
  good(4, 'Good', Icons.sentiment_satisfied_rounded, Color(0xFF0D9488)),
  great(5, 'Great', Icons.sentiment_very_satisfied_rounded, Color(0xFF16A34A));

  const Mood(this.value, this._label, this.icon, this.color);

  final int value;
  final String _label;
  final IconData icon;
  final Color color;

  String get label => tr(_label);

  static Mood? of(int? value) => Mood.values.where((m) => m.value == value).firstOrNull;
}

/// Tapping the chosen mood again takes it back.
class MoodPicker extends StatelessWidget {
  const MoodPicker({super.key, required this.mood, required this.onChanged});

  final Mood? mood;
  final ValueChanged<Mood?> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        for (final m in Mood.values)
          Semantics(
            selected: m == mood,
            child: IconButton(
              tooltip: m.label,
              visualDensity: VisualDensity.compact,
              isSelected: m == mood,
              style: IconButton.styleFrom(
                foregroundColor: m == mood ? m.color : scheme.onSurfaceVariant,
                backgroundColor: m == mood ? m.color.withValues(alpha: 0.15) : null,
              ),
              icon: Icon(m.icon, size: 26),
              onPressed: () => onChanged(m == mood ? null : m),
            ),
          ),
      ],
    );
  }
}
