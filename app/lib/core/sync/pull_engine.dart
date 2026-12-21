import 'package:drift/drift.dart';
import 'package:teilo/core/api/api.dart' as api;
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/sync/conflict.dart';
import 'package:teilo/core/sync/group_snapshot_refresher.dart';
import 'package:teilo/core/sync/snapshot_loader.dart';
import 'package:teilo/core/sync/sync_applier.dart';
import 'package:teilo/core/time/clock.dart';
import 'package:teilo/core/time/system_clock.dart';

/// Pulls coalesced cursor changes and applies each page atomically.
///
/// Pending local entities are never overwritten or deleted. Cursor expiry
/// fetches a fresh bootstrap before atomically replacing local state.
class PullEngine {
  /// Creates a pull engine for the signed-in [_userId].
  new({
    required this._db,
    required api.ApiClient api,
    required this._userId,
    SnapshotLoader? snapshotLoader,
    this._onNotice,
    TeiloClock? clock,
  }) : _api = api,
       _snapshotLoader = snapshotLoader ?? ApiSnapshotLoader(api),
       _clock = clock ?? const SystemClock();

  /// Maximum number of changes requested per pull page.
  static const int pageLimit = 500;

  final AppDatabase _db;
  final api.ApiClient _api;
  final String _userId;
  final SnapshotLoader _snapshotLoader;
  final void Function(NoticeEvent event)? _onNotice;
  final TeiloClock _clock;

  DateTime _now() => _clock.now().toUtc();

  Future<int> _readCursor() async {
    return await _db.localMetaDao.getInt(LocalMetaKeys.cursor) ?? 0;
  }

  /// Pulls and applies pages until `has_more` is false.
  ///
  /// Handles `410 cursor_expired` by fetching a fresh bootstrap before
  /// atomically replacing local state and emitting a refresh notice.
  Future<void> pullOnce() async {
    var cursor = await _readCursor();
    while (true) {
      final api.SyncPullResponse response;
      try {
        response = await _api.pullSync(cursor);
      } on api.CursorExpiredFailure {
        await _resetFromBootstrap();
        return;
      }
      await _applyPage(response);
      cursor = response.cursor;
      if (!response.hasMore) {
        return;
      }
    }
  }

  Future<void> _resetFromBootstrap() async {
    final bootstrap = await _api.bootstrap();
    await _db.writeBootstrapEntities(bootstrap, userId: _userId);
    _onNotice?.call(const NoticeEvent.refreshFromServer());
  }

  Future<void> _applyPage(api.SyncPullResponse response) async {
    final snapshots = <String, api.SnapshotResponse>{};
    final neededGroups = await _groupsNeedingSnapshot(response.changes);
    for (final groupId in neededGroups) {
      snapshots[groupId] = await _snapshotLoader.fetchGroupSnapshot(groupId);
    }
    final notices = <NoticeEvent>[];
    await _db.writeSyncEntities((db) async {
      final pending = PendingOutboxSnapshot.fromRows(
        await db.select(db.outbox).get(),
      );
      final leftGroups = await _localLeftGroupIds(db);
      for (final change in response.changes) {
        if (leftGroups.contains(change.groupId)) {
          continue;
        }
        final isDelete = _isDeleteChange(change);
        final ownMemberDelete =
            change.type == 'group_member' && isDelete && change.id == _userId;
        if (ownMemberDelete) {
          final notice = await _handleOwnMemberDelete(db, change, pending);
          if (notice != null) {
            notices.add(notice);
          }
          leftGroups.add(change.groupId);
          continue;
        }
        await _applyChange(db, change, pending, isDelete: isDelete);
      }
      for (final entry in snapshots.entries) {
        final skippedPending = await applySnapshotEntities(
          db,
          entry.value,
          userId: _userId,
        );
        if (skippedPending) {
          await addResyncGroupId(db, entry.key);
        }
      }
      await db.localMetaDao.set(LocalMetaKeys.cursor, '${response.cursor}');
    });
    final onNotice = _onNotice;
    if (onNotice != null) {
      notices.forEach(onNotice);
    }
  }

  Future<List<String>> _groupsNeedingSnapshot(
    List<api.SyncChange> changes,
  ) async {
    final known = <String>{
      for (final row in await _db.select(_db.groups).get()) row.id,
    };
    for (final change in changes) {
      if (change.type == 'group' && !_isDeleteChange(change)) {
        known.add(change.id);
      }
    }
    final leftGroups = <String>{
      ...await _localLeftGroupIds(_db),
      for (final change in changes)
        if (change.type == 'group_member' &&
            _isDeleteChange(change) &&
            change.id == _userId)
          change.groupId,
    };
    final needed = <String>[];
    final seen = <String>{};
    for (final change in changes) {
      final groupId = change.groupId;
      if (leftGroups.contains(groupId) || known.contains(groupId)) {
        continue;
      }
      final needsSnapshot =
          (change.type == 'group_member' && !_isDeleteChange(change)) ||
          change.type == 'expense' ||
          change.type == 'settlement' ||
          change.type == 'comment';
      if (needsSnapshot && seen.add(groupId)) {
        needed.add(groupId);
      }
    }
    return needed;
  }

  Future<Set<String>> _localLeftGroupIds(AppDatabase db) async {
    final rows =
        await (db.select(db.groupMembers)..where(
              (row) => row.userId.equals(_userId) & row.leftAt.isNotNull(),
            ))
            .get();
    return <String>{for (final row in rows) row.groupId};
  }

  bool _isDeleteChange(api.SyncChange change) {
    return change.op == 'delete' || change.data?['deleted'] == true;
  }

  Future<NoticeEvent?> _handleOwnMemberDelete(
    AppDatabase db,
    api.SyncChange change,
    PendingOutboxSnapshot pending,
  ) async {
    final groupId = change.groupId;
    final now = _now();
    await removeResyncGroupId(db, groupId);
    final existing = await db.groupMembersDao.getMember(groupId, _userId);
    if (existing != null) {
      await db.groupMembersDao.markLeft(
        groupId,
        _userId,
        leftAt: now,
        serverVersion: change.version,
        updatedAt: now,
      );
    }
    final firstPending = pending.firstPendingInGroup(groupId);
    final dropped = await db.outboxDao.deleteByGroupId(groupId);
    if (dropped == 0) {
      return null;
    }
    return NoticeEvent.leftGroup(
      groupId: groupId,
      entityType: firstPending?.entityType,
      entityId: firstPending?.entityId,
    );
  }

  Future<void> _applyChange(
    AppDatabase db,
    api.SyncChange change,
    PendingOutboxSnapshot pending, {
    required bool isDelete,
  }) async {
    final now = _now();
    switch (change.type) {
      case 'profile':
        await _applyProfileChange(db, change, pending, isDelete, now);
        return;
      case 'group':
        await _applyGroupChange(db, change, pending, isDelete, now);
        return;
      case 'group_member':
        await _applyMemberChange(db, change, pending, isDelete, now);
        return;
      case 'expense':
        await _applyExpenseChange(db, change, pending, isDelete, now);
        return;
      case 'settlement':
        await _applySettlementChange(db, change, pending, isDelete, now);
        return;
      case 'comment':
        await _applyCommentChange(db, change, pending, isDelete, now);
        return;
      case 'activity':
        await _applyActivityChange(db, change, isDelete);
        return;
      default:
        return;
    }
  }

  Future<void> _applyProfileChange(
    AppDatabase db,
    api.SyncChange change,
    PendingOutboxSnapshot pending,
    bool isDelete,
    DateTime now,
  ) async {
    if (pending.isProfilePending(change.id)) {
      return;
    }
    final existing = await _profileRowOrNull(db, change.id);
    if (isDelete) {
      if (change.id == _userId) {
        return;
      }
      await (db.update(
        db.profiles,
      )..where((row) => row.id.equals(change.id))).write(
        ProfilesCompanion(
          deleted: const Value(true),
          serverVersion: Value(change.version),
          updatedAt: Value(now),
        ),
      );
      return;
    }
    final data = change.data;
    if (data == null) {
      return;
    }
    final profile = api.PublicProfile.fromJson(data);
    await db.profilesDao.upsertProfile(
      publicProfileCompanionFor(
        profile,
        email: existing?.email ?? '',
        prefs: existing?.notificationPrefs ?? '{}',
      ),
    );
  }

  Future<void> _applyGroupChange(
    AppDatabase db,
    api.SyncChange change,
    PendingOutboxSnapshot pending,
    bool isDelete,
    DateTime now,
  ) async {
    if (pending.isGroupPending(change.id)) {
      return;
    }
    if (isDelete) {
      await db.groupsDao.softDeleteGroup(
        change.id,
        serverVersion: change.version,
        updatedAt: now,
      );
      return;
    }
    final data = change.data;
    if (data == null) {
      return;
    }
    final group = api.Group.fromJson(data);
    await db.groupsDao.upsertGroup(groupCompanionFor(group));
  }

  Future<void> _applyMemberChange(
    AppDatabase db,
    api.SyncChange change,
    PendingOutboxSnapshot pending,
    bool isDelete,
    DateTime now,
  ) async {
    final groupId = change.groupId;
    if (pending.isGroupMemberPending(groupId, change.id)) {
      return;
    }
    if (isDelete) {
      final existing = await db.groupMembersDao.getMember(groupId, change.id);
      if (existing != null) {
        await db.groupMembersDao.markLeft(
          groupId,
          change.id,
          leftAt: now,
          serverVersion: change.version,
          updatedAt: now,
        );
      }
      return;
    }
    final data = change.data;
    if (data == null) {
      return;
    }
    final member = api.GroupMember.fromJson(data);
    await db.groupMembersDao.upsertMember(memberCompanionFor(member));
  }

  Future<void> _applyExpenseChange(
    AppDatabase db,
    api.SyncChange change,
    PendingOutboxSnapshot pending,
    bool isDelete,
    DateTime now,
  ) async {
    if (pending.isExpensePending(change.id)) {
      return;
    }
    if (isDelete) {
      await db.expensesDao.softDeleteExpense(
        change.id,
        serverVersion: change.version,
        updatedAt: now,
      );
      return;
    }
    final data = change.data;
    if (data == null) {
      return;
    }
    await upsertExpenseWithParts(db, api.Expense.fromJson(data));
  }

  Future<void> _applySettlementChange(
    AppDatabase db,
    api.SyncChange change,
    PendingOutboxSnapshot pending,
    bool isDelete,
    DateTime now,
  ) async {
    if (pending.isSettlementPending(change.id)) {
      return;
    }
    if (isDelete) {
      await db.settlementsDao.softDeleteSettlement(
        change.id,
        serverVersion: change.version,
        updatedAt: now,
      );
      return;
    }
    final data = change.data;
    if (data == null) {
      return;
    }
    await db.settlementsDao.upsertSettlement(
      settlementCompanionFor(api.Settlement.fromJson(data)),
    );
  }

  Future<void> _applyCommentChange(
    AppDatabase db,
    api.SyncChange change,
    PendingOutboxSnapshot pending,
    bool isDelete,
    DateTime now,
  ) async {
    if (pending.isCommentPending(change.id)) {
      return;
    }
    if (isDelete) {
      await db.commentsDao.softDeleteComment(
        change.id,
        serverVersion: change.version,
        updatedAt: now,
      );
      return;
    }
    final data = change.data;
    if (data == null) {
      return;
    }
    await db.commentsDao.upsertComment(
      commentCompanionFor(api.Comment.fromJson(data)),
    );
  }

  Future<void> _applyActivityChange(
    AppDatabase db,
    api.SyncChange change,
    bool isDelete,
  ) async {
    if (isDelete) {
      await (db.delete(
        db.activities,
      )..where((row) => row.id.equals(change.id))).go();
      return;
    }
    final data = change.data;
    if (data == null) {
      return;
    }
    await db.activitiesDao.upsertActivity(
      activityCompanionFor(api.Activity.fromJson(data)),
    );
  }

  Future<Profile?> _profileRowOrNull(AppDatabase db, String id) {
    final query = db.select(db.profiles)..where((row) => row.id.equals(id));
    return query.getSingleOrNull();
  }
}
