import 'package:drift/drift.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/database/tables/local_meta.dart';

part 'local_meta_dao.g.dart';

/// Key-value access to persisted sync metadata.
@DriftAccessor(tables: [LocalMeta])
class LocalMetaDao extends DatabaseAccessor<AppDatabase>
    with _$LocalMetaDaoMixin {
  /// Creates a DAO bound to [attachedDatabase].
  new(super.attachedDatabase);

  /// Reads the value for [key], or `null` when absent.
  Future<String?> get(String key) async {
    final query = select(localMeta)..where((row) => row.key.equals(key));
    final row = await query.getSingleOrNull();
    return row?.value;
  }

  /// Inserts or replaces the value for [key].
  Future<void> set(String key, String value) async {
    await into(
      localMeta,
    ).insertOnConflictUpdate(LocalMetaCompanion.insert(key: key, value: value));
  }

  /// Removes [key] if present.
  Future<void> remove(String key) async {
    await (delete(localMeta)..where((row) => row.key.equals(key))).go();
  }

  /// Reads every metadata pair.
  Future<Map<String, String>> getAll() async {
    final rows = await select(localMeta).get();
    return {for (final row in rows) row.key: row.value};
  }

  /// Watches every metadata pair, ordered by key.
  Stream<Map<String, String>> watchAll() {
    final query = select(localMeta)
      ..orderBy([(row) => OrderingTerm.asc(row.key)]);
    return query.watch().map(
      (rows) => {for (final row in rows) row.key: row.value},
    );
  }

  /// Watches the value for [key], emitting `null` when absent.
  Stream<String?> watchValue(String key) {
    final query = select(localMeta)..where((row) => row.key.equals(key));
    return query.watchSingleOrNull().map((row) => row?.value);
  }

  /// Parses the integer stored at [key], or returns `null` when absent.
  Future<int?> getInt(String key) async {
    final raw = await get(key);
    return raw == null ? null : int.tryParse(raw);
  }

  /// Stores [value] as a decimal string at [key].
  Future<void> setInt(String key, int value) => set(key, '$value');

  /// Increments and returns the global monotonic outbox sequence counter.
  Future<int> nextOutboxLocalSeq() {
    return transaction(() async {
      final raw = await get(LocalMetaKeys.outboxLocalSeq);
      final current = int.tryParse(raw ?? '') ?? 0;
      final next = current + 1;
      await set(LocalMetaKeys.outboxLocalSeq, '$next');
      return next;
    });
  }
}
