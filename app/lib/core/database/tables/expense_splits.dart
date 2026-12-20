import 'package:drift/drift.dart';

/// Per-user split shares for an expense.
class ExpenseSplits extends Table {
  /// Owning expense id.
  TextColumn get expenseId => text()();

  /// Participant user id.
  TextColumn get userId => text()();

  /// Allocated share in minor currency units.
  IntColumn get amountMinor => integer()();

  /// Optional user-entered split input value.
  IntColumn get inputValue => integer().nullable()();

  @override
  Set<Column> get primaryKey => {expenseId, userId};
}
