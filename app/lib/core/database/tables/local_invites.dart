import 'package:drift/drift.dart';

/// Device-local cache of invite link metadata and URLs created on this device.
class LocalInvites extends Table {
  /// Server invite id.
  TextColumn get id => text()();

  /// Owning group id.
  TextColumn get groupId => text()();

  /// Shareable URL, retained only for active links created on this device.
  TextColumn get url => text().nullable()();

  /// Invite expiry timestamp.
  DateTimeColumn get expiresAt => dateTime()();

  /// Maximum number of uses allowed by the server.
  IntColumn get maxUses => integer()();

  /// Number of uses reported by the server.
  IntColumn get uses => integer()();

  /// Creation timestamp from the server.
  DateTimeColumn get createdAt => dateTime()();

  /// Whether the link was revoked, expired, exhausted or pruned by refresh.
  BoolColumn get revoked => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}
