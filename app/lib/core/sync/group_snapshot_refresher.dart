import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:teilo/core/api/failures.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/time/clock.dart';
import 'package:teilo/core/time/system_clock.dart';

/// Refreshes one group from `GET /v1/groups/{id}/snapshot`.
///
/// Task 12 supplies the concrete implementation that fetches and applies the
/// snapshot atomically without touching the global sync cursor. Sync code in
/// Task 11 depends only on this contract so conflict handling and resync are
/// testable with fakes.
abstract interface class GroupSnapshotRefresher {
  /// Fetches and applies the snapshot for [groupId].
  Future<void> refresh(String groupId);
}

/// Whether a snapshot refresh [error] is terminal and must not be queued.
bool isTerminalSnapshotFailure(Object error) {
  return error is MemberFailure ||
      error is NotFoundFailure ||
      error is ForbiddenFailure;
}

/// Reconciles local state after a terminal snapshot refresh failure.
///
/// Clears the group from the resync queue. Absent-server groups
/// ([NotFoundFailure]) and rejected local group creates
/// ([removeLocalGroup]) are removed with their dependent rows and outbox
/// entries; otherwise the caller's membership is marked left so history stays
/// read-only without retrying forever.
Future<void> reconcileTerminalSnapshotFailure({
  required AppDatabase db,
  required String groupId,
  required Object error,
  String? userId,
  DateTime? now,
  bool removeLocalGroup = false,
}) async {
  final timestamp = (now ?? DateTime.now()).toUtc();
  await db.transaction(() async {
    await removeResyncGroupId(db, groupId);
    await db.localInvitesDao.deleteForGroup(groupId);
    if (removeLocalGroup || error is NotFoundFailure) {
      await _removeLocalGroupData(db, groupId);
      return;
    }
    if (userId == null) {
      return;
    }
    final existing = await db.groupMembersDao.getMember(groupId, userId);
    if (existing != null && existing.leftAt == null) {
      await db.groupMembersDao.markLeft(
        groupId,
        userId,
        leftAt: timestamp,
        updatedAt: timestamp,
      );
    }
  });
}

Future<void> _removeLocalGroupData(AppDatabase db, String groupId) async {
  await db.outboxDao.deleteByGroupId(groupId);
  await db.localInvitesDao.deleteForGroup(groupId);
  final expenseIds = await (db.select(
    db.expenses,
  )..where((row) => row.groupId.equals(groupId))).map((row) => row.id).get();
  if (expenseIds.isNotEmpty) {
    await (db.delete(
      db.expensePayers,
    )..where((row) => row.expenseId.isIn(expenseIds))).go();
    await (db.delete(
      db.expenseSplits,
    )..where((row) => row.expenseId.isIn(expenseIds))).go();
  }
  await (db.delete(
    db.activities,
  )..where((row) => row.groupId.equals(groupId))).go();
  await (db.delete(
    db.comments,
  )..where((row) => row.groupId.equals(groupId))).go();
  await (db.delete(
    db.settlements,
  )..where((row) => row.groupId.equals(groupId))).go();
  await (db.delete(
    db.expenses,
  )..where((row) => row.groupId.equals(groupId))).go();
  await (db.delete(
    db.groupMembers,
  )..where((row) => row.groupId.equals(groupId))).go();
  await (db.delete(db.groups)..where((row) => row.id.equals(groupId))).go();
}

/// Reads the queued group ids awaiting snapshot resync.
Future<List<String>> readResyncGroupIds(AppDatabase db) async {
  final raw = await db.localMetaDao.get(LocalMetaKeys.resyncGroupIds);
  if (raw == null || raw.isEmpty) {
    return <String>[];
  }
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! List) {
      return <String>[];
    }
    return decoded.whereType<String>().toList();
  } on FormatException {
    return <String>[];
  }
}

/// Adds [groupId] to the local resync queue exactly once.
Future<void> addResyncGroupId(AppDatabase db, String groupId) async {
  final ids = await readResyncGroupIds(db);
  if (ids.contains(groupId)) {
    return;
  }
  await db.localMetaDao.set(
    LocalMetaKeys.resyncGroupIds,
    jsonEncode(<String>[...ids, groupId]),
  );
}

/// Removes [groupId] from the local resync queue.
Future<void> removeResyncGroupId(AppDatabase db, String groupId) async {
  final ids = await readResyncGroupIds(db);
  ids.removeWhere((id) => id == groupId);
  await db.localMetaDao.set(LocalMetaKeys.resyncGroupIds, jsonEncode(ids));
}

/// Whether any pending outbox row belongs to [groupId].
Future<bool> hasPendingOutboxForGroup(AppDatabase db, String groupId) async {
  final query = db.select(db.outbox)
    ..where((row) => row.groupId.equals(groupId));
  return (await query.get()).isNotEmpty;
}

/// Returns group ids where [userId] is already marked left locally.
Future<Set<String>> readLocallyLeftGroupIds(
  AppDatabase db,
  String? userId,
) async {
  if (userId == null || userId.isEmpty) {
    return <String>{};
  }
  final rows = await (db.select(
    db.groupMembers,
  )..where((row) => row.userId.equals(userId) & row.leftAt.isNotNull())).get();
  return <String>{for (final row in rows) row.groupId};
}

/// Whether [groupId] is already marked left locally for [userId].
Future<bool> isLocallyLeftGroup(
  AppDatabase db,
  String groupId,
  String? userId,
) async {
  if (userId == null || userId.isEmpty) {
    return false;
  }
  final row =
      await (db.select(db.groupMembers)..where(
            (row) =>
                row.groupId.equals(groupId) &
                row.userId.equals(userId) &
                row.leftAt.isNotNull(),
          ))
          .getSingleOrNull();
  return row != null;
}

/// Refreshes every queued group id, removing each id that succeeds.
///
/// Locally left groups are dropped from the queue without fetching a snapshot
/// so read-only history cannot be rewritten or deleted. Transient failures and
/// ids with pending outbox rows stay queued for the next sync run; terminal
/// failures clear the queue entry and reconcile local state.
Future<void> drainResyncGroupIds({
  required AppDatabase db,
  required GroupSnapshotRefresher refresher,
  String? userId,
  TeiloClock? clock,
}) async {
  final ids = await readResyncGroupIds(db);
  final leftGroups = await readLocallyLeftGroupIds(db, userId);
  final now = (clock ?? const SystemClock()).now().toUtc();
  for (final groupId in ids) {
    if (leftGroups.contains(groupId)) {
      await removeResyncGroupId(db, groupId);
      continue;
    }
    try {
      await refresher.refresh(groupId);
      if (!await hasPendingOutboxForGroup(db, groupId)) {
        await removeResyncGroupId(db, groupId);
      }
    } on Object catch (error) {
      if (isTerminalSnapshotFailure(error)) {
        await reconcileTerminalSnapshotFailure(
          db: db,
          groupId: groupId,
          error: error,
          userId: userId,
          now: now,
        );
      }
      continue;
    }
  }
}
