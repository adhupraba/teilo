import 'package:drift/drift.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/database/tables/groups.dart';

part 'groups_dao.g.dart';

/// Reads and writes locally cached groups.
@DriftAccessor(tables: [Groups])
class GroupsDao extends DatabaseAccessor<AppDatabase> with _$GroupsDaoMixin {
  /// Creates a DAO bound to [attachedDatabase].
  new(super.attachedDatabase);

  /// Watches non-deleted groups ordered by name then id.
  Stream<List<Group>> watchActiveGroups() {
    final query = select(groups)
      ..where((row) => row.deleted.equals(false))
      ..orderBy([
        (row) => OrderingTerm.asc(row.name),
        (row) => OrderingTerm.asc(row.id),
      ]);
    return query.watch();
  }

  /// Watches a single non-deleted group, emitting `null` when absent.
  Stream<Group?> watchGroup(String id) {
    final query = select(groups)
      ..where((row) => row.id.equals(id) & row.deleted.equals(false));
    return query.watchSingleOrNull();
  }

  /// Returns all non-deleted groups ordered by name then id.
  Future<List<Group>> getActiveGroups() {
    final query = select(groups)
      ..where((row) => row.deleted.equals(false))
      ..orderBy([
        (row) => OrderingTerm.asc(row.name),
        (row) => OrderingTerm.asc(row.id),
      ]);
    return query.get();
  }

  /// Returns a non-deleted group by [id], if present.
  Future<Group?> getGroup(String id) {
    final query = select(groups)
      ..where((row) => row.id.equals(id) & row.deleted.equals(false));
    return query.getSingleOrNull();
  }

  /// Inserts or replaces [group].
  Future<void> upsertGroup(GroupsCompanion group) {
    return into(groups).insertOnConflictUpdate(group);
  }

  /// Marks [id] as soft-deleted at the given server version and timestamp.
  Future<void> softDeleteGroup(
    String id, {
    required int serverVersion,
    required DateTime updatedAt,
  }) async {
    await (update(groups)..where((row) => row.id.equals(id))).write(
      GroupsCompanion(
        deleted: const Value(true),
        serverVersion: Value(serverVersion),
        updatedAt: Value(updatedAt),
      ),
    );
  }
}
