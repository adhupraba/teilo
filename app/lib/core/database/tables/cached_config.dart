import 'package:drift/drift.dart';

/// Single-row cache of the last fetched server configuration.
class CachedConfig extends Table {
  /// Singleton row id, always 1.
  IntColumn get id => integer().withDefault(const Constant(1))();

  /// Raw JSON response body from `/v1/config`.
  TextColumn get json => text()();

  /// When the configuration was fetched.
  DateTimeColumn get fetchedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}
