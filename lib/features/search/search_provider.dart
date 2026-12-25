import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/app_database.dart';
import '../../core/database/database_provider.dart';

class SearchResults {
  const SearchResults({
    this.todos = const [],
    this.notes = const [],
    this.transactions = const [],
    this.routines = const [],
    this.habits = const [],
    this.debts = const [],
    this.links = const [],
    this.diary = const [],
    this.birthdays = const [],
  });

  final List<Todo> todos;
  final List<Note> notes;
  final List<Transaction> transactions;
  final List<Routine> routines;
  final List<Habit> habits;
  final List<Debt> debts;
  final List<Link> links;
  final List<DiaryEntry> diary;
  final List<Birthday> birthdays;

  bool get isEmpty => [todos, notes, transactions, routines, habits, debts, links, diary, birthdays]
      .every((list) => list.isEmpty);
}

/// Finds rows that contain every word of [query]. Locked diary entries are
/// left out, because even a match would tell what is in them.
Future<SearchResults> searchEverything(AppDatabase db, String query, {int perKind = 20}) async {
  final words = query.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (words.isEmpty) return const SearchResults();

  final patterns = [for (final w in words) '%${w.replaceAllMapped(RegExp(r'[\\%_]'), (m) => '\\${m[0]}')}%'];
  Expression<bool> matches(List<GeneratedColumn<String>> columns) => Expression.and([
        for (final p in patterns) Expression.or([for (final c in columns) c.like(p, escapeChar: '\\')]),
      ]);

  final todos = await (db.select(db.todos)
        ..where((t) => matches([t.title, t.description, t.tags]))
        ..orderBy([(t) => OrderingTerm.asc(t.isCompleted), (t) => OrderingTerm.desc(t.updatedAt)])
        ..limit(perKind))
      .get();
  final notes = await (db.select(db.notes)
        ..where((n) => matches([n.title, n.content, n.folder]))
        ..orderBy([(n) => OrderingTerm.desc(n.updatedAt)])
        ..limit(perKind))
      .get();
  final transactions = await (db.select(db.transactions)
        ..where((t) => matches([t.title, t.note, t.category]))
        ..orderBy([(t) => OrderingTerm.desc(t.date)])
        ..limit(perKind))
      .get();
  final routines = await (db.select(db.routines)
        ..where((r) => matches([r.title, r.description]))
        ..limit(perKind))
      .get();
  final habits = await (db.select(db.habits)
        ..where((h) => matches([h.title]))
        ..limit(perKind))
      .get();
  final debts = await (db.select(db.debts)
        ..where((d) => matches([d.personName, d.note, d.phone]))
        ..orderBy([(d) => OrderingTerm.asc(d.isSettled), (d) => OrderingTerm.desc(d.createdAt)])
        ..limit(perKind))
      .get();
  final links = await (db.select(db.links)
        ..where((l) => matches([l.title, l.url, l.note, l.tags, l.description]))
        ..orderBy([(l) => OrderingTerm.desc(l.createdAt)])
        ..limit(perKind))
      .get();
  final diary = await (db.select(db.diaryEntries)
        ..where((d) => d.isLocked.equals(false) & matches([d.title, d.content, d.tags, d.location]))
        ..orderBy([(d) => OrderingTerm.desc(d.date)])
        ..limit(perKind))
      .get();
  final birthdays = await (db.select(db.birthdays)
        ..where((b) => matches([b.personName, b.note]))
        ..limit(perKind))
      .get();
  return SearchResults(
    todos: todos,
    notes: notes,
    transactions: transactions,
    routines: routines,
    habits: habits,
    debts: debts,
    links: links,
    diary: diary,
    birthdays: birthdays,
  );
}

final searchResultsProvider = FutureProvider.autoDispose.family<SearchResults, String>((ref, query) async {
  // Typing goes on: only the text that stays for a moment is looked up.
  var gone = false;
  ref.onDispose(() => gone = true);
  await Future<void>.delayed(const Duration(milliseconds: 200));
  if (gone) return const SearchResults();
  return searchEverything(ref.watch(databaseProvider), query);
});
