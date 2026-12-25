import 'package:flutter/material.dart';

/// The colours of the app, light and dark. Read them with `context.me`.
///
/// One blue does all the pointing. Red is only for late, over and delete.
class MeColors extends ThemeExtension<MeColors> {
  const MeColors({
    required this.bg,
    required this.sheet,
    required this.fill,
    required this.ink,
    required this.mute,
    required this.line,
    required this.accent,
    required this.onAccent,
    required this.soft,
    required this.onSoft,
    required this.bar,
    required this.dot,
    required this.good,
    required this.bad,
  });

  final Color bg;
  final Color sheet;

  /// Tiles and text fields.
  final Color fill;
  final Color ink;
  final Color mute;

  /// Hairlines between rows.
  final Color line;
  final Color accent;
  final Color onAccent;

  /// A tint of the accent, with [onSoft] for the text on it.
  final Color soft;
  final Color onSoft;

  /// Bars and blocks that are not the chosen one.
  final Color bar;

  /// Empty day cells.
  final Color dot;
  final Color good;
  final Color bad;

  static const light = MeColors(
    bg: Color(0xFFFFFFFF),
    sheet: Color(0xFFFFFFFF),
    fill: Color(0xFFF4F5F7),
    ink: Color(0xFF14161B),
    mute: Color(0xFF646A76),
    line: Color(0xFFEBEDF0),
    accent: Color(0xFF1D63ED),
    onAccent: Color(0xFFFFFFFF),
    soft: Color(0xFFEAF1FE),
    onSoft: Color(0xFF1748AE),
    bar: Color(0xFFC9DAFB),
    dot: Color(0xFFDADDE3),
    good: Color(0xFF0F7A4B),
    bad: Color(0xFFC93636),
  );

  static const dark = MeColors(
    bg: Color(0xFF101216),
    sheet: Color(0xFF1B1E24),
    fill: Color(0xFF1F232A),
    ink: Color(0xFFF3F4F6),
    mute: Color(0xFF9BA1AD),
    line: Color(0xFF262A32),
    accent: Color(0xFF6C9DFF),
    onAccent: Color(0xFF0B1220),
    soft: Color(0xFF1B2740),
    onSoft: Color(0xFFA9C6FF),
    bar: Color(0xFF2C4270),
    dot: Color(0xFF363B45),
    good: Color(0xFF5CCB95),
    bad: Color(0xFFFF8585),
  );

  @override
  MeColors copyWith() => this;

  @override
  MeColors lerp(MeColors? other, double t) => other == null || t < .5 ? this : other;
}

extension MeColorsOf on BuildContext {
  MeColors get me => Theme.of(this).extension<MeColors>() ?? MeColors.light;
}

/// Colours people can give a habit.
abstract final class HabitColors {
  static const _byName = {
    'success': Color(0xFF0F9D63),
    'error': Color(0xFFD64545),
    'warning': Color(0xFFC98500),
    'purple': Color(0xFF7C5CE0),
    'teal': Color(0xFF0E9A95),
    'orange': Color(0xFFDD6B20),
    'pink': Color(0xFFD6428F),
  };

  /// Null for the default: the blue of the app.
  static Color? of(String name) => _byName[name];
}
