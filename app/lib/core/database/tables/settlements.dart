import 'package:drift/drift.dart';

/// Locally cached settlement payments.
class Settlements extends Table {
  /// Server settlement id.
  TextColumn get id => text()();

  /// Owning group id.
  TextColumn get groupId => text()();

  /// Payer user id.
  TextColumn get fromUserId => text()();

  /// Recipient user id.
  TextColumn get toUserId => text()();

  /// Amount transferred in minor currency units.
  IntColumn get amountMinor => integer()();

  /// ISO currency code.
  TextColumn get currency => text()();

  /// Calendar date as a `YYYY-MM-DD` string.
  TextColumn get settlementDate => text()();

  /// Optional note.
  TextColumn get note => text().nullable()();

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
