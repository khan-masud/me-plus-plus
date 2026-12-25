import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tod/core/database/app_database.dart';
import 'package:tod/core/database/database_provider.dart';
import 'package:tod/core/services/unused_images.dart';
import 'package:tod/core/theme/app_theme.dart';
import 'package:tod/core/widgets/form_sheet.dart';
import 'package:tod/core/widgets/task_checkbox.dart';
import 'package:tod/features/habits/data/habits_provider.dart';
import 'package:tod/features/links/data/link_metadata_service.dart';
import 'package:tod/features/notes/presentation/screens/note_editor_screen.dart';
import 'package:tod/features/pomodoro/data/focus_timer.dart';
import 'package:tod/features/routine/data/routine_provider.dart';
import 'package:tod/features/routine/presentation/widgets/routine_sheets.dart';
import 'package:tod/features/stopwatch/data/stopwatch_provider.dart';
import 'package:tod/features/todo/data/due.dart';
import 'package:tod/features/todo/presentation/screens/todo_screen.dart';

import 'support/test_database.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  DateTime day(int offset) => DateTime(now.year, now.month, now.day + offset);
  late AppDatabase db;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = memoryDatabase();
  });

  Future<int> addTodo(String title, {DateTime? due, int priority = 0}) => db.addTodo(TodosCompanion.insert(
        title: title,
        dueDate: Value(due),
        priority: Value(priority),
        createdAt: now,
        updatedAt: now,
      ));

  Future<void> show(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(412, 900) * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: MaterialApp(theme: AppTheme.light(), home: home),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
    await db.close();
  }

  group('due dates', () {
    Todo todo(DateTime? due, {bool done = false}) => Todo(
          id: 1, title: 't', isCompleted: done, priority: 0, tags: '[]', sortOrder: 0,
          isRecurring: false, createdAt: now, updatedAt: now, dueDate: due);
    final noon = DateTime(2026, 3, 10, 12);

    test('a day without a time is only late the day after', () {
      expect(isOverdue(todo(DateTime(2026, 3, 10)), noon), isFalse);
      expect(isOverdue(todo(DateTime(2026, 3, 9)), noon), isTrue);
      expect(isOverdue(todo(DateTime(2026, 3, 10, 11)), noon), isTrue);
      expect(isOverdue(todo(DateTime(2026, 3, 9), done: true), noon), isFalse);
      expect(isDueByToday(todo(DateTime(2026, 3, 1)), noon), isTrue);
      expect(isDueByToday(todo(DateTime(2026, 3, 11)), noon), isFalse);
      expect(isDueByToday(todo(null), noon), isFalse);
    });

    test('labels', () {
      expect(dueLabel(DateTime(2026, 3, 10), noon), 'Today');
      expect(dueLabel(DateTime(2026, 3, 11, 18), noon), startsWith('Tomorrow, 6:00'));
      expect(dueLabel(DateTime(2025, 3, 11), noon), 'Mar 11, 2025');
    });
  });

  testWidgets('Today has overdue tasks, search looks everywhere and can be cleared', (tester) async {
    await addTodo('Late one', due: day(-3));
    await addTodo('Someday');
    await show(tester, const TodoScreen());
    expect(find.text('Late one'), findsOneWidget);
    expect(find.text('Someday'), findsNothing);

    await tester.enterText(find.byType(TextField), 'some');
    await tester.pumpAndSettle();
    expect(find.text('Someday'), findsOneWidget);
    expect(find.text('Late one'), findsNothing);
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    expect(find.text('some'), findsNothing);
    expect(find.text('Late one'), findsOneWidget);

    expect(tester.getSize(find.byType(TaskCheckbox).first).width, greaterThanOrEqualTo(44));
    await close(tester);
  });

  testWidgets('a task added in Today is due today, and keeps its subtasks apart', (tester) async {
    await show(tester, const TodoScreen());
    await tester.tap(find.text('New Task'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'What needs to be done?'), 'Trip');
    for (final name in ['one', 'two', 'three']) {
      await tester.ensureVisible(find.text('Add Item'));
      await tester.tap(find.text('Add Item'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Subtask item...').last, name);
    }
    await tester.ensureVisible(find.byTooltip('Remove subtask').first);
    await tester.tap(find.byTooltip('Remove subtask').first);
    await tester.pumpAndSettle();
    expect(find.text('two'), findsOneWidget);
    expect(find.text('one'), findsNothing);
    await tester.ensureVisible(find.text('Save'));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final todo = (await db.select(db.todos).get()).single;
    expect(todo.dueDate, today);
    final subTasks = await db.select(db.subTasks).get();
    expect([for (final s in subTasks) s.title], ['two', 'three']);
    await close(tester);
  });

  test('sorting a filtered list keeps the hidden tasks in place', () async {
    for (final t in ['a', 'b', 'c', 'd']) {
      await addTodo(t);
    }
    Todo named(List<Todo> all, String t) => all.firstWhere((x) => x.title == t);
    final all = await db.watchAllTodos().first;
    final start = [for (final t in all) t.title];
    final moved = named(all, start[0]);
    final target = named(all, start[2]);
    final ids = reorderTodos(all, moved, target, after: true);
    final names = [for (final id in ids) all.firstWhere((t) => t.id == id).title];
    expect(names, [start[1], start[2], start[0], start[3]]);
    await db.close();
  });

  group('streaks', () {
    final monday = DateTime(2026, 3, 9);
    DateTime d(int n) => DateTime(2026, 3, 9 + n);

    test('routine needs every step on every scheduled day', () {
      int streak(Map<DateTime, Set<int>> days, {Set<int> items = const {1, 2}, DateTime? on}) => routineStreak(
          weekdays: {1, 2, 3, 4, 5}, itemIds: items, completedByDay: days, today: on ?? d(2));
      expect(streak({d(0): {1, 2}, d(1): {1, 2}}), 2);
      expect(streak({d(0): {1, 2}, d(1): {1, 2}, d(2): {1}}), 2);
      expect(streak({d(0): {1, 2}, d(1): {1, 2}, d(2): {1, 2}}), 3);
      expect(streak({d(0): {1, 2}, d(1): {1}}), 0);
      // Over a weekend that is not scheduled.
      expect(streak({d(-3): {1, 2}, d(0): {1, 2}}, on: d(0)), 2);
      // Step 3 is new.
      expect(streak({d(0): {1, 2}, d(1): {1, 2}}, items: {1, 2, 3}), 2);
      expect(streak({}), 0);
    });

    test('habit counts weeks for a weekly goal', () {
      expect(habitStreak({d(0), d(1)}, targetPerWeek: 7, today: d(2)), 2);
      expect(habitStreak({d(0)}, targetPerWeek: 7, today: d(2)), 0);
      final twoWeeks = {d(-14), d(-12), d(-7), d(-3)};
      expect(habitStreak(twoWeeks, targetPerWeek: 2, today: monday), 2);
      expect(habitStreak({...twoWeeks, d(0), d(1)}, targetPerWeek: 2, today: d(2)), 3);
      expect(habitStreak(twoWeeks, targetPerWeek: 3, today: monday), 0);
    });
  });

  test('progress counts steps, not routines', () async {
    final id = await db.addRoutine(RoutinesCompanion.insert(
        title: 'Morning', days: const Value('1,2,3,4,5,6,7'), createdAt: now));
    final other = await db.addRoutine(
        RoutinesCompanion.insert(title: 'Never', days: Value('${now.weekday % 7 + 1}'), createdAt: now));
    final a = await db.addRoutineItem(RoutineItemsCompanion.insert(routineId: id, title: 'a'));
    await db.addRoutineItem(RoutineItemsCompanion.insert(routineId: id, title: 'b'));
    final b = await db.addRoutineItem(RoutineItemsCompanion.insert(routineId: other, title: 'c'));
    await db.markRoutineItemCompleted(a);
    await db.markRoutineItemCompleted(b);
    TestWidgetsFlutterBinding.ensureInitialized();
    final container = ProviderContainer(overrides: [databaseProvider.overrideWithValue(db)]);
    container.listen(todayRoutineProgressProvider, (_, __) {});
    await container.read(routinesProvider.future);
    await container.read(allRoutineItemsProvider.future);
    await container.read(todayCompletionsProvider.future);
    expect(container.read(todayRoutineProgressProvider).requireValue, (done: 1, total: 2));
    container.dispose();
    await db.close();
  });

  testWidgets('a routine needs a day and a step; editing keeps history', (tester) async {
    await show(
      tester,
      Builder(
        builder: (context) => Scaffold(
          body: TextButton(onPressed: () => showFormSheet<void>(context, const RoutineSheet()), child: const Text('go')),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Name, e.g. Morning routine'), 'Night');
    await tester.tap(find.text('Save'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Add at least one step'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.enterText(find.widgetWithText(TextField, 'e.g. Drink water'), 'Read');
    await tester.tap(find.text('Clear'));
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Choose at least one day'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.tap(find.text('Mon'));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final routine = (await db.getAllRoutines()).single;
    expect(routine.days, '1');
    await close(tester);
  });

  test('a deleted step comes back with its history', () async {
    final id = await db.addRoutine(RoutinesCompanion.insert(title: 'r', createdAt: now));
    final item = await db.addRoutineItem(RoutineItemsCompanion.insert(routineId: id, title: 'step'));
    await db.markRoutineItemCompleted(item);
    await db.deleteRoutineItem(item);
    expect(await db.watchRoutineItems(id).first, isEmpty);
    expect(await db.undoDelete('routine_item', item), isTrue);
    expect(await db.watchRoutineCompletions(id).first, hasLength(1));
    await db.deleteRoutineItem(item);
    await db.deleteRoutine(id);
    expect(await db.undoDelete('routine_item', item), isFalse);
    await db.close();
  });

  group('timers', () {
    late DateTime clock;
    ProviderContainer container() => ProviderContainer(overrides: [
          databaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(() => clock),
        ]);
    setUp(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      clock = DateTime(2026, 3, 9, 10);
    });
    Future<List<FocusSession>> sessions() => db.select(db.focusSessions).get();

    test('a focus session that ended while the app was closed is recorded once', () async {
      final todo = await addTodo('Write');
      var c = container();
      await c.read(focusTimerProvider.future);
      final timer = c.read(focusTimerProvider.notifier);
      await timer.setTarget(FocusTarget(title: 'Write', todoId: todo));
      await timer.start();
      clock = clock.add(const Duration(minutes: 10));
      await timer.pause();
      clock = clock.add(const Duration(hours: 1));
      await timer.start();
      c.dispose();

      clock = clock.add(const Duration(hours: 5));
      c = container();
      final s = await c.read(focusTimerProvider.future);
      expect(s.phase, FocusPhase.shortBreak);
      expect(s.sessions, 1);
      expect(s.finished, FocusPhase.focus);
      expect(s.isRunning, isFalse);
      final saved = (await sessions()).single;
      expect(saved.durationSeconds, 25 * 60);
      expect(saved.todoId, todo);
      expect(saved.endTime, DateTime(2026, 3, 9, 11, 25));
      c.dispose();
      c = container();
      await c.read(focusTimerProvider.future);
      expect(await sessions(), hasLength(1));
      c.dispose();
      await db.close();
    });

    test('skipping is not a completed session, but its time is kept', () async {
      final c = container();
      await c.read(focusTimerProvider.future);
      final timer = c.read(focusTimerProvider.notifier);
      await timer.start();
      clock = clock.add(const Duration(minutes: 3));
      await timer.skip();
      final s = c.read(focusTimerProvider).requireValue;
      expect((s.sessions, s.phase), (0, FocusPhase.shortBreak));
      expect((await sessions()).single.durationSeconds, 180);
      await timer.start();
      await timer.skip();
      expect(await sessions(), hasLength(1), reason: 'breaks are not focus time');
      c.dispose();
      await db.close();
    });

    test('stopwatch counts each run once', () async {
      final c = container();
      await c.read(stopwatchProvider.future);
      final watch = c.read(stopwatchProvider.notifier);
      await watch.start();
      clock = clock.add(const Duration(seconds: 60));
      await watch.stop();
      await watch.start();
      clock = clock.add(const Duration(seconds: 30));
      await watch.stop();
      expect(c.read(stopwatchProvider).requireValue.elapsed(clock), const Duration(seconds: 90));
      expect([for (final s in await sessions()) s.durationSeconds], [60, 30]);
      c.dispose();
      await db.close();
    });
  });

  testWidgets('a note is saved while typing, once', (tester) async {
    await show(tester, const NoteEditorScreen(folder: 'Work'));
    final content = find.byType(TextField).at(1);
    await tester.enterText(content, 'See [the docs](https://x.y) for more');
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    var notes = await db.select(db.notes).get();
    expect(notes.single.title, 'See the docs for more');
    expect(notes.single.folder, 'Work');
    await tester.enterText(content, '![Image](file:///a.jpg)');
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    notes = await db.select(db.notes).get();
    expect(notes.single.title, 'Untitled');
    await close(tester);
  });

  test('links', () {
    expect(LinkMetadataService.normalizeUrl(' example.com:443/a '), 'https://example.com:443/a');
    expect(LinkMetadataService.normalizeUrl('mailto:a@b.c'), 'mailto:a@b.c');
    expect(LinkMetadataService.normalizeUrl('HTTPS://X.com'), 'HTTPS://X.com');
    expect(LinkMetadataService.extractMetaTag('<meta content="Don\'t" property="og:title">', 'og:title'), "Don't");
    expect(LinkMetadataService.extractMetaTag("<meta name='description' content='a \"b\"'>", 'description'), 'a "b"');
  });

  test('only images without a reference are deleted', () async {
    final root = Directory.systemTemp.createTempSync();
    File add(String name) => File(p.join(root.path, 'note_images', name))
      ..createSync(recursive: true)
      ..setLastModifiedSync(now.subtract(const Duration(days: 3)));
    final used = add('used.jpg');
    final trashed = add('trashed.jpg');
    final orphan = add('orphan.jpg');
    final fresh = File(p.join(root.path, 'note_images', 'fresh.jpg'))..createSync();
    await db.addNote(NotesCompanion.insert(
        title: 'n', content: const Value('![](file:///x/used.jpg)'), createdAt: now, updatedAt: now));
    final id = await db.addNote(NotesCompanion.insert(
        title: 'n', content: const Value('![](file:///x/trashed.jpg)'), createdAt: now, updatedAt: now));
    await db.deleteNote(id);
    expect(await deleteUnusedImages(db, root: root), 1);
    expect([used, trashed, orphan, fresh].map((f) => f.existsSync()), [true, true, false, true]);
    root.deleteSync(recursive: true);
    await db.close();
  });
}
