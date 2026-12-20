import 'package:drift/drift.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/database/tables/local_invites.dart';

part 'local_invites_dao.g.dart';

/// Reads and writes device-local invite link metadata.
@DriftAccessor(tables: [LocalInvites])
class LocalInvitesDao extends DatabaseAccessor<AppDatabase>
    with _$LocalInvitesDaoMixin {
  /// Creates a DAO bound to [attachedDatabase].
  new(super.attachedDatabase);

  /// Returns the cached invite with [id], or `null` when absent.
  Future<LocalInvite?> getById(String id) {
    final query = select(localInvites)..where((row) => row.id.equals(id));
    return query.getSingleOrNull();
  }

  /// Returns cached invites for [groupId], newest first.
  Future<List<LocalInvite>> getForGroup(String groupId) {
    final query = select(localInvites)
      ..where((row) => row.groupId.equals(groupId))
      ..orderBy([
        (row) => OrderingTerm.desc(row.createdAt),
        (row) => OrderingTerm.desc(row.id),
      ]);
    return query.get();
  }

  /// Watches cached invites for [groupId], newest first.
  Stream<List<LocalInvite>> watchForGroup(String groupId) {
    final query = select(localInvites)
      ..where((row) => row.groupId.equals(groupId))
      ..orderBy([
        (row) => OrderingTerm.desc(row.createdAt),
        (row) => OrderingTerm.desc(row.id),
      ]);
    return query.watch();
  }

  /// Inserts or replaces [invite].
  Future<void> upsert(LocalInvitesCompanion invite) {
    return into(localInvites).insertOnConflictUpdate(invite);
  }

  /// Marks [id] revoked and clears its cached URL so it is no longer copyable.
  Future<void> markRevoked(String id) async {
    await (update(localInvites)..where((row) => row.id.equals(id))).write(
      const LocalInvitesCompanion(revoked: Value(true), url: Value(null)),
    );
  }

  /// Deletes cached invites for [groupId].
  Future<int> deleteForGroup(String groupId) {
    return (delete(
      localInvites,
    )..where((row) => row.groupId.equals(groupId))).go();
  }

  /// Deletes every cached invite row.
  Future<int> clear() => delete(localInvites).go();
}
