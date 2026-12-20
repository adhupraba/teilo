import 'package:drift/drift.dart';

/// Locally cached expense comments.
class Comments extends Table {
  /// Server comment id.
  TextColumn get id => text()();

  /// Owning group id.
  TextColumn get groupId => text()();

  /// Expense the comment belongs to.
  TextColumn get expenseId => text()();

  /// Comment author user id.
  TextColumn get authorId => text()();

  /// Comment body.
  TextColumn get body => text()();

  /// Last server version observed.
  IntColumn get serverVersion => integer()();

  /// Creation timestamp from the server.
  DateTimeColumn get createdAt => dateTime()();

  /// Last update timestamp from the server.
  DateTimeColumn get updatedAt => dateTime()();

  /// Soft-delete marker.
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}
