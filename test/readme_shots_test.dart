import 'package:drift/drift.dart' hide Column, isNull, isNotNull;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tod/core/database/app_database.dart';
import 'package:tod/core/database/database_provider.dart';
import 'package:tod/core/l10n/tr.dart';
import 'package:tod/core/theme/app_theme.dart';
import 'package:tod/core/widgets/main_shell.dart';
import 'package:tod/features/calendar/presentation/screens/calendar_screen.dart';
import 'package:tod/features/diary/presentation/screens/diary_screen.dart';
import 'package:tod/features/habits/presentation/screens/habits_screen.dart';

import 'support/test_database.dart';

/// Makes the screenshots of the README in docs/screenshots, with made-up data:
///
///     flutter test test/readme_shots_test.dart --dart-define=SHOTS=true --update-goldens
///
/// The time of day shows on the Today screen, so run it in the morning, or set TZ.
const _shots = bool.fromEnvironment('SHOTS');

Future<AppDatabase> _demo(bool bangla) async {
  final db = memoryDatabase();
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  DateTime day(int offset, [int hour = 9, int minute = 0]) =>
      DateTime(today.year, today.month, today.day + offset, hour, minute);
  String t(String english, String bengali) => bangla ? bengali : english;

  for (final (title, due, steps) in [
    (t('Send the project update', 'প্রজেক্টের আপডেট পাঠানো'), day(0, 12), <String>[]),
    (t('Groceries on the way home', 'ফেরার পথে বাজার'), day(0, 18), [
      t('Rice', 'চাল'),
      t('Eggs', 'ডিম'),
      t('Onions', 'পেঁয়াজ'),
    ]),
    (t('Call the electrician', 'ইলেকট্রিশিয়ানকে ফোন'), day(0, 20), <String>[]),
    (t('Renew the library card', 'লাইব্রেরি কার্ড নবায়ন'), day(1, 11), <String>[]),
    (t('Book the train tickets', 'ট্রেনের টিকিট কাটা'), day(2, 10), <String>[]),
    (t('Clean the balcony', 'বারান্দা পরিষ্কার'), day(3, 10), <String>[]),
  ]) {
    final id =
        await db.addTodo(TodosCompanion.insert(title: title, dueDate: Value(due), createdAt: now, updatedAt: now));
    for (final (i, step) in steps.indexed) {
      await db.addSubTask(SubTasksCompanion.insert(todoId: id, title: step, isCompleted: Value(i == 0), createdAt: now));
    }
  }

  String clock(int minutes) => '${'${minutes ~/ 60}'.padLeft(2, '0')}:${'${minutes % 60}'.padLeft(2, '0')}';
  final routine = await db.addRoutine(RoutinesCompanion.insert(
      title: t('Morning', 'সকাল'), days: const Value('1,2,3,4,5,6,7'), createdAt: day(-30)));
  final start = (now.hour * 60 + now.minute) ~/ 10 * 10;
  for (final (i, title) in [
    t('Stretch', 'হালকা ব্যায়াম'),
    t('Breakfast', 'নাশতা'),
    t('Read ten pages', 'দশ পাতা পড়া'),
    t('Plan the day', 'দিনের পরিকল্পনা'),
  ].indexed) {
    final from = start - 60 + i * 30;
    final step = await db.addRoutineItem(RoutineItemsCompanion.insert(
        routineId: routine, title: title, startTime: Value(clock(from)), endTime: Value(clock(from + 25))));
    if (i < 2) await db.markRoutineItemCompleted(step);
  }

  final wallets = await db.getAllWallets();
  Future<void> money(String title, double amount, String type, String category, int offset, [int wallet = 0]) =>
      db.addTransaction(TransactionsCompanion.insert(
          title: title,
          amount: amount,
          type: type,
          category: category,
          date: day(offset, 8),
          createdAt: now,
          walletId: Value(wallets[wallet].id)));
  final first = 1 - now.day;
  await money(t('Salary', 'বেতন'), 62000, 'income', 'Salary', first, 1);
  await money(t('Rent', 'বাসা ভাড়া'), 18000, 'expense', 'Bills', first, 1);
  await money(t('Cash from the bank', 'হাতে নগদ'), 9000, 'income', 'Other', first);
  await money(t('Mobile top-up', 'মোবাইল রিচার্জ'), 1500, 'income', 'Other', first, 2);
  for (var i = 0; i < 7 && i < now.day; i++) {
    await money(t('Groceries', 'বাজার'), [420.0, 860.0, 310.0, 540.0, 980.0, 260.0, 730.0][i], 'expense', 'Food', -i);
    if (i.isEven) await money(t('Bus', 'বাস'), 60, 'expense', 'Transport', -i, 2);
  }
  final month = '${now.year}-${'${now.month}'.padLeft(2, '0')}';
  await db.setBudget(month, 35000);
  await db.setCategoryBudget(month, 'Food', 8000);
  await db.setCategoryBudget(month, 'Transport', 1500);
  await db.addDebt(DebtsCompanion.insert(
      personName: t('Karim', 'করিম'), amount: 1500, type: 'given', dueDate: Value(day(5)), createdAt: now, updatedAt: now));

  for (final (i, title) in [
    t('Drink water', 'পানি খাওয়া'),
    t('No sugar', 'চিনি ছাড়া'),
    t('Read', 'পড়া'),
    t('Evening walk', 'সন্ধ্যায় হাঁটা'),
  ].indexed) {
    final id = await db.addHabit(HabitsCompanion.insert(
        title: title, targetDaysPerWeek: Value(i == 3 ? 3 : 7), createdAt: day(-60)));
    for (var ago = 0; ago < 40; ago++) {
      final done = switch (i) { 0 => ago != 16, 1 => ago != 3 && ago != 9, 2 => ago > 0 && ago != 5, _ => ago % 3 == 1 };
      if (done) await db.setHabitDone(id, day(-ago, 7), true);
    }
  }

  for (final (ago, title, text, mood) in [
    (0, t('A slow morning', 'ধীর সকাল'), t('Tea on the balcony before anyone was awake.', 'সবাই ওঠার আগে বারান্দায় চা।'), 4),
    (1, t('Dinner with friends', 'বন্ধুদের সাথে রাতের খাবার'), t('We laughed about the old days.', 'পুরোনো দিনের গল্পে হাসাহাসি।'), 5),
    (2, t('Long day at work', 'অফিসে লম্বা দিন'), t('Finished the report at last.', 'রিপোর্ট অবশেষে শেষ।'), 3),
    (4, t('Rain', 'বৃষ্টি'), t('Stayed in and read half a book.', 'বাসায় থেকে অর্ধেক বই পড়া।'), 4),
    (5, t('Headache', 'মাথাব্যথা'), t('Went to bed early.', 'তাড়াতাড়ি ঘুম।'), 2),
    (7, t('Visit home', 'বাড়ি যাওয়া'), t('The garden is full of flowers.', 'বাগান ভরা ফুল।'), 5),
    (9, t('New shoes', 'নতুন জুতা'), t('Walked all the way to the lake.', 'হেঁটে লেক পর্যন্ত।'), 4),
    (11, t('Nothing special', 'সাধারণ দিন'), t('And that was fine.', 'আর সেটাই ভালো।'), 3),
  ]) {
    await db.addDiaryEntry(DiaryEntriesCompanion.insert(
        date: day(-ago, 8), title: Value(title), content: text, mood: Value(mood), createdAt: now, updatedAt: now));
  }
  await db.addBirthday(BirthdaysCompanion.insert(
      personName: t('Nusrat', 'নুসরাত'), dateOfBirth: DateTime(1996, today.month, today.day), createdAt: now, updatedAt: now));
  return db;
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  for (final (name, screen, tab, language, mode) in [
    ('today', const MainShell(), null, AppLanguage.english, ThemeMode.light),
    ('tasks', const MainShell(), 'Tasks', AppLanguage.english, ThemeMode.light),
    ('money', const MainShell(), 'Money', AppLanguage.english, ThemeMode.light),
    ('habits', const HabitsScreen(), null, AppLanguage.english, ThemeMode.light),
    ('diary', const DiaryScreen(), null, AppLanguage.english, ThemeMode.light),
    ('calendar', const CalendarScreen(), null, AppLanguage.english, ThemeMode.light),
    ('today-bangla', const MainShell(), null, AppLanguage.bangla, ThemeMode.light),
    ('money-bangla', const MainShell(), 'টাকা', AppLanguage.bangla, ThemeMode.light),
  ]) {
    testWidgets(name, skip: !_shots, (tester) async {
      tester.view.physicalSize = const Size(780, 1600);
      tester.view.devicePixelRatio = 2;
      tester.view.padding = const FakeViewPadding(top: 40);
      addTearDown(tester.view.reset);
      final db = await _demo(language == AppLanguage.bangla);
      await useLanguage(language);
      addTearDown(() => useLanguage(AppLanguage.english));
      await tester.pumpWidget(ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          locale: Locale(language.code),
          supportedLocales: [for (final l in AppLanguage.values) Locale(l.code)],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: mode,
          home: screen,
        ),
      ));
      Future<void> settle() async {
        for (var i = 0; i < 20; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      await settle();
      if (tab != null) {
        await tester.tap(find.text(tab).last);
        await settle();
      }
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('../docs/screenshots/$name.png'));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 20));
      await db.close();
    });
  }
}
