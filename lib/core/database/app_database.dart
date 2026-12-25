import 'dart:convert';
import 'package:drift/drift.dart';
import '../utils/money.dart';
import '../utils/recurrence.dart';
import 'connection/connection.dart' as conn;

part 'app_database.g.dart';

// ==================== TODOS ====================
class Todos extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text().withLength(min: 1, max: 500)();
  TextColumn get description => text().nullable()();
  DateTimeColumn get dueDate => dateTime().nullable()();
  BoolColumn get isCompleted => boolean().withDefault(const Constant(false))();
  IntColumn get priority => integer().withDefault(const Constant(0))(); // 0=none,1=low,2=medium,3=high
  TextColumn get category => text().nullable()();
  
  // New features for advanced task management
  TextColumn get tags => text().withDefault(const Constant('[]'))(); // Store as JSON list
  DateTimeColumn get remindAt => dateTime().nullable()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  BoolColumn get isRecurring => boolean().withDefault(const Constant(false))();
  TextColumn get recurringPattern => text().nullable()(); // 'daily', 'weekdays', 'weekly', 'monthly'
  // Occurrence spawned when this recurring task was completed.
  IntColumn get nextOccurrenceId => integer().nullable()();

  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
}

class SubTasks extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get todoId => integer().references(Todos, #id)();
  TextColumn get title => text().withLength(min: 1, max: 500)();
  BoolColumn get isCompleted => boolean().withDefault(const Constant(false))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime()();
}

class FocusSessions extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get todoId => integer().nullable().references(Todos, #id)();
  IntColumn get routineItemId => integer().nullable().references(RoutineItems, #id)();
  TextColumn get sessionType => text().withDefault(const Constant('pomodoro'))(); // 'pomodoro' or 'stopwatch'
  IntColumn get durationSeconds => integer()();
  DateTimeColumn get startTime => dateTime()();  DateTimeColumn get endTime => dateTime()();
}
// ==================== NOTES ====================
class Notes extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text().withLength(min: 1, max: 500)();
  TextColumn get content => text().withDefault(const Constant(''))();
  TextColumn get folder => text().nullable()();
  BoolColumn get isPinned => boolean().withDefault(const Constant(false))();
  IntColumn get colorIndex => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
}

class NoteVersions extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get noteId => integer().references(Notes, #id, onDelete: KeyAction.cascade)();
  TextColumn get title => text().withLength(min: 1, max: 500)();
  TextColumn get content => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt => dateTime()();
}

// ==================== ROUTINES ====================
class Routines extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text()();
  TextColumn get description => text().nullable()();
  IntColumn get priority => integer().withDefault(const Constant(2))(); // 1=low,2=medium,3=high
  TextColumn get days => text().withDefault(const Constant('1,2,3,4,5'))(); // 1=Mon..7=Sun
  TextColumn get reminderTime => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
}

class RoutineItems extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get routineId => integer().references(Routines, #id)();
  TextColumn get title => text()();
  TextColumn get startTime => text().nullable()(); // "HH:mm"
  TextColumn get endTime => text().nullable()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  IntColumn get priority => integer().withDefault(const Constant(0))(); // 0=none,1=low,2=medium,3=high
}

class RoutineSubTasks extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get routineItemId => integer().references(RoutineItems, #id)();
  TextColumn get title => text().withLength(min: 1, max: 500)();
  BoolColumn get isCompleted => boolean().withDefault(const Constant(false))();
  // Day the subtask was ticked; the tick only counts on that day.
  DateTimeColumn get completedOn => dateTime().nullable()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime()();
}

class RoutineCompletions extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get routineItemId => integer().references(RoutineItems, #id)();
  DateTimeColumn get completedDate => dateTime()(); // The date this was completed
  BoolColumn get isCompleted => boolean().withDefault(const Constant(true))();
}

// ==================== WALLETS ====================
class Wallets extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 100)();
  TextColumn get icon => text().withDefault(const Constant('account_balance_wallet'))();
  TextColumn get color => text().withDefault(const Constant('primary'))();
  RealColumn get initialBalance => real().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime()();
}

// ==================== TRANSACTIONS ====================
class Transactions extends Table {
  IntColumn get id => integer().autoIncrement()();
  RealColumn get amount => real()();
  TextColumn get type => text()(); // 'income' or 'expense'
  TextColumn get title => text().withLength(min: 1, max: 500)();
  TextColumn get category => text()();
  TextColumn get note => text().nullable()();
  DateTimeColumn get date => dateTime()();
  BoolColumn get isRecurring => boolean().withDefault(const Constant(false))();
  TextColumn get recurringPattern => text().nullable()(); // 'daily', 'weekly', 'monthly', 'yearly'
  IntColumn get walletId => integer().nullable()(); // Link to Wallets table
  IntColumn get recurringRuleId => integer().nullable()();
  TextColumn get receiptPath => text().nullable()(); // relative to app documents
  DateTimeColumn get createdAt => dateTime()();
}

/// One row per recurring series. Generated transactions point back to it.
class RecurringRules extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text().withLength(min: 1, max: 500)();
  RealColumn get amount => real()();
  TextColumn get type => text()();
  TextColumn get category => text()();
  TextColumn get note => text().nullable()();
  IntColumn get walletId => integer().nullable()();
  TextColumn get pattern => text()();
  DateTimeColumn get anchorDate => dateTime()();
  DateTimeColumn get nextDate => dateTime()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt => dateTime()();
}

/// Money moved between two wallets; neither income nor expense.
class WalletTransfers extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get fromWalletId => integer().nullable()();
  IntColumn get toWalletId => integer().nullable()();
  RealColumn get amount => real()();
  TextColumn get note => text().nullable()();
  DateTimeColumn get date => dateTime()();
  DateTimeColumn get createdAt => dateTime()();
}

class CustomCategories extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 60)();
  TextColumn get type => text()(); // 'income' or 'expense'
  DateTimeColumn get createdAt => dateTime()();
}

/// Deleted items, kept as raw rows so they can be put back unchanged.
class TrashItems extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get entityType => text()();
  IntColumn get entityId => integer()();
  TextColumn get title => text()();
  TextColumn get payload => text()(); // {"table": [row, ...]}
  DateTimeColumn get deletedAt => dateTime()();
}

// ==================== MONTHLY BUDGETS ====================
class MonthlyBudgets extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get month => text()(); // "2026-03"
  RealColumn get budgetAmount => real()();
}

class CategoryBudgets extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get month => text()(); // "2026-03"
  TextColumn get category => text()();
  RealColumn get budgetAmount => real()();
}

// ==================== LINK FOLDERS ====================
class LinkFolders extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 100)();
  TextColumn get emoji => text().withDefault(const Constant('📁'))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime()();
}

// ==================== LINKS ====================
class Links extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text().withLength(min: 1, max: 500)();
  TextColumn get url => text()();
  TextColumn get category => text().nullable()();
  TextColumn get note => text().nullable()();
  BoolColumn get isFavorite => boolean().withDefault(const Constant(false))();
  BoolColumn get isRead => boolean().withDefault(const Constant(false))();
  TextColumn get previewImageUrl => text().nullable()();
  TextColumn get description => text().nullable()();
  IntColumn get folderId => integer().nullable().references(LinkFolders, #id)();
  TextColumn get tags => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
}

// ==================== HABITS ====================
class Habits extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text().withLength(min: 1, max: 200)();
  TextColumn get emoji => text().withDefault(const Constant('🎯'))();
  IntColumn get targetDaysPerWeek => integer().withDefault(const Constant(7))();
  TextColumn get color => text().withDefault(const Constant('primary'))();
  TextColumn get reminderTime => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
}

class HabitCompletions extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get habitId => integer().references(Habits, #id)();
  DateTimeColumn get completedDate => dateTime()();
}

// ==================== DEBTS ====================
class Debts extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get personName => text().withLength(min: 1, max: 200)();
  RealColumn get amount => real()();
  RealColumn get paidAmount => real().withDefault(const Constant(0))();
  TextColumn get type => text()(); // 'given' (I lent) or 'taken' (I borrowed)
  TextColumn get note => text().nullable()();
  TextColumn get phone => text().nullable()();
  DateTimeColumn get dueDate => dateTime().nullable()();
  BoolColumn get isSettled => boolean().withDefault(const Constant(false))();
  BoolColumn get linkedToWallet => boolean().withDefault(const Constant(false))();
  IntColumn get linkedTransactionId => integer().nullable()();
  IntColumn get settlementTransactionId => integer().nullable()();
  IntColumn get settlementPaymentId => integer().nullable()();
  IntColumn get walletId => integer().nullable()(); // Link to Wallets table
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
}

class DebtPayments extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get debtId => integer().references(Debts, #id)();
  RealColumn get amount => real()();
  TextColumn get note => text().nullable()();
  DateTimeColumn get paidAt => dateTime()();
  IntColumn get linkedTransactionId => integer().nullable()();
  IntColumn get walletId => integer().nullable()(); // Link to Wallets table
}

// ==================== BIRTHDAYS ====================
class Birthdays extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get personName => text().withLength(min: 1, max: 200)();
  TextColumn get phone => text().nullable()();
  TextColumn get note => text().nullable()();
  DateTimeColumn get dateOfBirth => dateTime()();
  BoolColumn get remindDayBefore => boolean().withDefault(const Constant(true))();
  BoolColumn get remindOnDay => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
}

// ==================== CONTACT LIST ====================
class ContactEntries extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get displayName => text().withLength(min: 1, max: 200)();
  TextColumn get phone => text().withLength(min: 1, max: 80)();
  TextColumn get normalizedPhone => text().withLength(min: 1, max: 80)();
  TextColumn get source => text().withDefault(const Constant('manual'))(); // manual or phone
  TextColumn get externalContactId => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
}

// ==================== DIARY / JOURNAL ====================
class DiaryEntries extends Table {
  IntColumn get id => integer().autoIncrement()();
  DateTimeColumn get date => dateTime()(); // normalized entry date
  TextColumn get title => text().nullable()();
  TextColumn get content => text()();
  IntColumn get mood => integer().nullable()(); // 1 (awful) to 5 (great)
  TextColumn get weather => text().nullable()(); // 'sunny', 'rainy', 'cloudy', 'clear_night'
  TextColumn get location => text().nullable()();
  TextColumn get tags => text().nullable()(); // comma-separated tags
  TextColumn get templateType => text().nullable()(); // 'standup', 'evening_review', 'strategy', 'freeform'
  BoolColumn get isFavorite => boolean().withDefault(const Constant(false))();
  BoolColumn get isLocked => boolean().withDefault(const Constant(false))();
  IntColumn get wordCount => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
}

// ==================== DATABASE ====================
@DriftDatabase(tables: [
  Todos, SubTasks, FocusSessions, 
  Notes, NoteVersions, Routines, RoutineItems, RoutineSubTasks, RoutineCompletions,
  Wallets, Transactions, MonthlyBudgets, CategoryBudgets, LinkFolders, Links, Habits, HabitCompletions,
  Debts, DebtPayments,
  Birthdays, ContactEntries,
  DiaryEntries,
  RecurringRules, WalletTransfers, CustomCategories, TrashItems,
])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(conn.connect());

  /// Opens on a caller-supplied executor; used by tests.
  AppDatabase.forExecutor(super.e);

  @override
  int get schemaVersion => 21;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
      // Only once: wallets the user deleted must not come back.
      if (details.wasCreated || (details.hadUpgrade && details.versionBefore! < 17)) await ensureDefaultWallets();
    },
    onCreate: (m) async {
      await m.createAll();
      await _createIndexes();
    },
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        await m.createTable(transactions);
        await m.createTable(monthlyBudgets);
      }
      if (from < 3) {
        await m.createTable(links);
        await m.createTable(habits);
        await m.createTable(habitCompletions);
      }
      if (from < 4) {
        // Ignore as the column is removed in schema 5
      }
      if (from < 5) {
        await m.createTable(subTasks);
        await m.createTable(focusSessions);
        await _addColumn(m, todos, todos.tags);
        await _addColumn(m, todos, todos.remindAt);
        await _addColumn(m, todos, todos.sortOrder);
      }
      if (from < 6) {
        await _addColumn(m, routineItems, routineItems.priority);
        await _addColumn(m, focusSessions, focusSessions.routineItemId);
      }
      if (from < 7) {
        await m.createTable(routineSubTasks);
      }
      if (from < 8) {
        await m.createTable(debts);
        await m.createTable(debtPayments);
      }
      if (from < 9) {
        await _addColumn(m, routines, routines.reminderTime);
        await _addColumn(m, habits, habits.reminderTime);
        await _addColumn(m, transactions, transactions.isRecurring);
        await _addColumn(m, transactions, transactions.recurringPattern);
      }
      if (from < 10) {
        await m.createTable(linkFolders);
      }
      if (from < 11) {
        await _addColumn(m, routines, routines.priority);
      }
      if (from < 12) {
        await m.createTable(birthdays);
        await m.createTable(contactEntries);
      }
      if (from < 13) {
        await _addColumn(m, debts, debts.linkedToWallet);
        await _addColumn(m, debts, debts.linkedTransactionId);
        await _addColumn(m, debts, debts.settlementTransactionId);
      }
      if (from < 14) {
        await _addColumn(m, debtPayments, debtPayments.linkedTransactionId);
      }
      if (from < 15) {
        await m.createTable(noteVersions);
      }
      if (from < 16) {
        await _addColumn(m, todos, todos.isRecurring);
        await _addColumn(m, todos, todos.recurringPattern);
      }
      if (from < 17) {
        await m.createTable(wallets);
        await m.createTable(categoryBudgets);
        await _addColumn(m, transactions, transactions.walletId);
        await _addColumn(m, debts, debts.walletId);
        await _addColumn(m, debtPayments, debtPayments.walletId);
      }
      if (from < 18) {
        await _addColumn(m, links, links.isRead);
        await _addColumn(m, links, links.previewImageUrl);
        await _addColumn(m, links, links.description);
        await _addColumn(m, links, links.folderId);
        await _addColumn(m, links, links.tags);
      }
      if (from < 19) {
        await m.createTable(diaryEntries);
      }
      if (from < 21 && from >= 19) {
        await _addColumn(m, diaryEntries, diaryEntries.mood);
      }
      if (from < 20) {
        await m.createTable(recurringRules);
        await m.createTable(walletTransfers);
        await m.createTable(customCategories);
        await m.createTable(trashItems);
        // Covers this version's new columns and any that an earlier upgrade
        // step forgot (routine_completions.is_completed, for one).
        for (final table in allTables) {
          for (final column in table.$columns) {
            await _addColumn(m, table, column);
          }
        }
        await _createIndexes();
        await repairImportedData();
      }
    },
  );

  /// Tables created during an upgrade already have the newest columns, so a
  /// later step must not add them a second time.
  Future<void> _addColumn(Migrator m, TableInfo table, GeneratedColumn column) async {
    final info = await customSelect('PRAGMA table_info("${table.actualTableName}")').get();
    if (info.any((row) => row.data['name'] == column.name)) return;
    await m.addColumn(table, column);
  }

  Future<void> _createIndexes() async {
    const indexes = {
      'idx_sub_tasks_todo': 'sub_tasks(todo_id)',
      'idx_todos_due': 'todos(due_date)',
      'idx_note_versions_note': 'note_versions(note_id)',
      'idx_routine_items_routine': 'routine_items(routine_id)',
      'idx_routine_sub_tasks_item': 'routine_sub_tasks(routine_item_id)',
      'idx_routine_completions_item': 'routine_completions(routine_item_id, completed_date)',
      'idx_habit_completions_habit': 'habit_completions(habit_id, completed_date)',
      'idx_transactions_date': 'transactions(date)',
      'idx_transactions_wallet': 'transactions(wallet_id)',
      'idx_debt_payments_debt': 'debt_payments(debt_id)',
      'idx_contacts_phone': 'contact_entries(normalized_phone)',
      'idx_diary_date': 'diary_entries(date)',
    };
    for (final e in indexes.entries) {
      await customStatement('CREATE INDEX IF NOT EXISTS ${e.key} ON ${e.value}');
    }
  }

  /// Brings rows written by older versions (a schema upgrade or an old backup)
  /// in line with the current rules. Safe to run more than once.
  Future<void> repairImportedData() async {
    const orphans = {
      'sub_tasks': ('todo_id', 'todos'),
      'note_versions': ('note_id', 'notes'),
      'routine_items': ('routine_id', 'routines'),
      'routine_sub_tasks': ('routine_item_id', 'routine_items'),
      'routine_completions': ('routine_item_id', 'routine_items'),
      'habit_completions': ('habit_id', 'habits'),
      'debt_payments': ('debt_id', 'debts'),
    };
    for (final e in orphans.entries) {
      final (column, parent) = e.value;
      await customStatement('DELETE FROM ${e.key} WHERE $column NOT IN (SELECT id FROM $parent)');
    }
    await customStatement('UPDATE focus_sessions SET todo_id = NULL WHERE todo_id NOT IN (SELECT id FROM todos)');
    await customStatement(
        'UPDATE focus_sessions SET routine_item_id = NULL WHERE routine_item_id NOT IN (SELECT id FROM routine_items)');
    await customStatement('UPDATE links SET folder_id = NULL WHERE folder_id NOT IN (SELECT id FROM link_folders)');
    for (final table in ['transactions', 'debts', 'debt_payments']) {
      await customStatement('UPDATE $table SET wallet_id = NULL WHERE wallet_id NOT IN (SELECT id FROM wallets)');
    }
    await _createRulesForLegacyRecurring();
    await _createPaymentsForLegacySettlements();
  }

  /// "Settle" used to flip a flag without recording the final payment, which
  /// left settled debts showing an amount still due.
  Future<void> _createPaymentsForLegacySettlements() async {
    final settled = await (select(debts)..where((d) => d.isSettled.equals(true))).get();
    for (final d in settled) {
      final remaining = d.amount - d.paidAmount;
      if (remaining <= 0.005) continue;
      final paymentId = await into(debtPayments).insert(DebtPaymentsCompanion.insert(
        debtId: d.id,
        amount: remaining,
        note: const Value('Settled'),
        paidAt: d.updatedAt,
        walletId: Value(d.walletId),
        linkedTransactionId: Value(d.settlementTransactionId),
      ));
      await (update(debts)..where((x) => x.id.equals(d.id))).write(DebtsCompanion(
        paidAmount: Value(d.amount),
        settlementPaymentId: Value(paymentId),
        settlementTransactionId: const Value(null),
      ));
    }
  }

  /// Older versions had no rule row: a series was "all rows with the same
  /// title, category, type, amount and pattern".
  Future<void> _createRulesForLegacyRecurring() async {
    final legacy = await (select(transactions)
          ..where((t) => t.isRecurring.equals(true) & t.recurringPattern.isNotNull() & t.recurringRuleId.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.date)]))
        .get();
    final groups = <String, List<Transaction>>{};
    for (final t in legacy) {
      groups.putIfAbsent('${t.title}|${t.category}|${t.type}|${t.amount}|${t.recurringPattern}', () => []).add(t);
    }
    for (final group in groups.values) {
      final latest = group.last;
      final anchor = group.first.date;
      final ruleId = await into(recurringRules).insert(RecurringRulesCompanion.insert(
        title: latest.title,
        amount: latest.amount,
        type: latest.type,
        category: latest.category,
        note: Value(latest.note),
        walletId: Value(latest.walletId),
        pattern: latest.recurringPattern!,
        anchorDate: anchor,
        nextDate: nextOccurrence(latest.date, latest.recurringPattern!, anchor: anchor),
        createdAt: DateTime.now(),
      ));
      await (update(transactions)..where((t) => t.id.isIn(group.map((g) => g.id))))
          .write(TransactionsCompanion(recurringRuleId: Value(ruleId)));
    }
  }

  // === TRASH ===
  static const trashRetention = Duration(days: 30);

  Stream<List<TrashItem>> watchTrash() =>
      (select(trashItems)..orderBy([(t) => OrderingTerm.desc(t.deletedAt), (t) => OrderingTerm.desc(t.id)])).watch();

  Future<List<Map<String, Object?>>> _rawRows(String table, String where) async =>
      (await customSelect('SELECT * FROM "$table" WHERE $where').get()).map((r) => r.data).toList();

  /// [sources] maps a table to the filter that selects the rows to keep,
  /// parents before children.
  Future<int> _trash(String type, int id, String title, Map<String, String> sources) async {
    final payload = <String, Object?>{};
    for (final e in sources.entries) {
      payload[e.key] = await _rawRows(e.key, e.value);
    }
    return into(trashItems).insert(TrashItemsCompanion.insert(
      entityType: type,
      entityId: id,
      title: title,
      payload: jsonEncode(payload),
      deletedAt: DateTime.now(),
    ));
  }

  Future<bool> restoreFromTrash(int trashId) => transaction(() async {
        final item = await (select(trashItems)..where((t) => t.id.equals(trashId))).getSingleOrNull();
        if (item == null) return false;
        final payload = jsonDecode(item.payload) as Map<String, dynamic>;
        if (item.entityType == 'routine_item') {
          final routineId = ((payload['routine_items'] as List).first as Map)['routine_id'] as int;
          final parent = await (select(routines)..where((r) => r.id.equals(routineId))).getSingleOrNull();
          if (parent == null) return false;
        }
        for (final e in payload.entries) {
          for (final raw in e.value as List) {
            final row = Map<String, Object?>.from(raw as Map);
            await _dropMissingReference(row, 'folder_id', 'link_folders');
            await _dropMissingReference(row, 'wallet_id', 'wallets');
            if (e.key == 'focus_sessions') await _dropMissingReference(row, 'routine_item_id', 'routine_items');
            await insertRawRow(e.key, row);
          }
        }
        await (delete(trashItems)..where((t) => t.id.equals(trashId))).go();
        return true;
      });

  /// Puts back the most recently deleted copy of an item; backs "Undo".
  Future<bool> undoDelete(String type, int entityId) async {
    final item = await (select(trashItems)
          ..where((t) => t.entityType.equals(type) & t.entityId.equals(entityId))
          ..orderBy([(t) => OrderingTerm.desc(t.id)])
          ..limit(1))
        .getSingleOrNull();
    return item != null && await restoreFromTrash(item.id);
  }

  Future<void> _dropMissingReference(Map<String, Object?> row, String column, String parent) async {
    final id = row[column];
    if (id is! int) return;
    final found = await customSelect('SELECT 1 FROM $parent WHERE id = ?', variables: [Variable(id)]).get();
    if (found.isEmpty) row[column] = null;
  }

  Future<void> insertRawRow(String table, Map<String, Object?> row) async {
    final columns = row.keys.toList();
    await customInsert(
      'INSERT INTO "$table" (${columns.map((c) => '"$c"').join(', ')}) '
      'VALUES (${List.filled(columns.length, '?').join(', ')})',
      variables: [for (final c in columns) Variable(row[c])],
      updates: allTables.where((t) => t.actualTableName == table).toSet(),
    );
  }

  Future<int> deleteTrashItem(int id) => (delete(trashItems)..where((t) => t.id.equals(id))).go();

  Future<int> emptyTrash() => delete(trashItems).go();

  Future<int> purgeExpiredTrash({DateTime? now}) => (delete(trashItems)
        ..where((t) => t.deletedAt.isSmallerThanValue((now ?? DateTime.now()).subtract(trashRetention))))
      .go();

  // === TODO QUERIES ===
  Future<Todo?> getTodo(int id) => (select(todos)..where((t) => t.id.equals(id))).getSingleOrNull();

  Stream<List<Todo>> watchAllTodos({bool? completed, int? priority}) {
    final query = select(todos)..orderBy([
      (t) => OrderingTerm.asc(t.isCompleted),
      (t) => OrderingTerm.desc(t.priority),
      (t) => OrderingTerm.asc(t.sortOrder),
      (t) => OrderingTerm.desc(t.createdAt),
    ]);
    if (completed != null) {
      query.where((t) => t.isCompleted.equals(completed));
    }
    if (priority != null) {
      query.where((t) => t.priority.equals(priority));
    }
    return query.watch();
  }

  Future<int> addTodo(TodosCompanion entry) => into(todos).insert(entry);

  Future<bool> updateTodo(TodosCompanion entry) =>
      (update(todos)..where((t) => t.id.equals(entry.id.value))).write(entry).then((rows) => rows > 0);

  Future<int> deleteTodo(int id) => transaction(() async {
        final todo = await (select(todos)..where((t) => t.id.equals(id))).getSingleOrNull();
        if (todo == null) return 0;
        await _trash('todo', id, todo.title, {
          'todos': 'id = $id',
          'sub_tasks': 'todo_id = $id',
          'focus_sessions': 'todo_id = $id',
        });
        await (delete(subTasks)..where((t) => t.todoId.equals(id))).go();
        await (delete(focusSessions)..where((t) => t.todoId.equals(id))).go();
        return (delete(todos)..where((t) => t.id.equals(id))).go();
      });

  /// Marks a task done or not done. Completing a recurring task creates the
  /// next occurrence (returned); undoing it removes that occurrence again.
  Future<Todo?> completeTodoWithRecurrence(int id, bool completed) => transaction(() async {
        final now = DateTime.now();
        final todo = await (select(todos)..where((t) => t.id.equals(id))).getSingleOrNull();
        if (todo == null) return null;
        await (update(todos)..where((t) => t.id.equals(id))).write(
          TodosCompanion(isCompleted: Value(completed), updatedAt: Value(now)),
        );

        final spawnedId = todo.nextOccurrenceId;
        if (!completed) {
          if (spawnedId != null) {
            final spawned = await (select(todos)
                  ..where((t) => t.id.equals(spawnedId) & t.isCompleted.equals(false)))
                .getSingleOrNull();
            if (spawned != null) {
              await (delete(subTasks)..where((t) => t.todoId.equals(spawnedId))).go();
              await (delete(focusSessions)..where((t) => t.todoId.equals(spawnedId))).go();
              await (delete(todos)..where((t) => t.id.equals(spawnedId))).go();
            }
            await (update(todos)..where((t) => t.id.equals(id)))
                .write(const TodosCompanion(nextOccurrenceId: Value(null)));
          }
          return null;
        }

        final pattern = todo.recurringPattern;
        if (todo.isCompleted || spawnedId != null || !todo.isRecurring || pattern == null || pattern.isEmpty) {
          return null;
        }

        // A task that is several cycles late moves to the next date that is
        // not already in the past.
        final base = todo.dueDate ?? now;
        var nextDue = nextOccurrence(base, pattern, anchor: base);
        while (nextDue.isBefore(startOfDay(now))) {
          nextDue = nextOccurrence(nextDue, pattern, anchor: base);
        }

        DateTime? nextRemindAt;
        if (todo.remindAt != null) {
          nextRemindAt = todo.dueDate != null
              ? nextDue.subtract(todo.dueDate!.difference(todo.remindAt!))
              : DateTime(nextDue.year, nextDue.month, nextDue.day, todo.remindAt!.hour, todo.remindAt!.minute);
        }

        final newId = await into(todos).insert(TodosCompanion(
          title: Value(todo.title),
          description: Value(todo.description),
          dueDate: Value(nextDue),
          remindAt: Value(nextRemindAt),
          priority: Value(todo.priority),
          category: Value(todo.category),
          tags: Value(todo.tags),
          sortOrder: Value(todo.sortOrder),
          isRecurring: const Value(true),
          recurringPattern: Value(pattern),
          createdAt: Value(now),
          updatedAt: Value(now),
        ));
        final currentSubtasks = await (select(subTasks)..where((st) => st.todoId.equals(id))).get();
        for (final st in currentSubtasks) {
          await into(subTasks).insert(SubTasksCompanion(
            todoId: Value(newId),
            title: Value(st.title),
            sortOrder: Value(st.sortOrder),
            createdAt: Value(now),
          ));
        }
        await (update(todos)..where((t) => t.id.equals(id))).write(TodosCompanion(nextOccurrenceId: Value(newId)));
        return (select(todos)..where((t) => t.id.equals(newId))).getSingle();
      });

  Future<void> updateTodoSortOrders(List<({int id, int sortOrder})> updates) async {
    await batch((b) {
      for (final item in updates) {
        b.update(
          todos,
          TodosCompanion(sortOrder: Value(item.sortOrder)),
          where: (t) => t.id.equals(item.id),
        );
      }
    });
  }

  Future<List<String>> getAllTodoTags() async {
    final allTodos = await select(todos).get();
    final Map<String, int> tagCount = {};
    for (final todo in allTodos) {
      try {
        final decoded = jsonDecode(todo.tags);
        if (decoded is List) {
          for (final tag in decoded) {
            final s = tag.toString().trim();
            if (s.isNotEmpty) {
              tagCount[s] = (tagCount[s] ?? 0) + 1;
            }
          }
        }
      } catch (_) {}
    }
    final sorted = tagCount.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return sorted.take(5).map((e) => e.key).toList();
  }

  // === SUB-TASK QUERIES ===
  Stream<List<SubTask>> watchSubTasks(int todoId) {
    return (select(subTasks)
          ..where((t) => t.todoId.equals(todoId))
          ..orderBy([(t) => OrderingTerm.asc(t.sortOrder), (t) => OrderingTerm.asc(t.id)]))
        .watch();
  }

  Future<int> addSubTask(SubTasksCompanion entry) => into(subTasks).insert(entry);

  Future<bool> updateSubTask(SubTasksCompanion entry) =>
      (update(subTasks)..where((t) => t.id.equals(entry.id.value))).write(entry).then((rows) => rows > 0);

  Future<int> deleteSubTask(int id) =>
      (delete(subTasks)..where((t) => t.id.equals(id))).go();

  Future<void> toggleSubTask(int id, bool completed) =>
      (update(subTasks)..where((t) => t.id.equals(id))).write(
        SubTasksCompanion(isCompleted: Value(completed)),
      );

  // === FOCUS SESSION QUERIES ===
  Stream<List<FocusSession>> watchFocusSessions(int todoId) {
    return (select(focusSessions)
          ..where((t) => t.todoId.equals(todoId))
          ..orderBy([(t) => OrderingTerm.desc(t.startTime)]))
        .watch();
  }

  Future<int> addFocusSession(FocusSessionsCompanion entry) => into(focusSessions).insert(entry);
  
  Future<int> getTotalFocusSeconds(int todoId) async {
    final result = await (select(focusSessions)..where((t) => t.todoId.equals(todoId))).get();
    return result.fold<int>(0, (sum, session) => sum + session.durationSeconds);
  }

  // === NOTES QUERIES ===
  /// Every text that can name an image file of the app.
  Future<List<String>> textsWithImages() async => [
        for (final r in await customSelect(
          'SELECT content AS t FROM notes UNION ALL SELECT content FROM note_versions '
          'UNION ALL SELECT payload FROM trash_items '
          'UNION ALL SELECT receipt_path FROM transactions WHERE receipt_path IS NOT NULL',
        ).get())
          r.read<String>('t'),
      ];

  Future<Note?> getNote(int id) => (select(notes)..where((n) => n.id.equals(id))).getSingleOrNull();

  Stream<List<Note>> watchAllNotes({String? folder}) {
    final query = select(notes)..orderBy([
      (n) => OrderingTerm.desc(n.isPinned),
      (n) => OrderingTerm.desc(n.updatedAt),
    ]);
    if (folder != null) {
      query.where((n) => n.folder.equals(folder));
    }
    return query.watch();
  }

  Stream<List<String>> watchNoteFolders() {
    final query = selectOnly(notes, distinct: true)..addColumns([notes.folder]);
    return query.watch().map((rows) =>
      rows.map((r) => r.read(notes.folder)).where((f) => f != null).cast<String>().toList(),
    );
  }

  Future<int> addNote(NotesCompanion entry) => into(notes).insert(entry);

  Future<bool> updateNote(NotesCompanion entry) =>
      (update(notes)..where((n) => n.id.equals(entry.id.value))).write(entry).then((rows) => rows > 0);

  Future<int> deleteNote(int id) => transaction(() async {
        final note = await (select(notes)..where((n) => n.id.equals(id))).getSingleOrNull();
        if (note == null) return 0;
        await _trash('note', id, note.title, {'notes': 'id = $id', 'note_versions': 'note_id = $id'});
        await (delete(noteVersions)..where((v) => v.noteId.equals(id))).go();
        return (delete(notes)..where((n) => n.id.equals(id))).go();
      });

  Future<void> toggleNotePin(int id, bool pinned) =>
      (update(notes)..where((n) => n.id.equals(id))).write(
        NotesCompanion(isPinned: Value(pinned), updatedAt: Value(DateTime.now())),
      );

  // === NOTE VERSIONS QUERIES ===
  static const int maxNoteVersionsPerNote = 10;

  Stream<List<NoteVersion>> watchNoteVersions(int noteId) {
    return (select(noteVersions)
          ..where((v) => v.noteId.equals(noteId))
          ..orderBy([(v) => OrderingTerm.desc(v.createdAt)]))
        .watch();
  }

  Future<List<NoteVersion>> getNoteVersions(int noteId) {
    return (select(noteVersions)
          ..where((v) => v.noteId.equals(noteId))
          ..orderBy([(v) => OrderingTerm.desc(v.createdAt)]))
        .get();
  }

  Future<int> addNoteVersion(NoteVersionsCompanion entry) async {
    final insertedId = await into(noteVersions).insert(entry);
    await _pruneOldNoteVersions(entry.noteId.value);
    return insertedId;
  }

  Future<void> _pruneOldNoteVersions(int noteId) async {
    final allVersions = await (select(noteVersions)
          ..where((v) => v.noteId.equals(noteId))
          ..orderBy([(v) => OrderingTerm.desc(v.createdAt)]))
        .get();

    if (allVersions.length > maxNoteVersionsPerNote) {
      final excess = allVersions.sublist(maxNoteVersionsPerNote);
      final excessIds = excess.map((v) => v.id).toList();
      await (delete(noteVersions)..where((v) => v.id.isIn(excessIds))).go();
    }
  }

  Future<int> deleteNoteVersion(int id) =>
      (delete(noteVersions)..where((v) => v.id.equals(id))).go();

  Future<bool> restoreNoteVersion(int noteId, int versionId) async {
    final version = await (select(noteVersions)..where((v) => v.id.equals(versionId))).getSingleOrNull();
    if (version == null) return false;

    // Snapshot current state first so user can never lose anything
    final current = await (select(notes)..where((n) => n.id.equals(noteId))).getSingleOrNull();
    if (current != null) {
      await addNoteVersion(NoteVersionsCompanion(
        noteId: Value(noteId),
        title: Value(current.title),
        content: Value(current.content),
        createdAt: Value(DateTime.now()),
      ));
    }

    await (update(notes)..where((n) => n.id.equals(noteId))).write(
      NotesCompanion(
        title: Value(version.title),
        content: Value(version.content),
        updatedAt: Value(DateTime.now()),
      ),
    );
    return true;
  }

  // === ROUTINE QUERIES ===
  Stream<List<Routine>> watchAllRoutines() =>
      (select(routines)
        ..orderBy([
          (r) => OrderingTerm.desc(r.priority),
          (r) => OrderingTerm.desc(r.createdAt),
        ])).watch();

    Future<List<Routine>> getAllRoutines() =>
      (select(routines)
        ..orderBy([
          (r) => OrderingTerm.desc(r.priority),
          (r) => OrderingTerm.desc(r.createdAt),
        ])).get();

  Future<int> addRoutine(RoutinesCompanion entry) => into(routines).insert(entry);

  Future<bool> updateRoutine(RoutinesCompanion entry) =>
      (update(routines)..where((r) => r.id.equals(entry.id.value))).write(entry).then((rows) => rows > 0);

  Future<int> deleteRoutine(int id) => transaction(() async {
        final routine = await (select(routines)..where((r) => r.id.equals(id))).getSingleOrNull();
        if (routine == null) return 0;
        const items = 'SELECT id FROM routine_items WHERE routine_id =';
        await _trash('routine', id, routine.title, {
          'routines': 'id = $id',
          'routine_items': 'routine_id = $id',
          'routine_sub_tasks': 'routine_item_id IN ($items $id)',
          'routine_completions': 'routine_item_id IN ($items $id)',
        });
        final itemRows = await (select(routineItems)..where((ri) => ri.routineId.equals(id))).get();
        for (final item in itemRows) {
          await _removeRoutineItem(item.id);
        }
        return (delete(routines)..where((r) => r.id.equals(id))).go();
      });

  Future<int> _removeRoutineItem(int id) async {
    await (delete(routineSubTasks)..where((st) => st.routineItemId.equals(id))).go();
    await (delete(routineCompletions)..where((c) => c.routineItemId.equals(id))).go();
    await (update(focusSessions)..where((f) => f.routineItemId.equals(id)))
        .write(const FocusSessionsCompanion(routineItemId: Value(null)));
    return (delete(routineItems)..where((ri) => ri.id.equals(id))).go();
  }

  Stream<List<RoutineItem>> watchRoutineItems(int routineId) =>
      (select(routineItems)
        ..where((ri) => ri.routineId.equals(routineId))
        ..orderBy([
          (ri) => OrderingTerm.desc(ri.priority),
          (ri) => OrderingTerm.asc(ri.sortOrder),
          (ri) => OrderingTerm.asc(ri.id),
        ])
      ).watch();

  Stream<List<RoutineItem>> watchAllRoutineItems() =>
      (select(routineItems)
        ..orderBy([
          (ri) => OrderingTerm.asc(ri.routineId),
          (ri) => OrderingTerm.desc(ri.priority),
          (ri) => OrderingTerm.asc(ri.sortOrder),
          (ri) => OrderingTerm.asc(ri.id),
        ])).watch();

  Future<RoutineItem?> getRoutineItem(int id) =>
      (select(routineItems)..where((ri) => ri.id.equals(id))).getSingleOrNull();

  Future<int> addRoutineItem(RoutineItemsCompanion entry) => into(routineItems).insert(entry);

  Future<bool> updateRoutineItem(RoutineItemsCompanion entry) =>
      (update(routineItems)..where((ri) => ri.id.equals(entry.id.value))).write(entry).then((rows) => rows > 0);

  Future<int> deleteRoutineItem(int id) => transaction(() async {
        final item = await (select(routineItems)..where((ri) => ri.id.equals(id))).getSingleOrNull();
        if (item == null) return 0;
        await _trash('routine_item', id, item.title, {
          'routine_items': 'id = $id',
          'routine_sub_tasks': 'routine_item_id = $id',
          'routine_completions': 'routine_item_id = $id',
        });
        return _removeRoutineItem(id);
      });

  Future<void> updateRoutineItemSortOrders(List<int> orderedIds) => batch((b) {
        for (final (index, id) in orderedIds.indexed) {
          b.update(routineItems, RoutineItemsCompanion(sortOrder: Value(index)), where: (t) => t.id.equals(id));
        }
      });

  Stream<List<RoutineSubTask>> watchRoutineSubTasks(int routineItemId) {
    return (select(routineSubTasks)
          ..where((st) => st.routineItemId.equals(routineItemId))
          ..orderBy([(st) => OrderingTerm.asc(st.sortOrder), (st) => OrderingTerm.asc(st.id)]))
        .watch()
        .map((rows) => rows.map(_asOfToday).toList());
  }

  /// Routine subtasks start fresh every day.
  RoutineSubTask _asOfToday(RoutineSubTask st) => st.copyWith(
        isCompleted: st.isCompleted && st.completedOn != null && isSameDay(st.completedOn!, DateTime.now()),
      );

  Future<int> addRoutineSubTask(RoutineSubTasksCompanion entry) => into(routineSubTasks).insert(entry);

  Future<bool> updateRoutineSubTask(RoutineSubTasksCompanion entry) =>
      (update(routineSubTasks)..where((st) => st.id.equals(entry.id.value))).write(entry).then((rows) => rows > 0);

  Future<int> deleteRoutineSubTask(int id) =>
      (delete(routineSubTasks)..where((st) => st.id.equals(id))).go();

  Future<void> toggleRoutineSubTask(int id, bool completed) => transaction(() async {
        await (update(routineSubTasks)..where((st) => st.id.equals(id))).write(
          RoutineSubTasksCompanion(
            isCompleted: Value(completed),
            completedOn: Value(completed ? DateTime.now() : null),
          ),
        );
        final subTask = await (select(routineSubTasks)..where((st) => st.id.equals(id))).getSingleOrNull();
        if (subTask == null) return;
        if (!completed) {
          await unmarkRoutineItemCompleted(subTask.routineItemId);
          return;
        }
        final siblings =
            await (select(routineSubTasks)..where((st) => st.routineItemId.equals(subTask.routineItemId))).get();
        if (siblings.map(_asOfToday).every((st) => st.isCompleted)) {
          await markRoutineItemCompleted(subTask.routineItemId);
        }
      });

  // Completions
  Stream<List<RoutineCompletion>> watchTodayCompletions() {
    final today = DateTime.now();
    final start = DateTime(today.year, today.month, today.day);
    final end = addDays(start, 1);
    return (select(routineCompletions)
      ..where((c) => c.completedDate.isBiggerOrEqualValue(start) & c.completedDate.isSmallerThanValue(end))
    ).watch();
  }

  /// Records today's completion once, however often it is called.
  Future<void> markRoutineItemCompleted(int itemId) => transaction(() async {
        final (start, end) = _today();
        final done = await (select(routineCompletions)
              ..where((c) =>
                  c.routineItemId.equals(itemId) &
                  c.completedDate.isBiggerOrEqualValue(start) &
                  c.completedDate.isSmallerThanValue(end))
              ..limit(1))
            .getSingleOrNull();
        if (done != null) return;
        await into(routineCompletions).insert(RoutineCompletionsCompanion(
          routineItemId: Value(itemId),
          completedDate: Value(DateTime.now()),
        ));
      });

  (DateTime, DateTime) _today() {
    final start = startOfDay(DateTime.now());
    return (start, addDays(start, 1));
  }

  Future<void> unmarkRoutineItemCompleted(int itemId) async {
    final today = DateTime.now();
    final start = DateTime(today.year, today.month, today.day);
    final end = addDays(start, 1);
    await (delete(routineCompletions)
      ..where((c) => c.routineItemId.equals(itemId) &
          c.completedDate.isBiggerOrEqualValue(start) &
          c.completedDate.isSmallerThanValue(end))
    ).go();
  }

  Stream<List<RoutineCompletion>> watchRoutineCompletions(int routineId) {
    final query = select(routineCompletions).join([
      innerJoin(routineItems, routineItems.id.equalsExp(routineCompletions.routineItemId))
    ])
      ..where(routineItems.routineId.equals(routineId))
      ..orderBy([OrderingTerm.desc(routineCompletions.completedDate)]);
    return query.map((row) => row.readTable(routineCompletions)).watch();
  }

  Stream<List<RoutineCompletion>> watchRoutineCompletionsSince(DateTime from) =>
      (select(routineCompletions)..where((c) => c.completedDate.isBiggerOrEqualValue(from))).watch();

  // === TRANSACTION QUERIES ===
  Stream<List<Transaction>> watchTransactions({DateTime? from, DateTime? to}) {
    final query = select(transactions)..orderBy([
      (t) => OrderingTerm.desc(t.date),
      (t) => OrderingTerm.desc(t.createdAt),
    ]);
    if (from != null) {
      query.where((t) => t.date.isBiggerOrEqualValue(from));
    }
    if (to != null) {
      query.where((t) => t.date.isSmallerThanValue(to));
    }
    return query.watch();
  }

  Stream<List<Transaction>> watchTodayTransactions() {
    final today = DateTime.now();
    final start = DateTime(today.year, today.month, today.day);
    final end = addDays(start, 1);
    return watchTransactions(from: start, to: end);
  }

  Stream<List<Transaction>> watchMonthTransactions(int year, int month) {
    final start = DateTime(year, month, 1);
    final end = DateTime(year, month + 1, 1);
    return watchTransactions(from: start, to: end);
  }

  Future<int> addTransaction(TransactionsCompanion entry) => into(transactions).insert(entry);

  Future<bool> updateTransaction(TransactionsCompanion entry) =>
      (update(transactions)..where((t) => t.id.equals(entry.id.value))).write(entry).then((rows) => rows > 0);

  Future<int> deleteTransaction(int id) => transaction(() async {
        final tx = await (select(transactions)..where((t) => t.id.equals(id))).getSingleOrNull();
        if (tx == null) return 0;
        await _trash('transaction', id, tx.title, {'transactions': 'id = $id'});
        return (delete(transactions)..where((t) => t.id.equals(id))).go();
      });

  /// Whether a debt or one of its payments created this entry.
  Future<bool> isDebtTransaction(int id) async {
    final row = await customSelect(
      'SELECT EXISTS (SELECT 1 FROM debts WHERE linked_transaction_id = ?1 OR settlement_transaction_id = ?1) '
      'OR EXISTS (SELECT 1 FROM debt_payments WHERE linked_transaction_id = ?1) AS linked',
      variables: [Variable.withInt(id)],
    ).getSingle();
    return row.read<bool>('linked');
  }

  // === RECURRING RULES ===
  Stream<List<RecurringRule>> watchRecurringRules() => (select(recurringRules)
        ..orderBy([(r) => OrderingTerm.desc(r.isActive), (r) => OrderingTerm.asc(r.nextDate)]))
      .watch();

  /// Saves a transaction and keeps its recurring series in step: switching
  /// "recurring" on starts a series, editing updates future entries, and
  /// switching it off stops the series.
  Future<int> saveTransaction(TransactionsCompanion entry) => transaction(() async {
        final int id;
        if (entry.id.present) {
          id = entry.id.value;
          await updateTransaction(entry);
        } else {
          id = await addTransaction(entry);
        }
        final tx = await (select(transactions)..where((t) => t.id.equals(id))).getSingle();
        final ruleId = tx.recurringRuleId;
        final pattern = tx.recurringPattern;

        if (!tx.isRecurring || pattern == null) {
          if (ruleId != null) {
            await setRecurringRuleActive(ruleId, false);
            await (update(transactions)..where((t) => t.id.equals(id)))
                .write(const TransactionsCompanion(recurringRuleId: Value(null)));
          }
          return id;
        }

        final rule =
            ruleId == null ? null : await (select(recurringRules)..where((r) => r.id.equals(ruleId))).getSingleOrNull();
        if (rule == null) {
          final newRule = await into(recurringRules).insert(RecurringRulesCompanion.insert(
            title: tx.title,
            amount: tx.amount,
            type: tx.type,
            category: tx.category,
            note: Value(tx.note),
            walletId: Value(tx.walletId),
            pattern: pattern,
            anchorDate: tx.date,
            nextDate: nextOccurrence(tx.date, pattern, anchor: tx.date),
            createdAt: DateTime.now(),
          ));
          await (update(transactions)..where((t) => t.id.equals(id)))
              .write(TransactionsCompanion(recurringRuleId: Value(newRule)));
        } else {
          await (update(recurringRules)..where((r) => r.id.equals(rule.id))).write(RecurringRulesCompanion(
            title: Value(tx.title),
            amount: Value(tx.amount),
            type: Value(tx.type),
            category: Value(tx.category),
            note: Value(tx.note),
            walletId: Value(tx.walletId),
            pattern: Value(pattern),
            anchorDate: pattern == rule.pattern ? const Value.absent() : Value(tx.date),
            nextDate: pattern == rule.pattern
                ? const Value.absent()
                : Value(_nextFrom(nextOccurrence(tx.date, pattern, anchor: tx.date), pattern, tx.date)),
          ));
        }
        return id;
      });

  DateTime _nextFrom(DateTime date, String pattern, DateTime anchor) {
    final today = startOfDay(DateTime.now());
    var next = date;
    while (!next.isAfter(today)) {
      next = nextOccurrence(next, pattern, anchor: anchor);
    }
    return next;
  }

  /// Resuming skips the dates that passed while the series was stopped.
  Future<void> setRecurringRuleActive(int id, bool active) async {
    final rule = await (select(recurringRules)..where((r) => r.id.equals(id))).getSingleOrNull();
    if (rule == null) return;
    await (update(recurringRules)..where((r) => r.id.equals(id))).write(RecurringRulesCompanion(
      isActive: Value(active),
      nextDate: active && !rule.isActive
          ? Value(_nextFrom(rule.nextDate, rule.pattern, rule.anchorDate))
          : const Value.absent(),
    ));
  }

  Future<void> deleteRecurringRule(int id) => transaction(() async {
        await (update(transactions)..where((t) => t.recurringRuleId.equals(id))).write(
          const TransactionsCompanion(
              recurringRuleId: Value(null), isRecurring: Value(false), recurringPattern: Value(null)),
        );
        await (delete(recurringRules)..where((r) => r.id.equals(id))).go();
      });

  /// Books the next occurrence of [rule] today instead of on its date.
  /// Returns the id of the new transaction, or null if that occurrence was
  /// already booked, for example by a second tap.
  Future<int?> payRecurringNow(RecurringRule rule) => transaction(() async {
        final current = await (select(recurringRules)..where((r) => r.id.equals(rule.id))).getSingleOrNull();
        if (current == null || current.nextDate != rule.nextDate) return null;
        final now = DateTime.now();
        final id = await addTransaction(TransactionsCompanion(
          amount: Value(rule.amount),
          type: Value(rule.type),
          title: Value(rule.title),
          category: Value(rule.category),
          note: Value(rule.note),
          date: Value(now),
          isRecurring: const Value(true),
          recurringPattern: Value(rule.pattern),
          recurringRuleId: Value(rule.id),
          walletId: Value(rule.walletId),
          createdAt: Value(now),
        ));
        await (update(recurringRules)..where((r) => r.id.equals(rule.id))).write(RecurringRulesCompanion(
          nextDate: Value(nextOccurrence(rule.nextDate, rule.pattern, anchor: rule.anchorDate)),
        ));
        return id;
      });

  /// Takes back [payRecurringNow]. [rule] is the rule as it was before.
  Future<void> undoPayRecurring(RecurringRule rule, int transactionId) => transaction(() async {
        await (delete(transactions)..where((t) => t.id.equals(transactionId))).go();
        await (update(recurringRules)..where((r) => r.id.equals(rule.id)))
            .write(RecurringRulesCompanion(nextDate: Value(rule.nextDate)));
      });

  /// Adds every occurrence that is due by [now]. Returns how many were added.
  Future<int> generateDueRecurring({DateTime? now}) => transaction(() async {
        final today = startOfDay(now ?? DateTime.now());
        var added = 0;
        final rules = await (select(recurringRules)..where((r) => r.isActive.equals(true))).get();
        for (final rule in rules) {
          var next = rule.nextDate;
          while (!startOfDay(next).isAfter(today)) {
            await addTransaction(TransactionsCompanion(
              amount: Value(rule.amount),
              type: Value(rule.type),
              title: Value(rule.title),
              category: Value(rule.category),
              note: Value(rule.note),
              date: Value(next),
              isRecurring: const Value(true),
              recurringPattern: Value(rule.pattern),
              recurringRuleId: Value(rule.id),
              walletId: Value(rule.walletId),
              createdAt: Value(DateTime.now()),
            ));
            added++;
            next = nextOccurrence(next, rule.pattern, anchor: rule.anchorDate);
          }
          if (next != rule.nextDate) {
            await (update(recurringRules)..where((r) => r.id.equals(rule.id)))
                .write(RecurringRulesCompanion(nextDate: Value(next)));
          }
        }
        return added;
      });

  // === WALLET TRANSFERS ===
  Stream<List<WalletTransfer>> watchWalletTransfers() =>
      (select(walletTransfers)..orderBy([(t) => OrderingTerm.desc(t.date), (t) => OrderingTerm.desc(t.id)])).watch();

  Future<int> addWalletTransfer(WalletTransfersCompanion entry) => into(walletTransfers).insert(entry);

  Future<int> deleteWalletTransfer(int id) => (delete(walletTransfers)..where((t) => t.id.equals(id))).go();

  // === CUSTOM CATEGORIES ===
  Stream<List<CustomCategory>> watchCustomCategories() =>
      (select(customCategories)..orderBy([(c) => OrderingTerm.asc(c.id)])).watch();

  Future<int> addCustomCategory(String name, String type) => into(customCategories)
      .insert(CustomCategoriesCompanion.insert(name: name, type: type, createdAt: DateTime.now()));

  Future<int> deleteCustomCategory(int id) => (delete(customCategories)..where((c) => c.id.equals(id))).go();

  // === BUDGET QUERIES ===
  Stream<MonthlyBudget?> watchBudget(String month) {
    return (select(monthlyBudgets)
          ..where((b) => b.month.equals(month))
          ..limit(1))
        .watchSingleOrNull();
  }

  Future<void> setBudget(String month, double amount) async {
    final existing = await (select(monthlyBudgets)
          ..where((b) => b.month.equals(month))
          ..limit(1))
        .getSingleOrNull();
    if (existing != null) {
      await (update(monthlyBudgets)..where((b) => b.id.equals(existing.id))).write(
        MonthlyBudgetsCompanion(budgetAmount: Value(amount)),
      );
    } else {
      await into(monthlyBudgets).insert(MonthlyBudgetsCompanion(
        month: Value(month),
        budgetAmount: Value(amount),
      ));
    }
  }

  Future<void> deleteBudget(String month) =>
      (delete(monthlyBudgets)..where((b) => b.month.equals(month))).go();

  // === CATEGORY BUDGET QUERIES ===
  Stream<List<CategoryBudget>> watchCategoryBudgets(String month) {
    return (select(categoryBudgets)..where((b) => b.month.equals(month))).watch();
  }

  Future<void> setCategoryBudget(String month, String category, double amount) async {
    final existing = await (select(categoryBudgets)
      ..where((b) => b.month.equals(month) & b.category.equals(category))
      ..limit(1)
    ).getSingleOrNull();

    if (existing != null) {
      await (update(categoryBudgets)..where((b) => b.id.equals(existing.id))).write(
        CategoryBudgetsCompanion(budgetAmount: Value(amount)),
      );
    } else {
      await into(categoryBudgets).insert(CategoryBudgetsCompanion(
        month: Value(month),
        category: Value(category),
        budgetAmount: Value(amount),
      ));
    }
  }

  Future<void> deleteCategoryBudget(String month, String category) =>
      (delete(categoryBudgets)
        ..where((b) => b.month.equals(month) & b.category.equals(category))
      ).go();

  // === WALLET / ACCOUNT QUERIES ===
  Stream<List<Wallet>> watchAllWallets() =>
      (select(wallets)..orderBy([(w) => OrderingTerm.asc(w.id)])).watch();

  Future<List<Wallet>> getAllWallets() =>
      (select(wallets)..orderBy([(w) => OrderingTerm.asc(w.id)])).get();

  Future<int> addWallet(WalletsCompanion entry) => into(wallets).insert(entry);

  Future<bool> updateWallet(WalletsCompanion entry) =>
      (update(wallets)..where((w) => w.id.equals(entry.id.value))).write(entry).then((r) => r > 0);

  /// Entries that used the wallet are kept, without a wallet.
  Future<int> deleteWallet(int id) => transaction(() async {
        await (update(transactions)..where((t) => t.walletId.equals(id)))
            .write(const TransactionsCompanion(walletId: Value(null)));
        await (update(debts)..where((d) => d.walletId.equals(id))).write(const DebtsCompanion(walletId: Value(null)));
        await (update(debtPayments)..where((p) => p.walletId.equals(id)))
            .write(const DebtPaymentsCompanion(walletId: Value(null)));
        await (update(recurringRules)..where((r) => r.walletId.equals(id)))
            .write(const RecurringRulesCompanion(walletId: Value(null)));
        await (update(walletTransfers)..where((t) => t.fromWalletId.equals(id)))
            .write(const WalletTransfersCompanion(fromWalletId: Value(null)));
        await (update(walletTransfers)..where((t) => t.toWalletId.equals(id)))
            .write(const WalletTransfersCompanion(toWalletId: Value(null)));
        return (delete(wallets)..where((w) => w.id.equals(id))).go();
      });

  Future<void> ensureDefaultWallets() async {
    final existing = await getAllWallets();
    if (existing.isEmpty) {
      final now = DateTime.now();
      await into(wallets).insert(WalletsCompanion(
        name: const Value('Cash'),
        icon: const Value('payments_rounded'),
        color: const Value('green'),
        initialBalance: const Value(0),
        createdAt: Value(now),
      ));
      await into(wallets).insert(WalletsCompanion(
        name: const Value('Bank'),
        icon: const Value('account_balance_rounded'),
        color: const Value('blue'),
        initialBalance: const Value(0),
        createdAt: Value(now),
      ));
      await into(wallets).insert(WalletsCompanion(
        name: const Value('bKash'),
        icon: const Value('phone_android_rounded'),
        color: const Value('pink'),
        initialBalance: const Value(0),
        createdAt: Value(now),
      ));
      await into(wallets).insert(WalletsCompanion(
        name: const Value('Nagad'),
        icon: const Value('account_balance_wallet_rounded'),
        color: const Value('orange'),
        initialBalance: const Value(0),
        createdAt: Value(now),
      ));
    }
  }

  // === 6-MONTH CASHFLOW QUERY ===
  Stream<List<({String month, double income, double expense})>> watchCashflowLast6Months() {
    final now = DateTime.now();
    String key(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}';
    final months = [for (int i = 5; i >= 0; i--) key(DateTime(now.year, now.month - i))];
    return watchTransactions(from: DateTime(now.year, now.month - 5), to: DateTime(now.year, now.month + 1))
        .map((txs) {
      final income = <String, double>{};
      final expense = <String, double>{};
      for (final t in txs) {
        if (debtCategories.contains(t.category)) continue;
        final bucket = t.type == 'income' ? income : expense;
        bucket[key(t.date)] = (bucket[key(t.date)] ?? 0) + t.amount;
      }
      return [for (final m in months) (month: m, income: income[m] ?? 0.0, expense: expense[m] ?? 0.0)];
    });
  }

  // === LINK FOLDER QUERIES ===
  Stream<List<LinkFolder>> watchAllLinkFolders() =>
      (select(linkFolders)..orderBy([
        (f) => OrderingTerm.asc(f.sortOrder),
        (f) => OrderingTerm.asc(f.createdAt),
      ])).watch();

  Future<List<LinkFolder>> getAllLinkFolders() =>
      (select(linkFolders)..orderBy([
        (f) => OrderingTerm.asc(f.sortOrder),
        (f) => OrderingTerm.asc(f.createdAt),
      ])).get();

  Future<int> addLinkFolder(LinkFoldersCompanion entry) => into(linkFolders).insert(entry);

  Future<bool> updateLinkFolder(LinkFoldersCompanion entry) async {
    final oldFolder = await (select(linkFolders)..where((f) => f.id.equals(entry.id.value))).getSingleOrNull();
    final updated = await (update(linkFolders)..where((f) => f.id.equals(entry.id.value))).write(entry).then((rows) => rows > 0);
    if (updated && oldFolder != null && entry.name.present && entry.name.value != oldFolder.name) {
      // Sync links that stored the category name
      await (update(links)..where((l) => l.folderId.equals(entry.id.value) | l.category.equals(oldFolder.name))).write(
        LinksCompanion(category: Value(entry.name.value)),
      );
    }
    return updated;
  }

  Future<int> deleteLinkFolder(int id) => transaction(() async {
        final folder = await (select(linkFolders)..where((f) => f.id.equals(id))).getSingleOrNull();
        if (folder == null) return 0;
        final contents = await (select(links)
              ..where((l) => l.folderId.equals(id) | (l.folderId.isNull() & l.category.equals(folder.name))))
            .get();
        for (final link in contents) {
          await deleteLink(link.id);
        }
        return (delete(linkFolders)..where((f) => f.id.equals(id))).go();
      });

  Future<int> getLinkCountInFolder(int? folderId, {String? folderName}) async {
    final query = select(links);
    if (folderId != null) {
      query.where((l) => l.folderId.equals(folderId) | (l.category.equals(folderName ?? '')));
    } else if (folderName != null) {
      query.where((l) => l.category.equals(folderName));
    }
    final result = await query.get();
    return result.length;
  }

  // === LINK QUERIES ===
  Stream<List<Link>> watchAllLinks({String? category, int? folderId, bool? isFavorite, bool? isRead}) {
    final query = select(links)..orderBy([
      (l) => OrderingTerm.desc(l.isFavorite),
      (l) => OrderingTerm.desc(l.createdAt),
    ]);
    if (folderId != null) {
      // Links from before folders existed only carry the folder's name.
      query.where((l) =>
          l.folderId.equals(folderId) |
          (category != null ? l.folderId.isNull() & l.category.equals(category) : const Constant(false)));
    } else if (category != null) {
      query.where((l) => l.category.equals(category));
    }
    if (isFavorite != null) {
      query.where((l) => l.isFavorite.equals(isFavorite));
    }
    if (isRead != null) {
      query.where((l) => l.isRead.equals(isRead));
    }
    return query.watch();
  }

  Stream<List<String>> watchLinkCategories() {
    final query = selectOnly(links, distinct: true)..addColumns([links.category]);
    return query.watch().map((rows) =>
      rows.map((r) => r.read(links.category)).where((c) => c != null).cast<String>().toList(),
    );
  }

  Future<int> addLink(LinksCompanion entry) => into(links).insert(entry);

  Future<bool> updateLink(LinksCompanion entry) =>
      (update(links)..where((l) => l.id.equals(entry.id.value))).write(entry).then((rows) => rows > 0);

  Future<int> deleteLink(int id) => transaction(() async {
        final link = await (select(links)..where((l) => l.id.equals(id))).getSingleOrNull();
        if (link == null) return 0;
        await _trash('link', id, link.title, {'links': 'id = $id'});
        return (delete(links)..where((l) => l.id.equals(id))).go();
      });

  Future<void> toggleLinkFavorite(int id, bool favorite) =>
      (update(links)..where((l) => l.id.equals(id))).write(
        LinksCompanion(isFavorite: Value(favorite)),
      );

  Future<void> toggleLinkReadStatus(int id, bool isRead) =>
      (update(links)..where((l) => l.id.equals(id))).write(
        LinksCompanion(isRead: Value(isRead)),
      );

  Future<Link?> getDuplicateLink(String url) async {
    final trimmed = url.trim().toLowerCase();
    final all = await select(links).get();
    return all.where((l) => l.url.trim().toLowerCase() == trimmed).firstOrNull;
  }

  // === HABIT QUERIES ===
  Stream<List<Habit>> watchAllHabits() =>
      (select(habits)..orderBy([(h) => OrderingTerm.desc(h.createdAt)])).watch();

  Future<int> addHabit(HabitsCompanion entry) => into(habits).insert(entry);

  Future<bool> updateHabit(HabitsCompanion entry) =>
      (update(habits)..where((h) => h.id.equals(entry.id.value))).write(entry).then((rows) => rows > 0);

  Future<int> deleteHabit(int id) => transaction(() async {
        final habit = await (select(habits)..where((h) => h.id.equals(id))).getSingleOrNull();
        if (habit == null) return 0;
        await _trash('habit', id, habit.title, {'habits': 'id = $id', 'habit_completions': 'habit_id = $id'});
        await (delete(habitCompletions)..where((c) => c.habitId.equals(id))).go();
        return (delete(habits)..where((h) => h.id.equals(id))).go();
      });

  Stream<List<HabitCompletion>> watchHabitCompletions({DateTime? from, DateTime? to}) {
    final query = select(habitCompletions)..orderBy([(c) => OrderingTerm.desc(c.completedDate)]);
    if (from != null) {
      query.where((c) => c.completedDate.isBiggerOrEqualValue(from));
    }
    if (to != null) {
      query.where((c) => c.completedDate.isSmallerThanValue(to));
    }
    return query.watch();
  }

  Stream<List<HabitCompletion>> watchTodayHabitCompletions() {
    final today = DateTime.now();
    final start = DateTime(today.year, today.month, today.day);
    final end = addDays(start, 1);
    return watchHabitCompletions(from: start, to: end);
  }

  Future<void> markHabitCompleted(int habitId) => setHabitDone(habitId, DateTime.now(), true);

  Future<void> unmarkHabitCompleted(int habitId) => setHabitDone(habitId, DateTime.now(), false);

  /// Ticks a habit for any day, for days that were forgotten.
  Future<void> setHabitDone(int habitId, DateTime day, bool done) => transaction(() async {
        final start = DateTime(day.year, day.month, day.day);
        Expression<bool> thatDay(HabitCompletions c) =>
            c.habitId.equals(habitId) &
            c.completedDate.isBiggerOrEqualValue(start) &
            c.completedDate.isSmallerThanValue(addDays(start, 1));
        if (!done) {
          await (delete(habitCompletions)..where(thatDay)).go();
          return;
        }
        final there = await (select(habitCompletions)
              ..where(thatDay)
              ..limit(1))
            .getSingleOrNull();
        if (there != null) return;
        await into(habitCompletions)
            .insert(HabitCompletionsCompanion(habitId: Value(habitId), completedDate: Value(day)));
      });

  // === CALENDAR QUERIES (cross-module) ===
  Future<Map<DateTime, List<Map<String, dynamic>>>> getMonthEvents(int year, int month) async {
    final start = DateTime(year, month, 1);
    final end = DateTime(year, month + 1, 1);
    final Map<DateTime, List<Map<String, dynamic>>> events = {};

    // Todos with due dates in this month
    final monthTodos = await (select(todos)
      ..where((t) => t.dueDate.isNotNull() &
          t.dueDate.isBiggerOrEqualValue(start) &
          t.dueDate.isSmallerThanValue(end))
    ).get();
    for (final t in monthTodos) {
      final day = DateTime(t.dueDate!.year, t.dueDate!.month, t.dueDate!.day);
      events.putIfAbsent(day, () => []).add({
        'type': 'todo',
        'title': t.title,
        'isCompleted': t.isCompleted,
        'color': 'primary',
      });
    }

    // Transactions in this month
    final monthTx = await (select(transactions)
      ..where((t) => t.date.isBiggerOrEqualValue(start) & t.date.isSmallerThanValue(end))
    ).get();
    for (final tx in monthTx) {
      final day = DateTime(tx.date.year, tx.date.month, tx.date.day);
      events.putIfAbsent(day, () => []).add({
        'type': 'transaction',
        'title': 'Transaction: ${tx.type == 'income' ? '+' : '-'}${tx.amount.toStringAsFixed(0)} > ${tx.title}',
        'txType': tx.type,
        'color': tx.type == 'income' ? 'success' : 'error',
      });
    }

    // Habit completions in this month
    final monthHabits = await (select(habitCompletions)
      ..where((c) => c.completedDate.isBiggerOrEqualValue(start) & c.completedDate.isSmallerThanValue(end))
    ).get();
    // Group habit IDs per day
    final habitMap = <DateTime, Set<int>>{};
    for (final hc in monthHabits) {
      final day = DateTime(hc.completedDate.year, hc.completedDate.month, hc.completedDate.day);
      habitMap.putIfAbsent(day, () => {}).add(hc.habitId);
    }
    for (final entry in habitMap.entries) {
      events.putIfAbsent(entry.key, () => []).add({
        'type': 'habit',
        'title': '${entry.value.length} habit(s) done',
        'color': 'purple',
      });
    }

    // Routine completions in this month
    final monthRoutines = await (select(routineCompletions)
      ..where((c) => c.completedDate.isBiggerOrEqualValue(start) & c.completedDate.isSmallerThanValue(end))
    ).get();
    final routineDayMap = <DateTime, Set<int>>{};
    for (final rc in monthRoutines) {
      final day = DateTime(rc.completedDate.year, rc.completedDate.month, rc.completedDate.day);
      routineDayMap.putIfAbsent(day, () => {}).add(rc.routineItemId);
    }
    for (final entry in routineDayMap.entries) {
      events.putIfAbsent(entry.key, () => []).add({
        'type': 'routine',
        'title': '${entry.value.length} routine item(s) done',
        'color': 'warning',
      });
    }

    // Focus sessions / timer history in this month
    final monthFocus = await (select(focusSessions)
      ..where((f) => f.startTime.isBiggerOrEqualValue(start) & f.startTime.isSmallerThanValue(end))
    ).get();
    final focusDayMap = <DateTime, List<Map<String, dynamic>>>{};
    for (final f in monthFocus) {
      final day = DateTime(f.startTime.year, f.startTime.month, f.startTime.day);
      focusDayMap.putIfAbsent(day, () => []).add({
        'duration': f.durationSeconds,
        'type': f.sessionType,
      });
    }
    for (final entry in focusDayMap.entries) {
      final totalMin = entry.value.fold<int>(0, (sum, e) => sum + (e['duration'] as int)) ~/ 60;
      events.putIfAbsent(entry.key, () => []).add({
        'type': 'focus',
        'title': 'Focus: ${totalMin}min (${entry.value.length} session${entry.value.length > 1 ? 's' : ''})',
        'color': 'teal',
      });
    }

    // Debts with due dates in this month
    final monthDebts = await (select(debts)
      ..where((d) => d.dueDate.isNotNull() &
          d.dueDate.isBiggerOrEqualValue(start) &
          d.dueDate.isSmallerThanValue(end))
    ).get();
    for (final d in monthDebts) {
      final day = DateTime(d.dueDate!.year, d.dueDate!.month, d.dueDate!.day);
      final label = d.isSettled ? 'Settled' : 'Due';
      events.putIfAbsent(day, () => []).add({
        'type': 'debt',
        'title': 'Debt $label: ${d.personName} ৳${d.amount.toStringAsFixed(0)}',
        'color': d.isSettled ? 'success' : 'error',
        'isSettled': d.isSettled,
      });
    }

    // Birthdays in this month (use calendar year, not birth year; convert to local timezone)
    final allBirthdays = await getAllBirthdays();
    for (final b in allBirthdays) {
      final localDob = b.dateOfBirth.toLocal();
      if (localDob.month == month) {
        final last = daysInMonth(year, month);
        final bday = DateTime(year, month, localDob.day > last ? last : localDob.day);
        events.putIfAbsent(bday, () => []).add({
          'type': 'birthday',
          'title': "${b.personName}'s Birthday",
          'personName': b.personName,
          'color': 'pink',
          'id': b.id,
        });
      }
    }

    // Diary entries in this month
    final monthDiary = await (select(diaryEntries)
      ..where((d) => d.date.isBiggerOrEqualValue(start) & d.date.isSmallerThanValue(end))
    ).get();
    for (final de in monthDiary) {
      final day = DateTime(de.date.year, de.date.month, de.date.day);
      events.putIfAbsent(day, () => []).add({
        'id': de.id,
        'type': 'diary',
        'title': de.isLocked
            ? 'Locked entry'
            : de.title != null && de.title!.isNotEmpty
                ? de.title!
                : 'Diary entry',
        'color': 'purple',
      });
    }

    return events;
  }

  // === DAY EVENTS (detailed per-day view) ===
  Future<List<Map<String, dynamic>>> getDayEvents(DateTime day) async {
    final start = DateTime(day.year, day.month, day.day);
    final end = addDays(start, 1);
    final events = <Map<String, dynamic>>[];

    // Todos due on this day
    final dayTodos = await (select(todos)
      ..where((t) => t.dueDate.isNotNull() &
          t.dueDate.isBiggerOrEqualValue(start) &
          t.dueDate.isSmallerThanValue(end))
      ..orderBy([(t) => OrderingTerm.asc(t.sortOrder), (t) => OrderingTerm.desc(t.createdAt)])
    ).get();
    for (final t in dayTodos) {
      events.add({
        'id': t.id,
        'type': 'todo',
        'title': t.title,
        'isCompleted': t.isCompleted,
        'color': 'primary',
        'priority': t.priority,
        'description': t.description,
        'dueDate': t.dueDate,
        'remindAt': t.remindAt,
      });
    }

    // Transactions on this day
    final dayTx = await (select(transactions)
      ..where((t) => t.date.isBiggerOrEqualValue(start) & t.date.isSmallerThanValue(end))
      ..orderBy([(t) => OrderingTerm.desc(t.date)])
    ).get();
    for (final tx in dayTx) {
      events.add({
        'id': tx.id,
        'type': 'transaction',
        'title': tx.title,
        'amount': tx.amount,
        'txType': tx.type,
        'category': tx.category,
        'color': tx.type == 'income' ? 'success' : 'error',
        'date': tx.date,
      });
    }

    // Habit completions on this day (Bulk lookup to prevent N+1 query loop)
    final dayHabits = await (select(habitCompletions)
      ..where((c) => c.completedDate.isBiggerOrEqualValue(start) & c.completedDate.isSmallerThanValue(end))
    ).get();
    if (dayHabits.isNotEmpty) {
      final allHabits = await select(habits).get();
      final habitNames = {for (final h in allHabits) h.id: h.title};
      for (final hc in dayHabits) {
        events.add({
          'id': hc.id,
          'habitId': hc.habitId,
          'type': 'habit',
          'title': habitNames[hc.habitId] ?? 'Habit done',
          'color': 'purple',
          'completedDate': hc.completedDate,
        });
      }
    }

    // Routine completions on this day (Bulk lookup to prevent N+1 query loop)
    final dayRoutines = await (select(routineCompletions)
      ..where((c) => c.completedDate.isBiggerOrEqualValue(start) & c.completedDate.isSmallerThanValue(end))
    ).get();
    if (dayRoutines.isNotEmpty) {
      final allRoutineItems = await select(routineItems).get();
      final itemNames = {for (final ri in allRoutineItems) ri.id: ri.title};
      for (final rc in dayRoutines) {
        events.add({
          'id': rc.id,
          'routineItemId': rc.routineItemId,
          'type': 'routine',
          'title': itemNames[rc.routineItemId] ?? 'Routine done',
          'color': 'warning',
          'completedDate': rc.completedDate,
        });
      }
    }

    // Focus sessions on this day
    final dayFocus = await (select(focusSessions)
      ..where((f) => f.startTime.isBiggerOrEqualValue(start) & f.startTime.isSmallerThanValue(end))
      ..orderBy([(f) => OrderingTerm.desc(f.startTime)])
    ).get();
    for (final f in dayFocus) {
      final min = f.durationSeconds ~/ 60;
      final sec = f.durationSeconds % 60;
      events.add({
        'id': f.id,
        'type': 'focus',
        'title': 'Focus: ${min}m ${sec}s',
        'color': 'teal',
        'sessionType': f.sessionType,
        'startTime': f.startTime,
        'durationSeconds': f.durationSeconds,
      });
    }

    // Debts due on this day
    final dayDebts = await (select(debts)
      ..where((d) => d.dueDate.isNotNull() &
          d.dueDate.isBiggerOrEqualValue(start) &
          d.dueDate.isSmallerThanValue(end))
    ).get();
    for (final d in dayDebts) {
      events.add({
        'id': d.id,
        'type': 'debt',
        'title': '${d.personName} - ৳${d.amount.toStringAsFixed(0)}',
        'personName': d.personName,
        'phone': d.phone,
        'amount': d.amount,
        'paidAmount': d.paidAmount,
        'debtType': d.type,
        'color': d.isSettled ? 'success' : 'error',
        'isSettled': d.isSettled,
        'dueDate': d.dueDate,
      });
    }

    // Birthdays on this day (convert to local timezone)
    final allBdays = await getAllBirthdays();
    for (final b in allBdays) {
      final localDob = b.dateOfBirth.toLocal();
      final last = daysInMonth(day.year, day.month);
      if (localDob.month == day.month && (localDob.day > last ? last : localDob.day) == day.day) {
        events.add({
          'type': 'birthday',
          'title': "${b.personName}'s Birthday",
          'personName': b.personName,
          'color': 'pink',
          'id': b.id,
          'phone': b.phone,
        });
      }
    }

    // Diary entries on this day
    final dayDiary = await (select(diaryEntries)
      ..where((d) => d.date.isBiggerOrEqualValue(start) & d.date.isSmallerThanValue(end))
    ).get();
    for (final de in dayDiary) {
      events.add({
        'id': de.id,
        'type': 'diary',
        'title': de.isLocked
            ? 'Locked entry'
            : de.title != null && de.title!.isNotEmpty
                ? de.title!
                : 'Diary entry',
        'content': de.isLocked ? '' : de.content,
        'location': de.isLocked ? null : de.location,
        'weather': de.weather,
        'tags': de.isLocked ? null : de.tags,
        'wordCount': de.wordCount,
        'isLocked': de.isLocked,
        'color': 'purple',
        'createdAt': de.createdAt,
      });
    }

    return events;
  }

  // === DEBT QUERIES ===
  Stream<List<Debt>> watchAllDebts({bool? isSettled, String? type}) {
    final query = select(debts)..orderBy([
      (d) => OrderingTerm.asc(d.isSettled),
      (d) => OrderingTerm.desc(d.createdAt),
    ]);
    if (isSettled != null) {
      query.where((d) => d.isSettled.equals(isSettled));
    }
    if (type != null) {
      query.where((d) => d.type.equals(type));
    }
    return query.watch();
  }

  Future<List<Debt>> getAllDebts({bool? isSettled, String? type}) {
    final query = select(debts)..orderBy([
      (d) => OrderingTerm.asc(d.isSettled),
      (d) => OrderingTerm.desc(d.createdAt),
    ]);
    if (isSettled != null) {
      query.where((d) => d.isSettled.equals(isSettled));
    }
    if (type != null) {
      query.where((d) => d.type.equals(type));
    }
    return query.get();
  }

  Future<Debt?> getDebt(int id) =>
      (select(debts)..where((d) => d.id.equals(id))).getSingleOrNull();

  Future<int> addDebt(DebtsCompanion entry) => into(debts).insert(entry);

  Future<bool> updateDebt(DebtsCompanion entry) => transaction(() async {
        final id = entry.id.value;
        final changed = await (update(debts)..where((d) => d.id.equals(id))).write(entry);
        if (changed == 0) return false;
        await _syncDebtTransactions(id);
        await _recalculateDebt(id);
        return true;
      });

  /// Makes the wallet entries of a debt match the debt: one for the loan
  /// itself and one per repayment while it is linked, none while it is not.
  Future<void> _syncDebtTransactions(int debtId) async {
    final debt = await getDebt(debtId);
    if (debt == null) return;
    final payments = await (select(debtPayments)..where((p) => p.debtId.equals(debtId))).get();
    final given = debt.type == 'given';

    if (!debt.linkedToWallet) {
      final ids = [
        debt.linkedTransactionId,
        debt.settlementTransactionId,
        ...payments.map((p) => p.linkedTransactionId),
      ].whereType<int>().toList();
      await (delete(transactions)..where((t) => t.id.isIn(ids))).go();
      await (update(debts)..where((d) => d.id.equals(debtId))).write(
        const DebtsCompanion(linkedTransactionId: Value(null), settlementTransactionId: Value(null)),
      );
      await (update(debtPayments)..where((p) => p.debtId.equals(debtId)))
          .write(const DebtPaymentsCompanion(linkedTransactionId: Value(null)));
      return;
    }

    final loanTx = await _upsertDebtTransaction(
      debt.linkedTransactionId,
      amount: debt.amount,
      type: given ? 'expense' : 'income',
      title: 'Debt — ${debt.personName}',
      category: given ? 'Debt Given' : 'Debt Received',
      note: 'Auto-created from debt',
      date: debt.createdAt,
      walletId: debt.walletId,
    );
    await (update(debts)..where((d) => d.id.equals(debtId))).write(DebtsCompanion(linkedTransactionId: Value(loanTx)));

    for (final p in payments) {
      final settlement = p.id == debt.settlementPaymentId;
      final paymentTx = await _upsertDebtTransaction(
        p.linkedTransactionId,
        amount: p.amount,
        type: given ? 'income' : 'expense',
        title: '${settlement ? 'Debt Settled' : 'Debt Payment'} — ${debt.personName}',
        category: given ? 'Debt Payment Received' : 'Debt Payment Made',
        note: p.note,
        date: p.paidAt,
        walletId: p.walletId ?? debt.walletId,
      );
      await (update(debtPayments)..where((x) => x.id.equals(p.id)))
          .write(DebtPaymentsCompanion(linkedTransactionId: Value(paymentTx)));
    }
  }

  Future<int> _upsertDebtTransaction(
    int? id, {
    required double amount,
    required String type,
    required String title,
    required String category,
    required String? note,
    required DateTime date,
    required int? walletId,
  }) async {
    final entry = TransactionsCompanion(
      amount: Value(amount),
      type: Value(type),
      title: Value(title),
      category: Value(category),
      note: Value(note),
      date: Value(date),
      walletId: Value(walletId),
    );
    if (id != null && await (update(transactions)..where((t) => t.id.equals(id))).write(entry) > 0) return id;
    return into(transactions).insert(entry.copyWith(createdAt: Value(DateTime.now())));
  }

  Future<void> _recalculateDebt(int debtId) async {
    final debt = await getDebt(debtId);
    if (debt == null) return;
    final payments = await (select(debtPayments)..where((p) => p.debtId.equals(debtId))).get();
    final paid = payments.fold<double>(0, (sum, p) => sum + p.amount);
    await (update(debts)..where((d) => d.id.equals(debtId))).write(DebtsCompanion(
      paidAmount: Value(paid),
      // Half a paisa of slack so repeated decimals still count as fully paid.
      isSettled: Value(paid >= debt.amount - 0.005),
      updatedAt: Value(DateTime.now()),
    ));
  }

  Future<int> deleteDebt(int id) => transaction(() async {
        final debt = await getDebt(id);
        if (debt == null) return 0;
        final payments = await (select(debtPayments)..where((p) => p.debtId.equals(id))).get();
        final txIds = [
          debt.linkedTransactionId,
          debt.settlementTransactionId,
          ...payments.map((p) => p.linkedTransactionId),
        ].whereType<int>().toList();
        await _trash('debt', id, debt.personName, {
          'debts': 'id = $id',
          'debt_payments': 'debt_id = $id',
          'transactions': 'id IN (${txIds.join(', ')})',
        });
        await (delete(transactions)..where((t) => t.id.isIn(txIds))).go();
        await (delete(debtPayments)..where((p) => p.debtId.equals(id))).go();
        return (delete(debts)..where((d) => d.id.equals(id))).go();
      });

  /// Pays off whatever is left as one final payment.
  Future<void> settleDebt(int id) => transaction(() async {
        final debt = await getDebt(id);
        if (debt == null || debt.isSettled) return;
        final remaining = debt.amount - debt.paidAmount;
        if (remaining > 0) {
          final paymentId = await into(debtPayments).insert(DebtPaymentsCompanion.insert(
            debtId: id,
            amount: remaining,
            note: const Value('Settled'),
            paidAt: DateTime.now(),
            walletId: Value(debt.walletId),
          ));
          await (update(debts)..where((d) => d.id.equals(id)))
              .write(DebtsCompanion(settlementPaymentId: Value(paymentId)));
          await _syncDebtTransactions(id);
        }
        await _recalculateDebt(id);
      });

  Future<void> unsettleDebt(int id) => transaction(() async {
        final debt = await getDebt(id);
        if (debt == null) return;
        if (debt.settlementTransactionId != null) {
          await (delete(transactions)..where((t) => t.id.equals(debt.settlementTransactionId!))).go();
        }
        if (debt.settlementPaymentId != null) {
          final payment =
              await (select(debtPayments)..where((p) => p.id.equals(debt.settlementPaymentId!))).getSingleOrNull();
          if (payment?.linkedTransactionId != null) {
            await (delete(transactions)..where((t) => t.id.equals(payment!.linkedTransactionId!))).go();
          }
          await (delete(debtPayments)..where((p) => p.id.equals(debt.settlementPaymentId!))).go();
        }
        await (update(debts)..where((d) => d.id.equals(id))).write(
          const DebtsCompanion(settlementTransactionId: Value(null), settlementPaymentId: Value(null)),
        );
        await _recalculateDebt(id);
        // Reopening is an explicit choice, even when payments cover the amount.
        await (update(debts)..where((d) => d.id.equals(id))).write(const DebtsCompanion(isSettled: Value(false)));
      });

  Future<List<Debt>> getOverdueDebts() {
    final now = DateTime.now();
    final startOfToday = DateTime(now.year, now.month, now.day);
    return (select(debts)
      ..where((d) => d.isSettled.equals(false) & d.dueDate.isNotNull() & d.dueDate.isSmallerThanValue(startOfToday))
      ..orderBy([(d) => OrderingTerm.asc(d.dueDate)])
    ).get();
  }

  // === WALLET-LINKED DEBT METHODS ===

  Future<int> addDebtWithWallet(DebtsCompanion entry) => transaction(() async {
        final id = await into(debts).insert(entry.copyWith(linkedToWallet: const Value(true)));
        await _syncDebtTransactions(id);
        return id;
      });

  // Payments
  Stream<List<DebtPayment>> watchDebtPayments(int debtId) {
    return (select(debtPayments)
          ..where((p) => p.debtId.equals(debtId))
          ..orderBy([(p) => OrderingTerm.desc(p.paidAt)]))
        .watch();
  }

  Future<int> addDebtPayment(DebtPaymentsCompanion entry) => transaction(() async {
        final paymentId = await into(debtPayments).insert(entry);
        final debt = await getDebt(entry.debtId.value);
        if (debt != null && debt.linkedToWallet) await _syncDebtTransactions(debt.id);
        await _recalculateDebt(entry.debtId.value);
        return paymentId;
      });

  Future<int> deleteDebtPayment(int paymentId, int debtId) => transaction(() async {
        final payment = await (select(debtPayments)..where((p) => p.id.equals(paymentId))).getSingleOrNull();
        if (payment?.linkedTransactionId != null) {
          await (delete(transactions)..where((t) => t.id.equals(payment!.linkedTransactionId!))).go();
        }
        await (update(debts)..where((d) => d.settlementPaymentId.equals(paymentId)))
            .write(const DebtsCompanion(settlementPaymentId: Value(null)));
        final result = await (delete(debtPayments)..where((p) => p.id.equals(paymentId))).go();
        await _recalculateDebt(debtId);
        return result;
      });

  // === BIRTHDAY QUERIES ===
  Stream<List<Birthday>> watchAllBirthdays() {
    return (select(birthdays)
          ..orderBy([
            (b) => OrderingTerm.asc(b.dateOfBirth),
            (b) => OrderingTerm.asc(b.personName),
          ]))
        .watch();
  }

  Future<List<Birthday>> getAllBirthdays() {
    return (select(birthdays)
          ..orderBy([
            (b) => OrderingTerm.asc(b.dateOfBirth),
            (b) => OrderingTerm.asc(b.personName),
          ]))
        .get();
  }

  Future<int> addBirthday(BirthdaysCompanion entry) => into(birthdays).insert(entry);

  Future<bool> updateBirthday(BirthdaysCompanion entry) =>
      (update(birthdays)..where((b) => b.id.equals(entry.id.value))).write(entry).then((rows) => rows > 0);

  Future<int> deleteBirthday(int id) => (delete(birthdays)..where((b) => b.id.equals(id))).go();

  // === CONTACT QUERIES ===
  Stream<List<ContactEntry>> watchAllContactEntries({String? search}) {
    final query = select(contactEntries)
      ..orderBy([
        (c) => OrderingTerm.asc(c.displayName),
        (c) => OrderingTerm.desc(c.updatedAt),
      ]);

    if (search != null && search.trim().isNotEmpty) {
      final q = '%${search.trim()}%';
      query.where((c) => c.displayName.like(q) | c.phone.like(q));
    }

    return query.watch();
  }

  Future<List<ContactEntry>> getAllContactEntries() {
    return (select(contactEntries)
          ..orderBy([
            (c) => OrderingTerm.asc(c.displayName),
            (c) => OrderingTerm.desc(c.updatedAt),
          ]))
        .get();
  }

  Future<ContactEntry?> getContactByExternalId(String externalId) {
    return (select(contactEntries)..where((c) => c.externalContactId.equals(externalId))..limit(1)).getSingleOrNull();
  }

  Future<ContactEntry?> getContactByNormalizedPhone(String normalizedPhone) {
    return (select(contactEntries)..where((c) => c.normalizedPhone.equals(normalizedPhone))..limit(1)).getSingleOrNull();
  }

  Future<int> addContactEntry(ContactEntriesCompanion entry) => into(contactEntries).insert(entry);

  Future<bool> updateContactEntry(ContactEntriesCompanion entry) =>
      (update(contactEntries)..where((c) => c.id.equals(entry.id.value))).write(entry).then((rows) => rows > 0);

  Future<int> deleteContactEntry(int id) => (delete(contactEntries)..where((c) => c.id.equals(id))).go();

  // === DIARY / JOURNAL QUERIES ===
  Stream<List<DiaryEntry>> watchAllDiaryEntries({String? tag, bool? isFavorite, String? search}) {
    final query = select(diaryEntries)..orderBy([(d) => OrderingTerm.desc(d.date), (d) => OrderingTerm.desc(d.createdAt)]);
    if (isFavorite != null) {
      query.where((d) => d.isFavorite.equals(isFavorite));
    }
    return query.watch().map((list) {
      var result = list;
      if (tag != null && tag.isNotEmpty) {
        result = result.where((d) => _diaryTags(d.tags).contains(tag)).toList();
      }
      if (search != null && search.trim().isNotEmpty) {
        final q = search.trim().toLowerCase();
        // Matching a locked entry would reveal what it says.
        result = result.where((d) => !d.isLocked && (
          (d.title?.toLowerCase().contains(q) ?? false) ||
          d.content.toLowerCase().contains(q) ||
          (d.location?.toLowerCase().contains(q) ?? false) ||
          (d.tags?.toLowerCase().contains(q) ?? false)
        )).toList();
      }
      return result;
    });
  }

  static Set<String> _diaryTags(String? tags) => (tags ?? '')
      .split(',')
      .map((t) => t.trim().replaceAll('#', ''))
      .where((t) => t.isNotEmpty)
      .toSet();

  Future<List<DiaryEntry>> getAllDiaryEntries() =>
      (select(diaryEntries)..orderBy([(d) => OrderingTerm.desc(d.date), (d) => OrderingTerm.desc(d.createdAt)])).get();

  Future<DiaryEntry?> getDiaryEntryForDate(DateTime date) {
    final start = DateTime(date.year, date.month, date.day);
    final end = addDays(start, 1);
    return (select(diaryEntries)
      ..where((d) => d.date.isBiggerOrEqualValue(start) & d.date.isSmallerThanValue(end))
      ..limit(1)
    ).getSingleOrNull();
  }

  Future<List<DiaryEntry>> getOnThisDayEntries(DateTime targetDate) async {
    final all = await getAllDiaryEntries();
    return all.where((e) {
      final eDate = e.date;
      return eDate.month == targetDate.month &&
          eDate.day == targetDate.day &&
          eDate.year != targetDate.year;
    }).toList();
  }

  Future<int> addDiaryEntry(DiaryEntriesCompanion entry) => into(diaryEntries).insert(entry);

  Future<bool> updateDiaryEntry(DiaryEntriesCompanion entry) =>
      (update(diaryEntries)..where((d) => d.id.equals(entry.id.value))).write(entry).then((rows) => rows > 0);

  Future<int> deleteDiaryEntry(int id) => transaction(() async {
        final entry = await (select(diaryEntries)..where((d) => d.id.equals(id))).getSingleOrNull();
        if (entry == null) return 0;
        // The title of a locked entry is private too.
        final title = entry.isLocked ? 'Locked entry' : (entry.title ?? '').trim();
        await _trash('diary', id, title.isEmpty ? 'Diary entry' : title, {'diary_entries': 'id = $id'});
        return (delete(diaryEntries)..where((d) => d.id.equals(id))).go();
      });

  Future<void> toggleDiaryFavorite(int id, bool favorite) =>
      (update(diaryEntries)..where((d) => d.id.equals(id))).write(DiaryEntriesCompanion(isFavorite: Value(favorite)));

  Future<void> toggleDiaryLock(int id, bool locked) =>
      (update(diaryEntries)..where((d) => d.id.equals(id))).write(DiaryEntriesCompanion(isLocked: Value(locked)));

  Future<int> getDiaryStreak() async {
    final all = await getAllDiaryEntries();
    if (all.isEmpty) return 0;

    final dates = all.map((e) => DateTime(e.date.year, e.date.month, e.date.day)).toSet().toList()
      ..sort((a, b) => b.compareTo(a));

    final today = DateTime.now();
    final todayDate = DateTime(today.year, today.month, today.day);
    final yesterdayDate = addDays(todayDate, -1);

    if (!dates.contains(todayDate) && !dates.contains(yesterdayDate)) {
      return 0;
    }

    int streak = 0;
    DateTime checkDate = dates.contains(todayDate) ? todayDate : yesterdayDate;

    for (final d in dates) {
      if (d == checkDate) {
        streak++;
        checkDate = addDays(checkDate, -1);
      } else if (d.isBefore(checkDate)) {
        break;
      }
    }

    return streak;
  }

  Future<Map<String, dynamic>> getDiaryStats() async {
    final all = await getAllDiaryEntries();
    int totalWords = 0;
    for (final e in all) {
      totalWords += e.wordCount;
    }
    final streak = await getDiaryStreak();
    final monthAgo = addDays(startOfDay(DateTime.now()), -29);
    final moods = <int, int>{};
    for (final e in all) {
      if (e.mood == null || e.date.isBefore(monthAgo)) continue;
      moods[e.mood!] = (moods[e.mood!] ?? 0) + 1;
    }
    return {
      'moods': moods,
      'totalEntries': all.length,
      'totalWords': totalWords,
      'streak': streak,
    };
  }
}
