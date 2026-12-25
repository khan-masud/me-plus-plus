import 'package:flutter/widgets.dart' show WidgetsBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/l10n/tr.dart';
import 'currency_provider.dart' show rebuildEverything;

const _key = 'language';

/// Called before the first frame, and before a reminder is written without the
/// app. A new user starts in the language of the phone; an update never changes
/// the language by itself.
Future<void> loadLanguage({bool newUser = false}) async {
  final code = (await SharedPreferences.getInstance()).getString(_key) ??
      (newUser ? WidgetsBinding.instance.platformDispatcher.locale.languageCode : null);
  await useLanguage(AppLanguage.values.firstWhere((l) => l.code == code, orElse: () => AppLanguage.english));
}

class LanguageNotifier extends Notifier<AppLanguage> {
  @override
  AppLanguage build() => currentLanguage;

  Future<void> choose(AppLanguage language) async {
    await useLanguage(language);
    await (await SharedPreferences.getInstance()).setString(_key, language.code);
    state = language;
    rebuildEverything();
  }
}

final languageProvider = NotifierProvider<LanguageNotifier, AppLanguage>(LanguageNotifier.new);
