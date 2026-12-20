import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart'
    show ProviderFamily, StreamProviderFamily;
import 'package:teilo/core/api/api.dart' show ApiClient;
import 'package:teilo/core/api/failures.dart' show NetworkFailure;
import 'package:teilo/core/api/models/models.dart'
    as models
    show Activity, ActivityListResponse;
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/database/providers.dart';
import 'package:teilo/core/sync/sync_applier.dart' show activityCompanionFor;
import 'package:teilo/core/sync/sync_controller.dart';
import 'package:teilo/features/common/presentation/activity_pager.dart';

/// Read-through repository for cached per-expense activity history.
///
/// Local watchers read Drift `activities` filtered to one expense. Older pages
/// are fetched on demand from `GET /v1/activity?expense_id=&before=` and every
/// returned `Activity` row is upserted into Drift before the shared
/// [ActivityPager] notifies listeners.
class ExpenseHistoryRepository {
  /// Creates a history repository over [db] and an optional [api] client.
  new({required this.db, required this.api});

  /// Local Drift database containing cached activity rows.
  final AppDatabase db;

  /// API client used for older activity pages, or null when unattached.
  final ApiClient? api;

  /// Watches cached activities for [expenseId], newest first.
  Stream<List<Activity>> watchExpenseActivities(String expenseId) {
    return db.activitiesDao.watchExpenseActivities(expenseId);
  }

  /// Fetches one older activity page for [expenseId].
  Future<models.ActivityListResponse> loadOlder({
    required String expenseId,
    String? before,
    int limit = 50,
  }) {
    final client = api;
    if (client == null) {
      return Future<models.ActivityListResponse>.error(const NetworkFailure());
    }
    return client.activity(expenseId: expenseId, before: before, limit: limit);
  }

  /// Upserts [items] into the local Drift activity cache atomically.
  Future<void> cacheActivities(List<models.Activity> items) async {
    if (items.isEmpty) {
      return;
    }
    await db.transaction(() async {
      for (final item in items) {
        await db.activitiesDao.upsertActivity(activityCompanionFor(item));
      }
    });
  }

  /// Builds a shared pager wired to this repository's fetch and cache paths.
  ActivityPager createPager(String expenseId, {int limit = 50}) {
    return ActivityPager(
      fetchPage: (before) =>
          loadOlder(expenseId: expenseId, before: before, limit: limit),
      cache: cacheActivities,
    );
  }
}

/// Provides the per-expense history repository.
///
/// The API client is resolved lazily and tolerated as absent so focused widget
/// tests can render local history without an attached session; a missing
/// client surfaces the standard older-history error footer.
final Provider<ExpenseHistoryRepository> expenseHistoryRepositoryProvider =
    Provider.autoDispose<ExpenseHistoryRepository>((ref) {
      ApiClient? api;
      try {
        api = ref.watch(syncApiClientProvider);
      } on Object {
        api = null;
      }
      return ExpenseHistoryRepository(
        db: ref.watch(appDatabaseProvider),
        api: api,
      );
    });

/// Watches cached activity rows for `expenseId`.
final StreamProviderFamily<List<Activity>, String> expenseActivitiesProvider =
    StreamProvider.autoDispose.family<List<Activity>, String>((ref, expenseId) {
      return ref
          .watch(expenseHistoryRepositoryProvider)
          .watchExpenseActivities(expenseId);
    });

/// Provides the shared `ActivityPager` for `expenseId` and disposes it.
final ProviderFamily<ActivityPager, String> expenseHistoryPagerProvider =
    Provider.autoDispose.family<ActivityPager, String>((ref, expenseId) {
      final pager = ref
          .watch(expenseHistoryRepositoryProvider)
          .createPager(expenseId);
      ref.onDispose(pager.dispose);
      return pager;
    });
