import 'package:teilo/core/api/api.dart' show ApiClient;
import 'package:teilo/core/database/app_database.dart';

/// Fetches and atomically applies the initial `/v1/sync/bootstrap` snapshot.
class BootstrapEngine {
  /// Creates a bootstrap engine for the signed-in [_userId].
  new({required this._db, required this._api, required this._userId});

  final AppDatabase _db;
  final ApiClient _api;
  final String _userId;

  /// Ensures local state is bootstrapped for the signed-in user.
  ///
  /// Skips the network call when the marker is set, the stored user matches
  /// and a cursor exists. Otherwise the response is fetched before local data
  /// is touched, then applied in one Drift transaction that preserves device
  /// metadata and cached config.
  Future<void> ensureBootstrapped() async {
    final done =
        await _db.localMetaDao.get(LocalMetaKeys.bootstrapDone) == 'true';
    final storedUser = await _db.localMetaDao.get(LocalMetaKeys.userId);
    final cursor = await _db.localMetaDao.get(LocalMetaKeys.cursor);
    if (done &&
        storedUser == _userId &&
        cursor != null &&
        int.tryParse(cursor) != null) {
      return;
    }
    final response = await _api.bootstrap();
    await _db.writeBootstrapEntities(response, userId: _userId);
  }
}
