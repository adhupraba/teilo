import 'package:drift/drift.dart';

/// Small key-value store for local sync metadata.
class LocalMeta extends Table {
  /// Metadata key.
  TextColumn get key => text()();

  /// Metadata value.
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}
