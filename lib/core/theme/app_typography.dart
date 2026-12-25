import 'package:flutter/material.dart';

class AppTypography {
  AppTypography._();

  static const fontFamily = 'Geist';

  /// Geist has no Bangla letters.
  static const fontFallback = ['AnekBangla'];

  static const _base = TextStyle(fontFamily: fontFamily, fontFamilyFallback: fontFallback);

  /// Big amounts.
  static final displayLarge = _base.copyWith(fontSize: 42, fontWeight: FontWeight.w600, height: 1.1, letterSpacing: -1.2);

  /// Titles of the main screens.
  static final displayMedium = _base.copyWith(fontSize: 30, fontWeight: FontWeight.w600, height: 1.15, letterSpacing: -.6);
  static final headingLarge = _base.copyWith(fontSize: 24, fontWeight: FontWeight.w600, height: 1.25, letterSpacing: -.3);
  static final headingMedium = _base.copyWith(fontSize: 20, fontWeight: FontWeight.w600, height: 1.3);
  static final headingSmall = _base.copyWith(fontSize: 18, fontWeight: FontWeight.w600, height: 1.3);
  static final bodyLarge = _base.copyWith(fontSize: 16, fontWeight: FontWeight.w400, height: 1.4);
  static final bodyMedium = _base.copyWith(fontSize: 15, fontWeight: FontWeight.w400, height: 1.45);
  static final bodySmall = _base.copyWith(fontSize: 13, fontWeight: FontWeight.w400, height: 1.4);
  static final labelLarge = _base.copyWith(fontSize: 15, fontWeight: FontWeight.w600, height: 1.35);
  static final labelMedium = _base.copyWith(fontSize: 13, fontWeight: FontWeight.w600, height: 1.35);
  static final labelSmall = _base.copyWith(fontSize: 13, fontWeight: FontWeight.w500, height: 1.35);

  static final noteTitle = _base.copyWith(fontSize: 22, fontWeight: FontWeight.w600, height: 1.4);
  static final noteContent = _base.copyWith(fontSize: 16, fontWeight: FontWeight.w400, height: 1.6);
}
