import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/utils/money.dart';

const _key = 'currency_code';

/// Called before the first frame, so amounts never show the wrong symbol.
Future<void> loadCurrency() async {
  final code = (await SharedPreferences.getInstance()).getString(_key);
  currentCurrency = currencies.firstWhere((c) => c.code == code, orElse: () => currencies.first);
}

class CurrencyNotifier extends Notifier<Currency> {
  @override
  Currency build() => currentCurrency;

  Future<void> choose(Currency currency) async {
    currentCurrency = currency;
    state = currency;
    rebuildEverything();
    await (await SharedPreferences.getInstance()).setString(_key, currency.code);
  }
}

final currencyProvider = NotifierProvider<CurrencyNotifier, Currency>(CurrencyNotifier.new);

/// Amounts and texts are formatted while building and read a global setting, so
/// a change of it has to reach every widget, including the ones on screens
/// further down the stack.
void rebuildEverything() {
  void visit(Element element) {
    element.markNeedsBuild();
    element.visitChildren(visit);
  }

  WidgetsBinding.instance.rootElement?.visitChildren(visit);
}
