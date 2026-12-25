import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'app_colors.dart';
import 'app_dimensions.dart';
import 'app_typography.dart';

class AppTheme {
  AppTheme._();

  static ThemeData light() => _build(MeColors.light, Brightness.light);
  static ThemeData dark() => _build(MeColors.dark, Brightness.dark);

  static ThemeData _build(MeColors c, Brightness brightness) {
    final rounded = RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppDimensions.radiusMd));
    final field = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
      borderSide: BorderSide.none,
    );
    const buttonPadding = EdgeInsets.symmetric(horizontal: 20, vertical: 12);
    return ThemeData(
      useMaterial3: true,
      extensions: [c],
      fontFamily: AppTypography.fontFamily,
      fontFamilyFallback: AppTypography.fontFallback,
      brightness: brightness,
      primaryColor: c.accent,
      scaffoldBackgroundColor: c.bg,
      splashFactory: InkSparkle.splashFactory,
      colorScheme: ColorScheme(
        brightness: brightness,
        primary: c.accent,
        onPrimary: c.onAccent,
        primaryContainer: c.soft,
        onPrimaryContainer: c.onSoft,
        secondary: c.accent,
        onSecondary: c.onAccent,
        secondaryContainer: c.soft,
        onSecondaryContainer: c.onSoft,
        tertiary: c.accent,
        onTertiary: c.onAccent,
        error: c.bad,
        onError: c.onAccent,
        surface: c.bg,
        onSurface: c.ink,
        onSurfaceVariant: c.mute,
        surfaceContainerLowest: c.bg,
        surfaceContainerLow: c.sheet,
        surfaceContainer: c.sheet,
        surfaceContainerHigh: c.sheet,
        surfaceContainerHighest: c.fill,
        surfaceTint: Colors.transparent,
        outline: c.dot,
        outlineVariant: c.line,
        inverseSurface: c.ink,
        onInverseSurface: c.bg,
        inversePrimary: c.bar,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: c.bg,
        foregroundColor: c.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: AppTypography.headingLarge.copyWith(color: c.ink),
        systemOverlayStyle: brightness == Brightness.light ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light,
      ),
      cardTheme: CardThemeData(
        color: c.fill,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppDimensions.radiusLg)),
        margin: EdgeInsets.zero,
      ),
      bottomSheetTheme: BottomSheetThemeData(backgroundColor: c.sheet, elevation: 0),
      dialogTheme: DialogThemeData(
        backgroundColor: c.sheet,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        titleTextStyle: AppTypography.headingMedium.copyWith(color: c.ink),
      ),
      popupMenuTheme: PopupMenuThemeData(color: c.sheet, elevation: 6, shape: rounded),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: c.ink,
        contentTextStyle: AppTypography.bodyMedium.copyWith(color: c.bg, fontWeight: FontWeight.w500),
        actionTextColor: brightness == Brightness.light ? c.bar : const Color(0xFF1D63ED),
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: c.accent,
        foregroundColor: c.onAccent,
        elevation: 0,
        focusElevation: 0,
        hoverElevation: 0,
        highlightElevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        extendedTextStyle: AppTypography.labelLarge,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: c.fill,
        hintStyle: TextStyle(color: c.mute, fontWeight: FontWeight.w400),
        border: field,
        enabledBorder: field,
        focusedBorder: field.copyWith(borderSide: BorderSide(color: c.accent, width: 1.5)),
        contentPadding: const EdgeInsets.symmetric(horizontal: AppDimensions.base, vertical: AppDimensions.md),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: c.accent,
          foregroundColor: c.onAccent,
          elevation: 0,
          shape: rounded,
          padding: buttonPadding,
          textStyle: AppTypography.labelLarge,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(shape: rounded, padding: buttonPadding, textStyle: AppTypography.labelLarge),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: c.fill,
          foregroundColor: c.ink,
          side: BorderSide.none,
          shape: rounded,
          padding: buttonPadding,
          textStyle: AppTypography.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(shape: rounded, textStyle: AppTypography.labelLarge),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          backgroundColor: c.fill,
          foregroundColor: c.mute,
          selectedBackgroundColor: c.accent,
          selectedForegroundColor: c.onAccent,
          side: BorderSide.none,
          shape: rounded,
          textStyle: AppTypography.labelLarge,
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: c.fill,
        selectedColor: c.soft,
        side: BorderSide.none,
        elevation: 0,
        pressElevation: 0,
        showCheckmark: false,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
        labelStyle: AppTypography.bodyMedium.copyWith(color: c.ink, fontWeight: FontWeight.w500),
        secondaryLabelStyle: AppTypography.bodyMedium.copyWith(color: c.onSoft, fontWeight: FontWeight.w600),
        iconTheme: IconThemeData(color: c.mute, size: 18),
      ),
      listTileTheme: ListTileThemeData(iconColor: c.ink, textColor: c.ink, shape: rounded),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: c.accent, linearTrackColor: c.fill),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStatePropertyAll(c.bg),
        trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.accent : c.dot),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      dividerTheme: DividerThemeData(color: c.line, thickness: 1, space: 1),
    );
  }
}
