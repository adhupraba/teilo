import 'package:drift/drift.dart';

/// Append-only activity feed entries cached locally.
class Activities extends Table {
  /// Server activity id.
  TextColumn get id => text()();

  /// Owning group id.
  TextColumn get groupId => text()();

  /// Activity type code.
  TextColumn get type => text()();

  /// User id that performed the action.
  TextColumn get actorId => text()();

  /// Related expense id, if any.
  TextColumn get expenseId => text().nullable()();

  /// Related settlement id, if any.
  TextColumn get settlementId => text().nullable()();

  /// Related comment id, if any.
  TextColumn get commentId => text().nullable()();

  /// JSON-encoded activity payload.
  TextColumn get payload => text()();

  /// Creation timestamp from the server.
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}
