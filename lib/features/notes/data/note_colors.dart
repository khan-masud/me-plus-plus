import 'package:flutter/material.dart';

const _light = [
  Colors.transparent, // the default
  Color(0xFFF28B82), Color(0xFFFBBC04), Color(0xFFFFF475), Color(0xFFCCFF90),
  Color(0xFFA7FFEB), Color(0xFFCBF0F8), Color(0xFFAECBFA), Color(0xFFD7AEFB),
  Color(0xFFFDCFE8), Color(0xFFE6C9A8), Color(0xFFE8EAED),
];

const _dark = [
  Colors.transparent,
  Color(0xFF5C2B29), Color(0xFF614A19), Color(0xFF635D19), Color(0xFF345920),
  Color(0xFF16504B), Color(0xFF2D555E), Color(0xFF1E3A5F), Color(0xFF42275E),
  Color(0xFF5B2245), Color(0xFF442F19), Color(0xFF3C3F43),
];

/// The colours a note can have, by the number the database stores.
List<Color> noteColors(BuildContext context) => Theme.of(context).brightness == Brightness.dark ? _dark : _light;

/// Null for a note without a colour.
Color? noteColor(BuildContext context, int index) {
  final colors = noteColors(context);
  return index <= 0 || index >= colors.length ? null : colors[index];
}
