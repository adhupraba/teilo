import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:teilo/core/api/models/sync.dart';
import 'package:teilo/core/database/daos/activities_dao.dart';
import 'package:teilo/core/database/daos/comments_dao.dart';
import 'package:teilo/core/database/daos/config_dao.dart';
import 'package:teilo/core/database/daos/expenses_dao.dart';
import 'package:teilo/core/database/daos/group_members_dao.dart';
import 'package:teilo/core/database/daos/groups_dao.dart';
import 'package:teilo/core/database/daos/local_invites_dao.dart';
import 'package:teilo/core/database/daos/local_meta_dao.dart';
import 'package:teilo/core/database/daos/outbox_dao.dart';
import 'package:teilo/core/database/daos/profiles_dao.dart';
import 'package:teilo/core/database/daos/settlements_dao.dart';
import 'package:teilo/core/database/schema.dart';
import 'package:teilo/core/database/tables/activities.dart';
import 'package:teilo/core/database/tables/cached_config.dart';
import 'package:teilo/core/database/tables/comments.dart';
import 'package:teilo/core/database/tables/expense_payers.dart';
import 'package:teilo/core/database/tables/expense_splits.dart';
import 'package:teilo/core/database/tables/expenses.dart';
import 'package:teilo/core/database/tables/group_members.dart';
import 'package:teilo/core/database/tables/groups.dart';
import 'package:teilo/core/database/tables/local_invites.dart';
import 'package:teilo/core/database/tables/local_meta.dart';
import 'package:teilo/core/database/tables/outbox.dart';
import 'package:teilo/core/database/tables/profiles.dart';
import 'package:teilo/core/database/tables/settlements.dart';
import 'package:teilo/core/sync/sync_applier.dart';

export 'package:teilo/core/database/schema.dart';

part 'app_database.g.dart';

/// Local-first Drift database that is the UI's source of truth.
@DriftDatabase(
  tables: [
    Profiles,
    Groups,
    GroupMembers,
    Expenses,
    ExpensePayers,
    ExpenseSplits,
    Settlements,
    Comments,
    Activities,
    Outbox,
    LocalMeta,
    CachedConfig,
    LocalInvites,
  ],
  daos: [
    OutboxDao,
    LocalMetaDao,
    ConfigDao,
    ProfilesDao,
    GroupsDao,
    GroupMembersDao,
    ExpensesDao,
    SettlementsDao,
    CommentsDao,
    ActivitiesDao,
    LocalInvitesDao,
  ],
)
class AppDatabase extends _$AppDatabase {
  /// Creates a database backed by [executor].
  new(super.e);

  /// Creates an isolated database, typically with an in-memory executor.
  new forTesting(super.e);

  /// Opens the production SQLite database through `drift_flutter`.
  factory connect() {
    return AppDatabase(driftDatabase(name: appDatabaseName));
  }

  @override
  int get schemaVersion => appDatabaseSchemaVersion;

  @override
  MigrationStrategy get migration {
    return MigrationStrategy(
      onCreate: (migrator) async {
        await migrator.createAll();
      },
      onUpgrade: (migrator, from, to) async {
        if (from < 2) {
          await migrator.createTable(localInvites);
        }
      },
      beforeOpen: (details) async {
        await customStatement('PRAGMA foreign_keys = ON');
      },
    );
  }

  /// Runs [action] in one transaction against this database.
  Future<T> writeSyncEntities<T>(Future<T> Function(AppDatabase db) action) {
    return transaction(() => action(this));
  }

  /// Atomically replaces all synced entity tables and the outbox with the
  /// typed [response] from `/v1/sync/bootstrap`.
  ///
  /// Preserves device metadata and `cached_config`, then stores [userId],
  /// the server cursor and `bootstrap_done=true`.
  Future<void> writeBootstrapEntities(
    BootstrapResponse response, {
    required String userId,
  }) {
    return writeSyncEntities(
      (db) => applyBootstrapRows(db, response, userId: userId),
    );
  }

  /// Atomically merges the typed group [snapshot] without advancing the
  /// global sync cursor.
  ///
  /// Returns whether any pending local entity was skipped.
  Future<bool> writeSnapshotEntities(
    SnapshotResponse snapshot, {
    required String userId,
  }) async {
    var skippedPending = false;
    await writeSyncEntities((db) async {
      skippedPending = await applySnapshotEntities(
        db,
        snapshot,
        userId: userId,
      );
    });
    return skippedPending;
  }

  /// Deletes all user-scoped rows and outbox entries for sign-out or server
  /// change while preserving device metadata and cached server configuration.
  ///
  /// Preserved `local_meta` keys are [LocalMetaKeys.serverUrl],
  /// [LocalMetaKeys.installationId], [LocalMetaKeys.cachedConfigServerUrl] and
  /// [LocalMetaKeys.pushPromptRequested]; `cached_config` is also preserved.
  Future<void> wipeUserData() {
    return transaction(() async {
      await delete(localInvites).go();
      await delete(outbox).go();
      await delete(activities).go();
      await delete(comments).go();
      await delete(settlements).go();
      await delete(expenseSplits).go();
      await delete(expensePayers).go();
      await delete(expenses).go();
      await delete(groupMembers).go();
      await delete(groups).go();
      await delete(profiles).go();
      await (delete(
        localMeta,
      )..where((row) => row.key.isNotIn(_preservedLocalMetaKeys))).go();
    });
  }

  static const List<String> _preservedLocalMetaKeys = <String>[
    LocalMetaKeys.serverUrl,
    LocalMetaKeys.installationId,
    LocalMetaKeys.cachedConfigServerUrl,
    LocalMetaKeys.pushPromptRequested,
  ];

  /// Watches active (non-deleted) groups.
  Stream<List<Group>> watchGroups() => groupsDao.watchActiveGroups();

  /// Watches active members of an active group.
  Stream<List<GroupMember>> watchGroupMembers(String groupId) =>
      groupMembersDao.watchMembers(groupId);

  /// Watches non-deleted expenses of an active group.
  Stream<List<Expense>> watchExpenses(String groupId) =>
      expensesDao.watchExpenses(groupId);

  /// Watches non-deleted settlements of an active group.
  Stream<List<Settlement>> watchSettlements(String groupId) =>
      settlementsDao.watchSettlements(groupId);

  /// Watches non-deleted comments of an active group.
  Stream<List<Comment>> watchComments(String groupId) =>
      commentsDao.watchComments(groupId);

  /// Watches activities of an active group.
  Stream<List<Activity>> watchActivities(String groupId) =>
      activitiesDao.watchActivities(groupId);
}
