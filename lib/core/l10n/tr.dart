import 'package:flutter/material.dart' show BuildContext, TimeOfDay;
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

import 'bn.dart';

enum AppLanguage {
  english('en', 'English'),
  bangla('bn', 'বাংলা');

  const AppLanguage(this.code, this.label);

  final String code;

  /// In the language itself, so everyone finds their own.
  final String label;
}

/// The chosen language. Set at startup and by the language setting.
AppLanguage currentLanguage = AppLanguage.english;

/// Texts and dates from here on are in [language].
Future<void> useLanguage(AppLanguage language) async {
  await initializeDateFormatting(language.code);
  // Amounts have Latin digits, and file names are made with DateFormat too.
  DateFormat.useNativeDigitsByDefaultFor('bn', false);
  Intl.defaultLocale = language.code;
  currentLanguage = language;
}

/// The text in the chosen language. The English text is the key, and a text
/// without a translation stays English.
///
/// `tr('{0} of {1} done', [2, 5])` fills in the values; a translation may use
/// them in another order.
String tr(String english, [List<Object?> values = const []]) {
  final text = currentLanguage == AppLanguage.bangla ? (bangla[english] ?? english) : english;
  if (values.isEmpty) return text;
  return text.replaceAllMapped(RegExp(r'\{(\d)\}'), (m) => '${values[int.parse(m[1]!)]}');
}

/// 9:30 PM or 21:30, as the phone is set, with the same digits as all other numbers.
String formatClock(BuildContext context, TimeOfDay time) => time
    .format(context)
    .replaceAllMapped(RegExp('[০-৯]'), (m) => '${m[0]!.codeUnitAt(0) - 0x09E6}');
