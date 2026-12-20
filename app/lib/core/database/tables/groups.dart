import 'package:drift/drift.dart';

/// Locally cached expense groups.
class Groups extends Table {
  /// Server group id.
  TextColumn get id => text()();

  /// Group name.
  TextColumn get name => text()();

  /// ISO currency code for the group.
  TextColumn get currency => text()();

  /// Icon identifier.
  TextColumn get icon => text()();

  /// Group accent colour value.
  IntColumn get color => integer()();

  /// Whether balances are simplified into fewer transfers.
  BoolColumn get simplifyDebts =>
      boolean().withDefault(const Constant(false))();

  /// User id of the group creator.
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
