/// Digits with country code, as wa.me needs them. Numbers written the local
/// way (01XXXXXXXXX) are taken as Bangladeshi. Null when it cannot be one.
String? whatsAppNumber(String? phone) {
  var digits = (phone ?? '').replaceAll(RegExp(r'\D'), '');
  if (digits.startsWith('00')) digits = digits.substring(2);
  if (digits.length == 11 && digits.startsWith('01')) digits = '88$digits';
  return digits.length < 8 || digits.length > 15 || digits.startsWith('0') ? null : digits;
}
