import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:tod/core/database/app_database.dart';
import 'package:tod/core/utils/recurrence.dart';

import 'support/test_database.dart';

int unix(DateTime d) => d.millisecondsSinceEpoch ~/ 1000;

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  final now = DateTime.now();
  late AppDatabase db;
  setUp(() => db = memoryDatabase());
  tearDown(() => db.close());

  Future<double> walletChange(int wallet) async {
    final txs = await db.select(db.transactions).get();
    return txs
        .where((t) => t.walletId == wallet)
        .fold<double>(0, (sum, t) => sum + (t.type == 'income' ? t.amount : -t.amount));
  }

  Future<int> wallet(String name) => db.addWallet(WalletsCompanion.insert(name: name, createdAt: now));

  Future<int> linkedDebt(int walletId, {double amount = 1000}) => db.addDebtWithWallet(DebtsCompanion(
        personName: const Value('Rahim'),
        amount: Value(amount),
        type: const Value('given'),
        walletId: Value(walletId),
        createdAt: Value(now),
        updatedAt: Value(now),
      ));

  Future<int> pay(int debt, double amount) =>
      db.addDebtPayment(DebtPaymentsCompanion.insert(debtId: debt, amount: amount, paidAt: now));

  group('recurrence', () {
    test('monthly on the 31st returns to the 31st', () {
      final anchor = DateTime(2026, 1, 31);
      var d = anchor;
      final seen = <int>[];
      for (var i = 0; i < 4; i++) {
        d = nextOccurrence(d, 'monthly', anchor: anchor);
        seen.add(d.day);
      }
      expect(seen, [28, 31, 30, 31]);
      expect(d.month, 5);
    });
    test('29 February yearly and birthdays', () {
      expect(nextOccurrence(DateTime(2024, 2, 29), 'yearly'), DateTime(2025, 2, 28));
      expect(nextBirthday(DateTime(2000, 2, 29), DateTime(2026, 2, 1)), DateTime(2026, 2, 28));
      expect(nextBirthday(DateTime(2000, 1, 5), DateTime(2026, 2, 1)), DateTime(2027, 1, 5));
    });
    test('weekdays skips the weekend', () {
      expect(nextOccurrence(DateTime(2026, 12, 25), 'weekdays'), DateTime(2026, 12, 28));
    });
  });

  group('upgrade', () {
    for (final v in [4, 9, 12, 14, 19, 20]) {
      test('from schema $v has every table and column', () async {
        final old = databaseFromFixture(v);
        for (final t in old.allTables) {
          await old.customSelect('SELECT ${t.$columns.map((c) => '"${c.name}"').join(',')} FROM "${t.actualTableName}"').get();
        }
        await old.close();
      });
    }

    test('from 19 keeps data, builds rules, repairs orphans and settled debts', () async {
      final d = unix(DateTime(2026, 1, 31));
      final old = databaseFromFixture(19, seed: [
        "INSERT INTO notes (id,title,content,created_at,updated_at) VALUES (1,'keep','x',$d,$d)",
        "INSERT INTO note_versions (note_id,title,content,created_at) VALUES (1,'v','x',$d),(99,'orphan','x',$d)",
        "INSERT INTO transactions (amount,type,title,category,date,is_recurring,recurring_pattern,created_at) VALUES (100,'expense','Rent','Bills',$d,1,'monthly',$d)",
        "INSERT INTO debts (id,person_name,amount,paid_amount,type,is_settled,created_at,updated_at) VALUES (1,'A',500,200,'given',1,$d,$d)",
        "INSERT INTO debt_payments (debt_id,amount,paid_at) VALUES (1,200,$d)",
      ]);
      expect((await old.select(old.notes).get()).single.title, 'keep');
      expect((await old.select(old.noteVersions).get()).length, 1);
      final rule = (await old.select(old.recurringRules).get()).single;
      expect(rule.nextDate, DateTime(2026, 2, 28));
      final debt = (await old.getDebt(1))!;
      expect((debt.isSettled, debt.paidAmount), (true, 500.0));
      expect((await old.select(old.debtPayments).get()).length, 2);
      await old.close();
    });
  });

  group('debts', () {
    test('loan, repayment and settlement move the chosen wallet', () async {
      final w = await wallet('Cash');
      final id = await linkedDebt(w);
      expect(await walletChange(w), -1000);
      await pay(id, 400);
      expect(await walletChange(w), -600);
      await db.settleDebt(id);
      expect(await walletChange(w), 0);
      final d = (await db.getDebt(id))!;
      expect((d.isSettled, d.paidAmount), (true, 1000.0));
    });
    test('reopening undoes only the settlement', () async {
      final w = await wallet('Cash');
      final id = await linkedDebt(w);
      await pay(id, 400);
      await db.settleDebt(id);
      await db.unsettleDebt(id);
      final d = (await db.getDebt(id))!;
      expect((d.isSettled, d.paidAmount), (false, 400.0));
      expect(await walletChange(w), -600);
    });
    test('delete removes every linked transaction and undo restores them', () async {
      final w = await wallet('Cash');
      final id = await linkedDebt(w);
      await pay(id, 400);
      await db.deleteDebt(id);
      expect(await db.select(db.transactions).get(), isEmpty);
      expect(await db.undoDelete('debt', id), isTrue);
      expect(await walletChange(w), -600);
      expect((await db.getDebt(id))!.paidAmount, 400);
    });
    test('unlinking removes entries, relinking recreates them', () async {
      final w = await wallet('Cash');
      final id = await linkedDebt(w);
      await pay(id, 400);
      await db.updateDebt(DebtsCompanion(id: Value(id), linkedToWallet: const Value(false)));
      expect(await db.select(db.transactions).get(), isEmpty);
      await db.updateDebt(DebtsCompanion(id: Value(id), linkedToWallet: const Value(true)));
      expect(await walletChange(w), -600);
    });
    test('raising the amount of a paid debt reopens it', () async {
      final id = await linkedDebt(await wallet('Cash'));
      await pay(id, 1000);
      expect((await db.getDebt(id))!.isSettled, isTrue);
      await db.updateDebt(DebtsCompanion(id: Value(id), amount: const Value(1500)));
      expect((await db.getDebt(id))!.isSettled, isFalse);
    });
  });

  group('recurring transactions', () {
    TransactionsCompanion tx(DateTime date, {double amount = 100}) => TransactionsCompanion(
          amount: Value(amount),
          type: const Value('expense'),
          title: const Value('Rent'),
          category: const Value('Bills'),
          date: Value(date),
          isRecurring: const Value(true),
          recurringPattern: const Value('monthly'),
          createdAt: Value(now),
        );
    Future<List<Transaction>> all() =>
        (db.select(db.transactions)..orderBy([(t) => OrderingTerm.asc(t.date)])).get();

    test('generates once per month, then not again', () async {
      await db.saveTransaction(tx(DateTime(2026, 1, 31)));
      expect(await db.generateDueRecurring(now: DateTime(2026, 4, 30)), 3);
      expect(await db.generateDueRecurring(now: DateTime(2026, 4, 30)), 0);
      expect((await all()).map((t) => (t.date.month, t.date.day)), [(1, 31), (2, 28), (3, 31), (4, 30)]);
    });
    test('editing the amount changes the series instead of adding one', () async {
      await db.saveTransaction(tx(DateTime(2026, 1, 5)));
      await db.generateDueRecurring(now: DateTime(2026, 2, 5));
      final latest = (await all()).last;
      await db.saveTransaction(tx(latest.date, amount: 150).copyWith(id: Value(latest.id)));
      expect(await db.generateDueRecurring(now: DateTime(2026, 3, 5)), 1);
      expect((await all()).map((t) => t.amount), [100, 150, 150]);
    });
    test('a deleted occurrence stays deleted and turning it off stops the series', () async {
      await db.saveTransaction(tx(DateTime(2026, 1, 5)));
      await db.generateDueRecurring(now: DateTime(2026, 2, 5));
      await db.deleteTransaction((await all()).last.id);
      expect(await db.generateDueRecurring(now: DateTime(2026, 2, 20)), 0);
      final first = (await all()).single;
      await db.saveTransaction(tx(first.date).copyWith(id: Value(first.id), isRecurring: const Value(false)));
      expect(await db.generateDueRecurring(now: DateTime(2026, 6, 5)), 0);
    });
  });

  group('tasks', () {
    Future<int> recurring(DateTime due) => db.addTodo(TodosCompanion(
          title: const Value('t'),
          dueDate: Value(due),
          remindAt: Value(due.subtract(const Duration(hours: 1))),
          isRecurring: const Value(true),
          recurringPattern: const Value('daily'),
          createdAt: Value(now),
          updatedAt: Value(now),
        ));

    test('an overdue recurring task moves to a date that is not in the past', () async {
      final next = await db.completeTodoWithRecurrence(await recurring(addDays(now, -5)), true);
      expect(isSameDay(next!.dueDate!, now), isTrue);
      expect(next.dueDate!.difference(next.remindAt!), const Duration(hours: 1));
    });
    test('uncheck and recheck does not duplicate the next task', () async {
      final id = await recurring(now);
      await db.completeTodoWithRecurrence(id, true);
      await db.completeTodoWithRecurrence(id, false);
      expect((await db.select(db.todos).get()).length, 1);
      await db.completeTodoWithRecurrence(id, true);
      expect((await db.select(db.todos).get()).length, 2);
    });
  });

  group('trash and foreign keys', () {
    test('deleting a note removes its versions; restoring brings both back', () async {
      final id = await db.addNote(NotesCompanion.insert(title: 'n', createdAt: now, updatedAt: now));
      await db.addNoteVersion(NoteVersionsCompanion.insert(noteId: id, title: 'old', createdAt: now));
      await db.deleteNote(id);
      expect(await db.select(db.noteVersions).get(), isEmpty);
      await db.undoDelete('note', id);
      expect((await db.select(db.noteVersions).get()).single.title, 'old');
      expect(await db.select(db.trashItems).get(), isEmpty);
    });
    test('a routine with history can be deleted and restored', () async {
      final r = await db.addRoutine(RoutinesCompanion.insert(title: 'r', createdAt: now));
      final i = await db.addRoutineItem(RoutineItemsCompanion.insert(routineId: r, title: 'i'));
      await db.addRoutineSubTask(RoutineSubTasksCompanion.insert(routineItemId: i, title: 's', createdAt: now));
      await db.markRoutineItemCompleted(i);
      await db.markRoutineItemCompleted(i);
      expect((await db.select(db.routineCompletions).get()).length, 1);
      await db.addFocusSession(FocusSessionsCompanion.insert(
          durationSeconds: 5, startTime: now, endTime: now, routineItemId: Value(i)));
      await db.deleteRoutine(r);
      expect(await db.select(db.routineCompletions).get(), isEmpty);
      await db.undoDelete('routine', r);
      expect((await db.select(db.routineSubTasks).get()).length, 1);
    });
    test('old trash is purged', () async {
      final id = await db.addNote(NotesCompanion.insert(title: 'n', createdAt: now, updatedAt: now));
      await db.deleteNote(id);
      expect(await db.purgeExpiredTrash(), 0);
      expect(await db.purgeExpiredTrash(now: now.add(const Duration(days: 31))), 1);
    });
    test('folder deletion moves its links to trash', () async {
      final f = await db.addLinkFolder(LinkFoldersCompanion.insert(name: 'Work', createdAt: now));
      final l = await db.addLink(LinksCompanion.insert(title: 'a', url: 'u', createdAt: now, folderId: Value(f)));
      await db.deleteLinkFolder(f);
      expect(await db.select(db.links).get(), isEmpty);
      expect(await db.undoDelete('link', l), isTrue);
      expect((await db.select(db.links).get()).single.folderId, null);
    });
  });

  test('routine subtasks ticked yesterday are open today', () async {
    final r = await db.addRoutine(RoutinesCompanion.insert(title: 'r', createdAt: now));
    final i = await db.addRoutineItem(RoutineItemsCompanion.insert(routineId: r, title: 'i'));
    final s = await db.addRoutineSubTask(RoutineSubTasksCompanion.insert(routineItemId: i, title: 's', createdAt: now));
    await db.toggleRoutineSubTask(s, true);
    expect((await db.watchRoutineSubTasks(i).first).single.isCompleted, isTrue);
    expect((await db.select(db.routineCompletions).get()).length, 1);
    await db.updateRoutineSubTask(RoutineSubTasksCompanion(id: Value(s), completedOn: Value(addDays(now, -1))));
    expect((await db.watchRoutineSubTasks(i).first).single.isCompleted, isFalse);
  });

  test('deleting a wallet keeps its transactions', () async {
    final w = await wallet('Cash');
    await db.addTransaction(TransactionsCompanion.insert(
        amount: 5, type: 'expense', title: 't', category: 'Food', date: now, createdAt: now, walletId: Value(w)));
    await db.deleteWallet(w);
    expect((await db.select(db.transactions).get()).single.walletId, null);
  });
}
