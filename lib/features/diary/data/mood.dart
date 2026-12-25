import '../../../core/l10n/tr.dart';

/// How a day felt. The number is what the database stores.
enum Mood {
  awful(1, 'Awful'),
  bad(2, 'Bad'),
  okay(3, 'Okay'),
  good(4, 'Good'),
  great(5, 'Great');

  const Mood(this.value, this._label);

  final int value;
  final String _label;

  String get label => tr(_label);

  static Mood? of(int? value) => Mood.values.where((m) => m.value == value).firstOrNull;
}
