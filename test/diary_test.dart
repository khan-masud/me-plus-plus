import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tod/core/database/app_database.dart';
import 'package:tod/core/database/database_provider.dart';
import 'package:tod/features/diary/presentation/screens/diary_editor_screen.dart';
import 'package:tod/features/diary/presentation/screens/diary_screen.dart';

import 'support/test_database.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  final now = DateTime.now();
  late AppDatabase db;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({'user_pin_hash': 'x', 'user_pin_salt': 'y'});
    db = memoryDatabase();
  });

  Future<void> open(WidgetTester tester, Widget screen) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen)),
              child: const Text('home'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('home'));
    await tester.pumpAndSettle();
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
    await db.close();
  }

  for (final how in ['check button', 'back button']) {
    testWidgets('$how saves a new entry once and closes one screen', (tester) async {
      await open(tester, const DiaryEditorScreen());
      await tester.enterText(find.byType(TextField).last, 'Dear diary');
      if (how == 'check button') {
        await tester.tap(find.byTooltip('Save Diary Entry'));
      } else {
        await tester.pageBack();
      }
      await tester.pumpAndSettle();
      expect(find.text('home'), findsOneWidget);
      expect((await db.select(db.diaryEntries).get()).length, 1);
      await close(tester);
    });
  }

  testWidgets('text is saved while writing and closing updates the same row', (tester) async {
    await open(tester, const DiaryEditorScreen());
    await tester.enterText(find.byType(TextField).last, 'first');
    await tester.pump(const Duration(seconds: 3));
    expect((await db.select(db.diaryEntries).get()).single.content, 'first');
    await tester.enterText(find.byType(TextField).last, 'first second');
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect((await db.select(db.diaryEntries).get()).single.content, 'first second');
    await close(tester);
  });

  testWidgets('a locked entry hides its text and asks for the PIN', (tester) async {
    await db.addDiaryEntry(DiaryEntriesCompanion.insert(
      date: now,
      content: 'very private words',
      title: const Value('my secret'),
      isLocked: const Value(true),
      createdAt: now,
      updatedAt: now,
    ));
    await open(tester, const DiaryScreen());
    expect(find.textContaining('private'), findsNothing);
    expect(find.textContaining('secret'), findsNothing);
    await tester.tap(find.text('Locked entry'));
    await tester.pumpAndSettle();
    expect(find.text('Confirm it is you'), findsOneWidget);
    await close(tester);
  });

  testWidgets('the mood is saved, and can be taken back', (tester) async {
    await open(tester, const DiaryEditorScreen());
    await tester.enterText(find.byType(TextField).last, 'A long walk');
    await tester.tap(find.byTooltip('Great'));
    await tester.pageBack();
    await tester.pumpAndSettle();
    final entry = (await db.select(db.diaryEntries).get()).single;
    expect(entry.mood, 5);

    await open(tester, DiaryEditorScreen(entry: entry));
    await tester.tap(find.byTooltip('Great'));
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect((await db.select(db.diaryEntries).get()).single.mood, isNull);
  });
}
