import 'dart:convert';

import 'package:teilo/core/database/app_database.dart';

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

/// Refreshes every queued group id, removing each id that succeeds.
///
/// Failed ids and ids with pending outbox rows stay queued for the next sync
/// run.
Future<void> drainResyncGroupIds({
  required AppDatabase db,
  required GroupSnapshotRefresher refresher,
}) async {
  final ids = await readResyncGroupIds(db);
  for (final groupId in ids) {
    try {
      await refresher.refresh(groupId);
      if (!await hasPendingOutboxForGroup(db, groupId)) {
        await removeResyncGroupId(db, groupId);
      }
    } on Object {
      continue;
    }
  }
}
