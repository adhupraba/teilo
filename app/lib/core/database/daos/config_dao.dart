import 'package:drift/drift.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/database/tables/cached_config.dart';

part 'config_dao.g.dart';

/// Access to the single-row cached server configuration.
@DriftAccessor(tables: [CachedConfig])
class ConfigDao extends DatabaseAccessor<AppDatabase> with _$ConfigDaoMixin {
  /// Creates a DAO bound to [attachedDatabase].
  new(super.attachedDatabase);

  /// Singleton row id of the cached configuration.
  static const int singletonId = 1;

  /// Returns the cached configuration, or `null` when none is stored.
  Future<CachedConfigData?> get() {
    final query = select(cachedConfig)
      ..where((row) => row.id.equals(singletonId));
    return query.getSingleOrNull();
  }

  /// Watches the cached configuration, emitting `null` when absent.
  Stream<CachedConfigData?> watch() {
    final query = select(cachedConfig)
      ..where((row) => row.id.equals(singletonId));
    return query.watchSingleOrNull();
  }

  /// Inserts or replaces the singleton cached configuration.
  Future<void> save({required String json, required DateTime fetchedAt}) async {
    await into(cachedConfig).insertOnConflictUpdate(
      CachedConfigCompanion(
        id: const Value(singletonId),
        json: Value(json),
        fetchedAt: Value(fetchedAt),
      ),
    );
  }

  /// Removes the cached configuration.
  Future<void> clear() async {
    await delete(cachedConfig).go();
  }
}
