import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tod/core/database/app_database.dart';
import 'package:tod/core/database/database_provider.dart';
import 'package:tod/core/services/home_widget.dart';
import 'package:tod/features/onboarding/onboarding_screen.dart';
import 'package:tod/features/search/search_provider.dart';
import 'package:tod/features/search/search_screen.dart';

import 'support/test_database.dart';

void main() {
  final now = DateTime(2026, 5, 10, 9);
  late AppDatabase db;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = memoryDatabase();
  });
  tearDown(() => db.close());

  Future<int> todo(String title, {DateTime? due, bool done = false}) => db.addTodo(TodosCompanion.insert(
      title: title, dueDate: Value(due), isCompleted: Value(done), createdAt: now, updatedAt: now));

  test('search needs every word and treats % as a character', () async {
    await todo('Pay the electricity bill');
    await todo('Pay the rent, 50% now');
    await db.addNote(NotesCompanion.insert(
        title: 'House', content: const Value('The electricity bill is due'), createdAt: now, updatedAt: now));

    final r = await searchEverything(db, ' BILL electric ');
    expect(r.todos.single.title, 'Pay the electricity bill');
    expect(r.notes.single.title, 'House');
    expect((await searchEverything(db, '50%')).todos.single.title, contains('rent'));
    expect((await searchEverything(db, 'y%b')).isEmpty, isTrue);
    expect((await searchEverything(db, '  ')).isEmpty, isTrue);
  });

  test('locked diary entries are not found', () async {
    for (final locked in [true, false]) {
      await db.addDiaryEntry(DiaryEntriesCompanion.insert(
          date: now, content: 'a secret plan', isLocked: Value(locked), createdAt: now, updatedAt: now));
    }
    final r = await searchEverything(db, 'secret');
    expect(r.diary.single.isLocked, isFalse);
  });

  test('the widget gets open tasks in order and no titles behind a lock', () async {
    await todo('Later', due: DateTime(2026, 5, 11, 8, 5));
    await todo('Whole day', due: DateTime(2026, 5, 10));
    await todo('Done', due: DateTime(2026, 5, 10), done: true);
    await todo('No date');
    await todo('Far away', due: DateTime(2026, 7));
    final todos = await db.select(db.todos).get();

    expect(homeWidgetData(todos, now: now, private: false)['tasks'], [
      {'title': 'Whole day', 'time': '', 'day': '2026-05-10'},
      {'title': 'Later', 'time': '08:05', 'day': '2026-05-11'},
    ]);
    final hidden = homeWidgetData(todos, now: now, private: true);
    expect(hidden.toString(), isNot(contains('Whole day')));
    expect((hidden['tasks'] as List).length, 2);
  });

  testWidgets('results appear while typing', (tester) async {
    await todo('Buy mangoes');
    await tester.pumpWidget(ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: const MaterialApp(home: SearchScreen()),
    ));
    await tester.enterText(find.byType(TextField), 'mang');
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('Buy mangoes'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'mangx');
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('Nothing found'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('the welcome screen saves the name once', (tester) async {
    var done = false;
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(home: OnboardingScreen(onDone: () => done = true)),
    ));
    await tester.enterText(find.byType(TextField), 'Rima');
    await tester.tap(find.text('Start'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(done, isTrue);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('profile_name'), 'Rima');
    expect(prefs.getBool('onboarding_done'), isTrue);
  });
}
