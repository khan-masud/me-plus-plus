import 'package:flutter/material.dart';

class AppTypography {
  AppTypography._();

  static const fontFamily = 'Inter';

  /// Inter has no Bangla letters.
  static const fontFallback = ['NotoSansBengali'];

  static const _base = TextStyle(fontFamily: fontFamily, fontFamilyFallback: fontFallback);

  static final displayLarge = _base.copyWith(fontSize: 32, fontWeight: FontWeight.w700, height: 1.2);
  static final displayMedium = _base.copyWith(fontSize: 28, fontWeight: FontWeight.w700, height: 1.2);
  static final headingLarge = _base.copyWith(fontSize: 24, fontWeight: FontWeight.w600, height: 1.3);
  static final headingMedium = _base.copyWith(fontSize: 20, fontWeight: FontWeight.w600, height: 1.3);
  static final headingSmall = _base.copyWith(fontSize: 18, fontWeight: FontWeight.w600, height: 1.3);
  static final bodyLarge = _base.copyWith(fontSize: 16, fontWeight: FontWeight.w400, height: 1.5);
  static final bodyMedium = _base.copyWith(fontSize: 14, fontWeight: FontWeight.w400, height: 1.5);
  static final bodySmall = _base.copyWith(fontSize: 12, fontWeight: FontWeight.w400, height: 1.5);
  static final labelLarge = _base.copyWith(fontSize: 14, fontWeight: FontWeight.w600, height: 1.4);
  static final labelMedium = _base.copyWith(fontSize: 12, fontWeight: FontWeight.w600, height: 1.4);
  static final labelSmall = _base.copyWith(fontSize: 11, fontWeight: FontWeight.w500, height: 1.4, letterSpacing: 0.2);

  // Notes mix English and Bangla, so Bangla shapes come first.
  static const _note = TextStyle(fontFamily: 'NotoSansBengali', fontFamilyFallback: [fontFamily]);
  static final noteTitle = _note.copyWith(fontSize: 22, fontWeight: FontWeight.w600, height: 1.4);
  static final noteContent = _note.copyWith(fontSize: 16, fontWeight: FontWeight.w400, height: 1.6);
}
