import 'package:drift/drift.dart';

/// Membership rows joining users to groups, retained after leaving.
class GroupMembers extends Table {
  /// Group identifier.
  TextColumn get groupId => text()();

  /// Member user id.
  TextColumn get userId => text()();

  /// Member role (`owner`, `member`).
  TextColumn get role => text()();

  /// Whether the member muted this group's notifications.
  BoolColumn get muted => boolean().withDefault(const Constant(false))();

  /// Timestamp when the member joined.
  DateTimeColumn get joinedAt => dateTime()();

  /// Timestamp when the member left or was removed, if ever.
  DateTimeColumn get leftAt => dateTime().nullable()();

  /// Last server version observed.
  IntColumn get serverVersion => integer()();

  /// Last update timestamp from the server.
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {groupId, userId};
}
