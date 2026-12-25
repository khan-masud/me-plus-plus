import 'package:intl/intl.dart';

import '../l10n/tr.dart';

class Currency {
  const Currency(this.code, this.symbol, this._name, {this.lakh = false, this.decimals = 2});

  final String code;
  final String symbol;
  final String _name;
  String get name => tr(_name);

  /// Groups digits as 12,34,567 instead of 1,234,567.
  final bool lakh;
  final int decimals;
}

const currencies = [
  Currency('BDT', '৳', 'Bangladeshi taka', lakh: true),
  Currency('INR', '₹', 'Indian rupee', lakh: true),
  Currency('PKR', '₨', 'Pakistani rupee', lakh: true),
  Currency('USD', r'$', 'US dollar'),
  Currency('EUR', '€', 'Euro'),
  Currency('GBP', '£', 'British pound'),
  Currency('SAR', 'SAR ', 'Saudi riyal'),
  Currency('AED', 'AED ', 'UAE dirham'),
  Currency('QAR', 'QAR ', 'Qatari riyal'),
  Currency('KWD', 'KWD ', 'Kuwaiti dinar', decimals: 3),
  Currency('OMR', 'OMR ', 'Omani rial', decimals: 3),
  Currency('MYR', 'RM ', 'Malaysian ringgit'),
  Currency('SGD', r'S$', 'Singapore dollar'),
  Currency('AUD', r'A$', 'Australian dollar'),
  Currency('CAD', r'C$', 'Canadian dollar'),
  Currency('JPY', '¥', 'Japanese yen', decimals: 0),
];

/// The chosen currency. Set at startup and by the currency setting.
Currency currentCurrency = currencies.first;

String get currencySymbol => currentCurrency.symbol;

/// 1234567.5 → 12,34,567.50 or 1,234,567.50. Whole amounts have no decimals.
String formatAmount(double amount) {
  final decimals = currentCurrency.decimals;
  final fixed = double.parse(amount.toStringAsFixed(decimals));
  final digits = fixed == fixed.truncateToDouble() ? 0 : decimals;
  final grouping = currentCurrency.lakh ? '#,##,##0' : '#,##0';
  final text = NumberFormat(digits == 0 ? grouping : '$grouping.${'0' * digits}', 'en_US').format(fixed.abs());
  return fixed < 0 ? '-$text' : text;
}

/// The sign goes before the symbol: -৳500, and +৳500 with [plus].
String formatMoney(double amount, {bool plus = false}) {
  final text = formatAmount(amount.abs());
  final sign = text == '0' ? '' : (amount < 0 ? '-' : (plus ? '+' : ''));
  return '$sign$currencySymbol$text';
}

/// Short form for chart axes: 1.5L or 150K.
String compactAmount(double amount) {
  final value = amount.abs();
  final units = currentCurrency.lakh
      ? const [(10000000.0, 'Cr'), (100000.0, 'L'), (1000.0, 'K')]
      : const [(1000000000.0, 'B'), (1000000.0, 'M'), (1000.0, 'K')];
  for (final (size, unit) in units) {
    if (value >= size) {
      final short = (value / size).toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '');
      return '${amount < 0 ? '-' : ''}$short$unit';
    }
  }
  return amount.toStringAsFixed(0);
}

/// For text fields: plain digits, no trailing zeros.
String editableAmount(double amount) =>
    amount.toStringAsFixed(currentCurrency.decimals).replaceFirst(RegExp(r'\.0+$'), '');

/// Reads what people type or paste, including commas and Bangla digits.
double? parseAmount(String text) {
  final western = text.replaceAllMapped(RegExp('[০-৯]'), (m) => '${m[0]!.codeUnitAt(0) - 0x09E6}');
  final value = double.tryParse(western.replaceAll(RegExp(r'[,\s]'), ''));
  return value == null || !value.isFinite ? null : value;
}

/// Money lent, borrowed or paid back. It moves between wallets and people, but
/// is neither earned nor spent.
const debtCategories = {
  'Debt Given',
  'Debt Repaid',
  'Debt Received',
  'Debt Settled',
  'Debt Payment Received',
  'Debt Payment Made',
};
