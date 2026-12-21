import 'package:teilo/core/api/api.dart' show ApiClient, SnapshotResponse;
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/sync/group_snapshot_refresher.dart';

/// Fetches one consistent group snapshot from the server.
abstract interface class SnapshotLoader {
  /// Fetches `GET /v1/groups/{id}/snapshot` for [groupId].
  Future<SnapshotResponse> fetchGroupSnapshot(String groupId);
}

/// [SnapshotLoader] backed by the typed [ApiClient].
class ApiSnapshotLoader implements SnapshotLoader {
  /// Creates a snapshot loader over the typed API client.
  new(this._api);

  final ApiClient _api;

  @override
  Future<SnapshotResponse> fetchGroupSnapshot(String groupId) {
    return _api.groupSnapshot(groupId);
  }
}

/// Concrete [GroupSnapshotRefresher] that fetches and merges one group.
///
/// Applying a snapshot never changes the global sync cursor. Pending local
/// entities are skipped and leave the group queued for resync.
class ApiGroupSnapshotRefresher implements GroupSnapshotRefresher {
  /// Creates a refresher bound to [_db], [_loader] and the signed-in [_userId].
  new({required this._db, required this._loader, required this._userId});

  final AppDatabase _db;
  final SnapshotLoader _loader;
  final String _userId;

  @override
  Future<void> refresh(String groupId) async {
    if (await isLocallyLeftGroup(_db, groupId, _userId)) {
      await removeResyncGroupId(_db, groupId);
      return;
    }
    final SnapshotResponse snapshot;
    try {
      snapshot = await _loader.fetchGroupSnapshot(groupId);
    } on Object catch (error) {
      if (isTerminalSnapshotFailure(error)) {
        await reconcileTerminalSnapshotFailure(
          db: _db,
          groupId: groupId,
          error: error,
          userId: _userId,
        );
      } else {
        await addResyncGroupId(_db, groupId);
      }
      rethrow;
    }
    bool skippedPending;
    try {
      skippedPending = await _db.writeSnapshotEntities(
        snapshot,
        userId: _userId,
      );
    } on Object {
      await addResyncGroupId(_db, groupId);
      rethrow;
    }
    if (skippedPending) {
      await addResyncGroupId(_db, groupId);
    } else {
      await removeResyncGroupId(_db, groupId);
    }
  }
}
