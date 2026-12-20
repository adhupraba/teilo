import 'package:drift/drift.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/database/tables/group_members.dart';
import 'package:teilo/core/database/tables/groups.dart';

part 'group_members_dao.g.dart';

/// Reads and writes group membership rows.
@DriftAccessor(tables: [GroupMembers, Groups])
class GroupMembersDao extends DatabaseAccessor<AppDatabase>
    with _$GroupMembersDaoMixin {
  /// Creates a DAO bound to [attachedDatabase].
  new(super.attachedDatabase);

  /// Watches active members of an active group ordered by join time.
  Stream<List<GroupMember>> watchMembers(String groupId) {
    return _watchMembers(groupId, includeLeft: false);
  }

  /// Watches every membership row (including left rows) of an active group.
  Stream<List<GroupMember>> watchAllMemberships(String groupId) {
    return _watchMembers(groupId, includeLeft: true);
  }

  /// Returns active members for an active [groupId].
  Future<List<GroupMember>> getMembers(String groupId) {
    final query = select(groupMembers)
      ..where((row) => row.groupId.equals(groupId) & row.leftAt.isNull())
      ..orderBy([
        (row) => OrderingTerm.asc(row.joinedAt),
        (row) => OrderingTerm.asc(row.userId),
      ]);
    return query.get();
  }

  /// Returns a single membership row, if present.
  Future<GroupMember?> getMember(String groupId, String userId) {
    final query = select(groupMembers)
      ..where((row) => row.groupId.equals(groupId) & row.userId.equals(userId));
    return query.getSingleOrNull();
  }

  /// Inserts or replaces [member].
  Future<void> upsertMember(GroupMembersCompanion member) {
    return into(groupMembers).insertOnConflictUpdate(member);
  }

  /// Records that [userId] left [groupId] by setting `leftAt`.
  Future<void> markLeft(
    String groupId,
    String userId, {
    required DateTime leftAt,
    int? serverVersion,
    DateTime? updatedAt,
  }) async {
    await (update(groupMembers)..where(
          (row) => row.groupId.equals(groupId) & row.userId.equals(userId),
        ))
        .write(
          GroupMembersCompanion(
            leftAt: Value(leftAt),
            serverVersion: serverVersion == null
                ? const Value.absent()
                : Value(serverVersion),
            updatedAt: updatedAt == null
                ? const Value.absent()
                : Value(updatedAt),
          ),
        );
  }

  Stream<List<GroupMember>> _watchMembers(
    String groupId, {
    required bool includeLeft,
  }) {
    final query =
        select(
            groupMembers,
          ).join([innerJoin(groups, groups.id.equalsExp(groupMembers.groupId))])
          ..where(
            groups.deleted.equals(false) &
                groupMembers.groupId.equals(groupId) &
                (includeLeft
                    ? const Constant(true)
                    : groupMembers.leftAt.isNull()),
          )
          ..orderBy([
            OrderingTerm.asc(groupMembers.joinedAt),
            OrderingTerm.asc(groupMembers.userId),
          ]);
    return query.watch().map(
      (rows) => rows.map((row) => row.readTable(groupMembers)).toList(),
    );
  }
}
