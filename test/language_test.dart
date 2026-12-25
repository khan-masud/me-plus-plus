import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tod/core/l10n/bn.dart';
import 'package:tod/core/l10n/tr.dart';
import 'package:tod/core/utils/money.dart';
import 'package:tod/features/more/data/tools_provider.dart';
import 'package:tod/providers/language_provider.dart';

void main() {
  tearDown(() => useLanguage(AppLanguage.english));

  test('every text in the app has a Bangla translation', () {
    final call = RegExp(r"""\btr\(\s*'((?:[^'\\]|\\.)*)'""");
    final missing = <String>{};
    for (final file in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.dart') || file.path.contains('l10n')) continue;
      for (final m in call.allMatches(file.readAsStringSync())) {
        final key = m[1]!.replaceAllMapped(RegExp(r'\\(.)'), (e) => e[1] == 'n' ? '\n' : e[1]!);
        if (!key.startsWith(r'$') && !bangla.containsKey(key)) missing.add('${file.path}: $key');
      }
    }
    expect(missing, isEmpty);
  });

  test('a translation keeps every value of the English text, apart from plurals', () {
    final slot = RegExp(r'\{\w+\}');
    Set<String> slots(String text) => {for (final m in slot.allMatches(text)) m[0]!};
    for (final e in bangla.entries) {
      expect(slots(e.key).containsAll(slots(e.value)), isTrue, reason: e.key);
      if (!slots(e.key).contains('{1}')) expect(slots(e.value), slots(e.key), reason: e.key);
    }
  });

  test('texts, dates and amounts in Bangla', () async {
    await useLanguage(AppLanguage.bangla);
    expect(tr('{0} of {1} steps done', [2, 5]), '5টির মধ্যে 2টি ধাপ শেষ');
    expect(tr('A text nobody translated'), 'A text nobody translated');
    expect(DateFormat.yMMMMd().format(DateTime(2026, 12, 25)), '25 ডিসেম্বর, 2026');
    expect(DateFormat('yyyy-MM-dd').format(DateTime(2026, 12, 5)), '2026-12-05');
    expect(formatMoney(125000), '৳1,25,000');
    expect(allAppTools.firstWhere((t) => t.id == 'diary').matches('ডায়েরি'), isTrue);
    expect(allAppTools.firstWhere((t) => t.id == 'diary').matches('diary'), isTrue);
  });

  test('an update keeps English, a new user gets the language of the phone', () async {
    TestWidgetsFlutterBinding.ensureInitialized().platformDispatcher.localeTestValue = const Locale('bn', 'BD');
    SharedPreferences.setMockInitialValues({});
    await loadLanguage();
    expect(currentLanguage, AppLanguage.english);
    await loadLanguage(newUser: true);
    expect(currentLanguage, AppLanguage.bangla);
    SharedPreferences.setMockInitialValues({'language': 'en'});
    await loadLanguage(newUser: true);
    expect(currentLanguage, AppLanguage.english);
  });
}
