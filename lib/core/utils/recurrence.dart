/// Calendar-safe date arithmetic for recurring items.
///
/// `DateTime(y, m + 1, 31)` overflows into the following month, so a monthly
/// item anchored on the 31st would drift to the 1st-3rd forever. These helpers
/// clamp to the last day of short months and always go back to the anchor day.
library;

int daysInMonth(int year, int month) => DateTime(year, month + 1, 0).day;

DateTime startOfDay(DateTime d) => DateTime(d.year, d.month, d.day);

bool isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

DateTime addDays(DateTime d, int days) =>
    DateTime(d.year, d.month, d.day + days, d.hour, d.minute, d.second);

DateTime addMonthsClamped(DateTime d, int months, {int? anchorDay}) {
  final first = DateTime(d.year, d.month + months);
  final last = daysInMonth(first.year, first.month);
  final day = anchorDay ?? d.day;
  return DateTime(first.year, first.month, day > last ? last : day, d.hour, d.minute, d.second);
}

/// The occurrence that follows [from] for [pattern].
///
/// [anchor] is the first date of the series; it keeps "the 31st" and
/// "29 February" stable after a short month or a non-leap year.
DateTime nextOccurrence(DateTime from, String pattern, {DateTime? anchor}) {
  switch (pattern) {
    case 'weekdays':
      var next = addDays(from, 1);
      while (next.weekday > DateTime.friday) {
        next = addDays(next, 1);
      }
      return next;
    case 'weekly':
      return addDays(from, 7);
    case 'monthly':
      return addMonthsClamped(from, 1, anchorDay: anchor?.day);
    case 'yearly':
      return addMonthsClamped(from, 12, anchorDay: anchor?.day);
    case 'daily':
    default:
      return addDays(from, 1);
  }
}

/// Next birthday on or after [today]; 29 February falls back to 28 February.
DateTime nextBirthday(DateTime dateOfBirth, DateTime today) {
  DateTime inYear(int year) {
    final last = daysInMonth(year, dateOfBirth.month);
    return DateTime(year, dateOfBirth.month, dateOfBirth.day > last ? last : dateOfBirth.day);
  }

  final start = startOfDay(today);
  final candidate = inYear(start.year);
  return candidate.isBefore(start) ? inYear(start.year + 1) : candidate;
}
