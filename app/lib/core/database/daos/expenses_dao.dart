import 'package:drift/drift.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/database/tables/expense_payers.dart';
import 'package:teilo/core/database/tables/expense_splits.dart';
import 'package:teilo/core/database/tables/expenses.dart';
import 'package:teilo/core/database/tables/groups.dart';

part 'expenses_dao.g.dart';

/// Reads and writes expenses together with their payers and splits.
@DriftAccessor(tables: [Expenses, ExpensePayers, ExpenseSplits, Groups])
class ExpensesDao extends DatabaseAccessor<AppDatabase>
    with _$ExpensesDaoMixin {
  /// Creates a DAO bound to [attachedDatabase].
  new(super.attachedDatabase);

  /// Watches non-deleted expenses of an active group.
  Stream<List<Expense>> watchExpenses(String groupId) {
    final query =
        select(expenses)
            .join([innerJoin(groups, groups.id.equalsExp(expenses.groupId))])
          ..where(
            expenses.groupId.equals(groupId) &
                expenses.deleted.equals(false) &
                groups.deleted.equals(false),
          )
          ..orderBy([
            OrderingTerm.desc(expenses.expenseDate),
            OrderingTerm.asc(expenses.id),
          ]);
    return query.watch().map(
      (rows) => rows.map((row) => row.readTable(expenses)).toList(),
    );
  }

  /// Watches a single non-deleted expense in an active group.
  Stream<Expense?> watchExpense(String id) {
    final query =
        select(expenses)
            .join([innerJoin(groups, groups.id.equalsExp(expenses.groupId))])
          ..where(
            expenses.id.equals(id) &
                expenses.deleted.equals(false) &
                groups.deleted.equals(false),
          );
    return query.watch().map((rows) {
      return rows.isEmpty ? null : rows.first.readTable(expenses);
    });
  }

  /// Returns non-deleted expenses of an active group.
  Future<List<Expense>> getExpenses(String groupId) async {
    final query =
        select(expenses)
            .join([innerJoin(groups, groups.id.equalsExp(expenses.groupId))])
          ..where(
            expenses.groupId.equals(groupId) &
                expenses.deleted.equals(false) &
                groups.deleted.equals(false),
          )
          ..orderBy([
            OrderingTerm.desc(expenses.expenseDate),
            OrderingTerm.asc(expenses.id),
          ]);
    final rows = await query.get();
    return rows.map((row) => row.readTable(expenses)).toList();
  }

  /// Returns a single non-deleted expense in an active group.
  Future<Expense?> getExpense(String id) {
    final query =
        select(expenses)
            .join([innerJoin(groups, groups.id.equalsExp(expenses.groupId))])
          ..where(
            expenses.id.equals(id) &
                expenses.deleted.equals(false) &
                groups.deleted.equals(false),
          );
    return query.getSingleOrNull().then((row) => row?.readTable(expenses));
  }

  /// Watches payers of a non-deleted expense in an active group.
  Stream<List<ExpensePayer>> watchPayers(String expenseId) {
    final query =
        select(expensePayers).join([
            innerJoin(expenses, expenses.id.equalsExp(expensePayers.expenseId)),
            innerJoin(groups, groups.id.equalsExp(expenses.groupId)),
          ])
          ..where(
            expensePayers.expenseId.equals(expenseId) &
                expenses.deleted.equals(false) &
                groups.deleted.equals(false),
          )
          ..orderBy([OrderingTerm.asc(expensePayers.userId)]);
    return query.watch().map(
      (rows) => rows.map((row) => row.readTable(expensePayers)).toList(),
    );
  }

  /// Watches splits of a non-deleted expense in an active group.
  Stream<List<ExpenseSplit>> watchSplits(String expenseId) {
    final query =
        select(expenseSplits).join([
            innerJoin(expenses, expenses.id.equalsExp(expenseSplits.expenseId)),
            innerJoin(groups, groups.id.equalsExp(expenses.groupId)),
          ])
          ..where(
            expenseSplits.expenseId.equals(expenseId) &
                expenses.deleted.equals(false) &
                groups.deleted.equals(false),
          )
          ..orderBy([OrderingTerm.asc(expenseSplits.userId)]);
    return query.watch().map(
      (rows) => rows.map((row) => row.readTable(expenseSplits)).toList(),
    );
  }

  /// Returns payers of [expenseId].
  Future<List<ExpensePayer>> getPayers(String expenseId) async {
    final query =
        select(expensePayers).join([
            innerJoin(expenses, expenses.id.equalsExp(expensePayers.expenseId)),
            innerJoin(groups, groups.id.equalsExp(expenses.groupId)),
          ])
          ..where(
            expensePayers.expenseId.equals(expenseId) &
                expenses.deleted.equals(false) &
                groups.deleted.equals(false),
          )
          ..orderBy([OrderingTerm.asc(expensePayers.userId)]);
    final rows = await query.get();
    return rows.map((row) => row.readTable(expensePayers)).toList();
  }

  /// Returns splits of [expenseId].
  Future<List<ExpenseSplit>> getSplits(String expenseId) async {
    final query =
        select(expenseSplits).join([
            innerJoin(expenses, expenses.id.equalsExp(expenseSplits.expenseId)),
            innerJoin(groups, groups.id.equalsExp(expenses.groupId)),
          ])
          ..where(
            expenseSplits.expenseId.equals(expenseId) &
                expenses.deleted.equals(false) &
                groups.deleted.equals(false),
          )
          ..orderBy([OrderingTerm.asc(expenseSplits.userId)]);
    final rows = await query.get();
    return rows.map((row) => row.readTable(expenseSplits)).toList();
  }

  /// Inserts or replaces [expense] without touching payers or splits.
  Future<void> upsertExpense(ExpensesCompanion expense) {
    return into(expenses).insertOnConflictUpdate(expense);
  }

  /// Replaces all payers and splits for [expenseId] in one transaction.
  Future<void> replaceExpenseParts(
    String expenseId, {
    required List<ExpensePayersCompanion> payers,
    required List<ExpenseSplitsCompanion> splits,
  }) {
    return transaction(() async {
      await (delete(
        expensePayers,
      )..where((row) => row.expenseId.equals(expenseId))).go();
      await (delete(
        expenseSplits,
      )..where((row) => row.expenseId.equals(expenseId))).go();
      if (payers.isNotEmpty) {
        await batch((batch) => batch.insertAll(expensePayers, payers));
      }
      if (splits.isNotEmpty) {
        await batch((batch) => batch.insertAll(expenseSplits, splits));
      }
    });
  }

  /// Upserts [expense] and replaces its payers and splits atomically.
  Future<void> upsertExpenseWithParts(
    String expenseId,
    ExpensesCompanion expense, {
    required List<ExpensePayersCompanion> payers,
    required List<ExpenseSplitsCompanion> splits,
  }) {
    return transaction(() async {
      await upsertExpense(expense);
      await replaceExpenseParts(expenseId, payers: payers, splits: splits);
    });
  }

  /// Marks [id] as soft-deleted at the given server version and timestamp.
  Future<void> softDeleteExpense(
    String id, {
    required int serverVersion,
    required DateTime updatedAt,
  }) async {
    await (update(expenses)..where((row) => row.id.equals(id))).write(
      ExpensesCompanion(
        deleted: const Value(true),
        serverVersion: Value(serverVersion),
        updatedAt: Value(updatedAt),
      ),
    );
  }
}
