import 'package:drift/drift.dart';

/// Locally cached profile rows for the signed-in user and co-members.
class Profiles extends Table {
  /// Server user id.
  TextColumn get id => text()();

  /// Email address; empty for co-member public profiles.
  TextColumn get email => text()();

  /// Display name shown in the UI.
  TextColumn get displayName => text()();

  /// Deterministic avatar tone index.
  IntColumn get avatarColor => integer()();

  /// Preferred locale code.
  TextColumn get locale => text()();

  /// JSON-encoded notification preferences.
  TextColumn get notificationPrefs => text()();

  /// Last server version observed.
  IntColumn get serverVersion => integer()();

  /// Last update timestamp from the server.
  DateTimeColumn get updatedAt => dateTime()();

  /// Soft-delete marker.
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}
