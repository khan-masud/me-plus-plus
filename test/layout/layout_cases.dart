import 'package:drift/drift.dart' hide Column, isNull, isNotNull;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:tod/core/l10n/tr.dart';
import 'package:tod/core/database/app_database.dart';
import 'package:tod/core/database/database_provider.dart';
import 'package:tod/core/theme/app_theme.dart';
import 'package:tod/core/widgets/main_shell.dart';
import 'package:tod/features/birthday/presentation/screens/birthday_calendar_screen.dart';
import 'package:tod/features/calendar/presentation/screens/calendar_screen.dart';
import 'package:tod/features/dashboard/presentation/screens/dashboard_screen.dart';
import 'package:tod/features/diary/presentation/screens/diary_editor_screen.dart';
import 'package:tod/features/diary/presentation/screens/diary_screen.dart';
import 'package:tod/features/habits/presentation/screens/habits_screen.dart';
import 'package:tod/features/links/presentation/screens/links_screen.dart';
import 'package:tod/features/money/presentation/screens/debts_screen.dart';
import 'package:tod/features/money/presentation/screens/money_screen.dart';
import 'package:tod/features/money/presentation/screens/recurring_screen.dart';
import 'package:tod/features/money/presentation/widgets/add_transaction_sheet.dart';
import 'package:tod/features/more/presentation/screens/more_screen.dart';
import 'package:tod/features/notes/presentation/screens/note_editor_screen.dart';
import 'package:tod/features/notes/presentation/screens/notes_screen.dart';
import 'package:tod/features/onboarding/onboarding_screen.dart';
import 'package:tod/features/search/search_screen.dart';
import 'package:tod/features/settings/presentation/screens/trash_screen.dart';
import 'package:tod/features/pomodoro/presentation/screens/pomodoro_screen.dart';
import 'package:tod/features/routine/presentation/screens/routine_screen.dart';
import 'package:tod/features/routine/presentation/widgets/routine_sheets.dart';
import 'package:tod/features/settings/presentation/screens/settings_screen.dart';
import 'package:tod/features/stopwatch/presentation/screens/stopwatch_screen.dart';
import 'package:tod/features/add/add_sheet.dart';
import 'package:tod/features/todo/presentation/screens/todo_screen.dart';
import 'package:tod/features/todo/presentation/widgets/add_edit_todo_sheet.dart';

import '../support/test_database.dart';

Widget _sheet(Widget child) => Scaffold(body: Align(alignment: Alignment.bottomCenter, child: child));

final Map<String, Widget Function()> _screens = {
  'shell': () => const MainShell(),
  'dashboard': () => const DashboardScreen(),
  'tasks': () => const TodoScreen(),
  'routines': () => const RoutineScreen(),
  'money': () => const MoneyScreen(),
  'more': () => const MoreScreen(),
  'debts': () => const DebtsScreen(),
  'recurring': () => const RecurringScreen(),
  'calendar': () => const CalendarScreen(),
  'birthdays': () => const BirthdayCalendarScreen(),
  'habits': () => const HabitsScreen(),
  'settings': () => const SettingsScreen(),
  'links': () => const LinksScreen(),
  'notes': () => const NotesScreen(),
  'note editor': () => const NoteEditorScreen(),
  'diary': () => const DiaryScreen(),
  'diary editor': () => const DiaryEditorScreen(),
  'search': () => const SearchScreen(),
  'onboarding': () => OnboardingScreen(onDone: () {}),
  'trash': () => const TrashScreen(),
  'pomodoro': () => const PomodoroScreen(),
  'stopwatch': () => const StopwatchScreen(),
  'add transaction': () => _sheet(const AddTransactionSheet()),
  'add': () => _sheet(const AddSheet()),
  'add expense': () => _sheet(const AddSheet(kind: AddKind.expense)),
  'add task': () => _sheet(const AddEditTodoSheet()),
  'add routine': () => _sheet(const RoutineSheet()),
};

const _shards = 4;

Future<AppDatabase> _seed() async {
  final db = memoryDatabase();
  final now = DateTime.now();
  final at = Value(now);
  await db.addTodo(TodosCompanion.insert(
      title: 'Send the client the invoice and arrange a follow-up call with the whole design team',
      description: const Value('Ask about the second payment as well'),
      priority: const Value(3),
      tags: const Value('["work","urgent"]'),
      isRecurring: const Value(true),
      recurringPattern: const Value('weekdays'),
      dueDate: Value(now.subtract(const Duration(days: 2))),
      createdAt: now,
      updatedAt: now));
  await db.addTodo(TodosCompanion.insert(title: 'বাজার করা', dueDate: at, createdAt: now, updatedAt: now));
  final today = DateTime(now.year, now.month, now.day);
  final timed = await db.addTodo(TodosCompanion.insert(
      title: 'Groceries on the way home', dueDate: Value(today.add(const Duration(hours: 23, minutes: 50))), createdAt: now, updatedAt: now));
  for (final (i, name) in ['Rice', 'Eggs', 'Onions'].indexed) {
    await db.addSubTask(
        SubTasksCompanion.insert(todoId: timed, title: name, isCompleted: Value(i == 0), createdAt: now));
  }
  final routine = await db.addRoutine(RoutinesCompanion.insert(
      title: 'Morning routine before going to the office',
      days: const Value('1,2,3,4,5,6,7'),
      createdAt: now));
  final step = await db.addRoutineItem(RoutineItemsCompanion.insert(
      routineId: routine,
      title: 'Read ten pages of a book',
      startTime: const Value('07:00'),
      endTime: const Value('07:30')));
  await db.addRoutineSubTask(
      RoutineSubTasksCompanion.insert(routineItemId: step, title: 'Take notes', createdAt: now));
  await db.markRoutineItemCompleted(step);
  final wallet = (await db.getAllWallets()).first.id;
  for (final (title, amount, type, category) in [
    ('Salary December', 1254300.0, 'income', 'Salary'),
    ('House rent and utility bill', 158750.5, 'expense', 'Bills'),
  ]) {
    await db.addTransaction(TransactionsCompanion.insert(
        title: title, amount: amount, type: type, category: category, date: now, createdAt: now, walletId: Value(wallet)));
  }
  for (final (title, amount) in [('Tea', 20.0), ('Tea', 20.0), ('Bus', 40.0), ('Bus', 40.0)]) {
    await db.addTransaction(TransactionsCompanion.insert(
        title: title, amount: amount, type: 'expense', category: 'Transport', date: now, createdAt: now));
  }
  final month = '${now.year}-${now.month.toString().padLeft(2, '0')}';
  await db.setBudget(month, 200000);
  await db.setCategoryBudget(month, 'Bills', 100000);
  await db.setCategoryBudget(month, 'Transport', 5000);
  await db.saveTransaction(TransactionsCompanion.insert(
      title: 'Internet',
      amount: 1050,
      type: 'expense',
      category: 'Bills',
      date: now,
      createdAt: now,
      isRecurring: const Value(true),
      recurringPattern: const Value('weekly')));
  for (final title in ['No sugar', 'English']) {
    await db.markHabitCompleted(await db.addHabit(HabitsCompanion.insert(title: title, createdAt: now)));
  }
  await db.addHabit(HabitsCompanion.insert(
      title: 'Walk for half an hour in the evening',
      targetDaysPerWeek: const Value(3),
      reminderTime: const Value('20:00'),
      createdAt: now));
  await db.addDebtWithWallet(DebtsCompanion.insert(
      personName: 'Rahim Uddin Chowdhury',
      amount: 1125000,
      type: 'given',
      dueDate: at,
      createdAt: now,
      updatedAt: now));
  await db.addNote(NotesCompanion.insert(
      title: 'Project ideas for the coming year',
      content: const Value('# Hi\n- a'),
      folder: const Value('Work'),
      createdAt: now,
      updatedAt: now));
  await db.addDiaryEntry(DiaryEntriesCompanion.insert(
      date: now, title: const Value('A good day'), content: 'Long walk by the river.', createdAt: now, updatedAt: now));
  await db.addLink(LinksCompanion.insert(
      title: 'Flutter documentation', url: 'https://docs.flutter.dev', createdAt: now));
  await db.addBirthday(BirthdaysCompanion.insert(
      personName: 'Karim', dateOfBirth: DateTime(1990, now.month, now.day), createdAt: now, updatedAt: now));
  await db.deleteTodo(await db.addTodo(TodosCompanion.insert(
      title: 'An old task that was deleted a while ago', createdAt: now, updatedAt: now)));
  return db;
}

/// Shows every screen on small phones, with large text and in dark mode, and
/// fails on anything that is cut off or throws.
///
/// Run with --dart-define=SHOTS=true --update-goldens to look at the screens
/// in test/layout/shots.
void layoutTests(int shard) {
  const shots = bool.fromEnvironment('SHOTS');
  const only = String.fromEnvironment('ONLY');
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  const sizes = [
    ('360 wide', Size(360, 740), 1.0, ThemeMode.light, AppLanguage.english),
    ('dark, large text', Size(360, 740), 1.3, ThemeMode.dark, AppLanguage.english),
    ('320 wide', Size(320, 640), 1.0, ThemeMode.light, AppLanguage.english),
    ('bangla', Size(360, 740), 1.15, ThemeMode.light, AppLanguage.bangla),
  ];
  for (final (i, screen) in _screens.entries.indexed) {
    if (only.isEmpty ? i % _shards != shard : only != screen.key) continue;
    for (final (label, size, scale, mode, language) in sizes) {
      testWidgets('${screen.key}, $label', (tester) async {
        final problems = <String>{};
        final report = FlutterError.onError;
        FlutterError.onError = (details) {
          final place = RegExp(r'lib/[\w/]+\.dart:\d+').firstMatch(details.toString())?.group(0);
          problems.add('${details.exceptionAsString().split('\n').first} at $place');
        };
        tester.view.physicalSize = size * 2;
        tester.view.devicePixelRatio = 2;
        addTearDown(tester.view.reset);
        final db = await _seed();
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
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: screen.value(),
          ),
        ));
        for (var n = 0; n < 15; n++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        final semantics = tester.ensureSemantics();
        await tester.pump();
        for (final rule in [labeledTapTargetGuideline, const MinimumTapTargetGuideline(size: Size(40, 32), link: '')]) {
          final result = await rule.evaluate(tester);
          if (!result.passed) problems.add(result.reason!);
        }
        semantics.dispose();
        if (shots) {
          final name = '${screen.key}_$label'.replaceAll(RegExp('[ ,]+'), '_');
          await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/$name.png'));
        }
        // Everything further down the page as well.
        final list = find.byType(Scrollable).hitTestable();
        if (list.evaluate().isNotEmpty) {
          for (var n = 0; n < 6; n++) {
            await tester.dragFrom(Offset(size.width / 2, size.height * .7), const Offset(0, -400));
            await tester.pump(const Duration(milliseconds: 300));
            if (shots && n == 1) {
              final name = '${screen.key}_${label}_down'.replaceAll(RegExp('[ ,]+'), '_');
              await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/$name.png'));
            }
          }
        }
        FlutterError.onError = report;
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 20));
        await db.close();
        expect(problems, isEmpty);
      });
    }
  }
}
