import 'package:drift/drift.dart';

/// Users who paid toward an expense.
class ExpensePayers extends Table {
  /// Owning expense id.
  TextColumn get expenseId => text()();

  /// Payer user id.
  TextColumn get userId => text()();

  /// Paid amount in minor currency units.
  IntColumn get amountMinor => integer()();

  @override
  Set<Column> get primaryKey => {expenseId, userId};
}
