import 'package:drift/drift.dart';

/// Locally cached expenses.
class Expenses extends Table {
  /// Server expense id.
  TextColumn get id => text()();

  /// Owning group id.
  TextColumn get groupId => text()();

  /// Expense description.
  TextColumn get description => text()();

  /// Total amount in minor currency units.
  IntColumn get amountMinor => integer()();

  /// ISO currency code.
  TextColumn get currency => text()();

  /// Category code.
  TextColumn get category => text()();

  /// Calendar date as a `YYYY-MM-DD` string.
  TextColumn get expenseDate => text()();

  /// Optional notes.
  TextColumn get notes => text().nullable()();

  /// Split mode (`equal`, `percent`, `shares`, `exact`, ...).
  TextColumn get splitMode => text()();

  /// User id of the creator.
  TextColumn get createdBy => text()();

  /// Last server version observed.
  IntColumn get serverVersion => integer()();

  /// Last update timestamp from the server.
  DateTimeColumn get updatedAt => dateTime()();

  /// Soft-delete marker.
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}
