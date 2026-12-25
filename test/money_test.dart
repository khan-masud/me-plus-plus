import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tod/core/database/app_database.dart';
import 'package:tod/core/database/database_provider.dart';
import 'package:tod/core/theme/app_theme.dart';
import 'package:tod/core/utils/calculator.dart';
import 'package:tod/core/utils/phone.dart';
import 'package:tod/features/money/data/money_provider.dart';
import 'package:tod/features/money/presentation/screens/debts_screen.dart';
import 'package:tod/features/money/presentation/widgets/add_transaction_sheet.dart';
import 'package:tod/features/money/presentation/widgets/transfer_sheet.dart';

import 'support/test_database.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  final now = DateTime.now();

  tearDown(() => currentCurrency = currencies.first);

  test('calculator', () {
    expect(calculate('2+3×4'), 14);
    expect(calculate('(2+3)×4'), 20);
    expect(calculate('-5+2'), -3);
    expect(calculate('2×-3'), -6);
    expect(calculate('2(3+4)'), 14);
    expect(calculate('((1+2)×3'), 9);
    expect(calculate('10-4-3'), 3);
    expect(calculate('.5+1.'), 1.5);
    for (final bad in ['1÷0', '2+', '()', '1.2.3', '2)']) {
      expect(calculate(bad), isNull, reason: bad);
    }
  });

  test('amounts', () {
    expect(formatMoney(1234567), '৳12,34,567');
    expect(formatMoney(-150000.5), '-৳1,50,000.50');
    expect(formatMoney(500, plus: true), '+৳500');
    expect(formatMoney(-0.001), '৳0');
    expect(compactAmount(250000), '2.5L');
    currentCurrency = currencies.firstWhere((c) => c.code == 'USD');
    expect(formatMoney(1234567), r'$1,234,567');
    expect(compactAmount(2500000), '2.5M');
    expect(parseAmount('১,২৫০.৫'), 1250.5);
    expect(parseAmount('1.2.3'), isNull);
    expect(editableAmount(1200), '1200');
  });

  test('WhatsApp numbers', () {
    expect(whatsAppNumber('01712-345678'), '8801712345678');
    expect(whatsAppNumber('+880 1712 345678'), '8801712345678');
    expect(whatsAppNumber('0044 20 7946 0958'), '442079460958');
    expect(whatsAppNumber('999'), isNull);
    expect(whatsAppNumber(null), isNull);
  });

  group('with a database', () {
    late AppDatabase db;
    late ProviderContainer container;
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      db = memoryDatabase();
      container = ProviderContainer(overrides: [databaseProvider.overrideWithValue(db)]);
    });

    Future<void> show(WidgetTester tester, Widget child) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp(theme: AppTheme.light(), home: Scaffold(body: child)),
      ));
      await tester.pumpAndSettle();
    }

    Future<void> close(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      container.dispose();
      await tester.pump(const Duration(seconds: 5));
      await db.close();
    }

    Future<int> add(String type, double amount, String category, [int? wallet]) => db.addTransaction(
        TransactionsCompanion.insert(
            amount: amount, type: type, title: category, category: category, date: now, walletId: Value(wallet), createdAt: now));

    test('loans change wallets but are neither income, expense nor budget', () async {
      await add('income', 1000, 'Salary', 1);
      await add('expense', 300, 'Food', 1);
      await add('expense', 500, 'Debt Given', 1);
      await db.addWalletTransfer(WalletTransfersCompanion.insert(
          amount: 100, date: now, createdAt: now, fromWalletId: const Value(1), toWalletId: const Value(2)));
      for (final p in [monthTransactionsProvider, walletsProvider, allTransactionsProvider, walletTransfersProvider]) {
        container.listen(p as ProviderListenable<Object?>, (_, __) {});
      }
      await pumpEventQueue();
      final stats = container.read(monthStatsProvider).value!;
      expect((stats.income, stats.expense), (1000, 300));
      expect(container.read(walletBalancesProvider).value, containsPair(1, 100));
      expect(container.read(walletBalancesProvider).value, containsPair(2, 100));
      container.read(selectedWalletIdProvider.notifier).state = 2;
      expect(container.read(monthSpentProvider).value, 300, reason: 'a budget ignores the wallet filter');
      container.dispose();
      await db.close();
    });

    test('what is safe to spend leaves room for what is coming', () async {
      final month = '${now.year}-${now.month.toString().padLeft(2, '0')}';
      final left = DateTime(now.year, now.month + 1, 0).day - now.day + 1;
      for (final p in [monthTransactionsProvider, monthBudgetProvider, recurringRulesProvider, monthSpentProvider]) {
        container.listen(p as ProviderListenable<Object?>, (_, __) {});
      }
      await pumpEventQueue();
      expect(container.read(safeToSpendProvider), isNull, reason: 'no budget and no income');
      await db.setBudget(month, 10000);
      await add('expense', 1000, 'Food', 1);
      await pumpEventQueue();
      expect(container.read(safeToSpendProvider), closeTo(9000 / left, .01));
      await add('expense', 20000, 'Food', 1);
      await pumpEventQueue();
      expect(container.read(safeToSpendProvider), 0);
      container.dispose();
      await db.close();
    });

    test('a bill that is paid early is booked once and can be taken back', () async {
      await db.saveTransaction(TransactionsCompanion.insert(
          title: 'Rent',
          amount: 500,
          type: 'expense',
          category: 'Bills',
          date: now,
          createdAt: now,
          isRecurring: const Value(true),
          recurringPattern: const Value('monthly')));
      Future<RecurringRule> rule() => db.select(db.recurringRules).getSingle();
      Future<int> booked() async => (await db.select(db.transactions).get()).length;
      final before = await rule();
      final id = await db.payRecurringNow(before);
      expect(await db.payRecurringNow(before), isNull, reason: 'a second tap');
      expect(await booked(), 2);
      expect((await rule()).nextDate.isAfter(before.nextDate), isTrue);
      await db.undoPayRecurring(before, id!);
      expect(await booked(), 1);
      expect((await rule()).nextDate, before.nextDate);
      container.dispose();
      await db.close();
    });

    test('deleted wallets do not come back', () async {
      for (final w in await db.getAllWallets()) {
        await db.deleteWallet(w.id);
      }
      expect(await db.getAllWallets(), isEmpty);
      container.listen(walletsProvider, (_, __) {});
      await pumpEventQueue();
      expect(await db.getAllWallets(), isEmpty);
      container.dispose();
      await db.close();
    });

    testWidgets('a new entry has a wallet, a default title and accepts commas', (tester) async {
      await show(tester, const AddTransactionSheet());
      await tester.enterText(find.byType(TextField).first, '1,250');
      await tester.ensureVisible(find.text('Save'));
      await tester.tap(find.text('Save'));
      await tester.pump(const Duration(milliseconds: 100));
      final tx = (await db.select(db.transactions).get()).single;
      expect((tx.amount, tx.title, tx.category, tx.walletId), (1250, 'Food', 'Food', 1));
      await close(tester);
    });

    testWidgets('without an amount it says so and saves nothing', (tester) async {
      await show(tester, const AddTransactionSheet());
      await tester.ensureVisible(find.text('Save'));
      await tester.tap(find.text('Save'));
      await tester.pump();
      expect(find.text('Enter an amount'), findsOneWidget);
      expect(await db.select(db.transactions).get(), isEmpty);
      await close(tester);
    });

    testWidgets('editing keeps an unknown category and starts a series once', (tester) async {
      final id = await add('expense', 50, 'Old custom', 1);
      final tx = await (db.select(db.transactions)..where((t) => t.id.equals(id))).getSingle();
      await show(tester, AddTransactionSheet(transaction: tx));
      await tester.ensureVisible(find.text('Recurring'));
      await tester.tap(find.text('Recurring'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Save'));
      await tester.tap(find.text('Save'));
      await tester.pump(const Duration(milliseconds: 100));
      expect((await db.select(db.transactions).get()).single.category, 'Old custom');
      expect((await db.select(db.recurringRules).get()).single.pattern, 'monthly');
      await close(tester);
    });

    testWidgets('a transfer needs two wallets', (tester) async {
      await show(tester, const TransferSheet());
      await tester.enterText(find.byType(TextField).first, '200');
      await tester.tap(find.widgetWithText(FilledButton, 'Transfer'));
      await tester.pump();
      expect(find.text('Choose both wallets'), findsOneWidget);
      await tester.tap(find.textContaining('Cash').first);
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Bank').last);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Transfer'));
      await tester.pump(const Duration(milliseconds: 100));
      final t = (await db.select(db.walletTransfers).get()).single;
      expect((t.fromWalletId, t.toWalletId, t.amount), (1, 2, 200));
      await close(tester);
    });

    testWidgets('a payment cannot be more than what is left', (tester) async {
      await db.addDebtWithWallet(DebtsCompanion.insert(
          personName: 'Rafi', amount: 1000, type: 'given', walletId: const Value(1), createdAt: now, updatedAt: now));
      await show(tester, const DebtsScreen());
      await tester.tap(find.text('Rafi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Record Payment'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, '1500');
      await tester.tap(find.text('Save payment'));
      await tester.pump();
      expect(find.text('Only ৳1,000 is left to pay'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, '400');
      await tester.tap(find.text('Save payment'));
      await tester.pumpAndSettle();
      final payment = (await db.select(db.debtPayments).get()).single;
      expect((payment.amount, payment.walletId), (400, 1));
      expect(await db.isDebtTransaction(payment.linkedTransactionId!), isTrue);
      await close(tester);
    });
  });
}
