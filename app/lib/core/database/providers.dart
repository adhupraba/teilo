import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:teilo/core/database/app_database.dart';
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

/// Provides the application database and closes it with the container.
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final database = AppDatabase.connect();
  ref.onDispose(database.close);
  return database;
});

/// Provides the durable outbox DAO.
final outboxDaoProvider = Provider<OutboxDao>(
  (ref) => ref.watch(appDatabaseProvider).outboxDao,
);

/// Provides the local metadata DAO.
final localMetaDaoProvider = Provider<LocalMetaDao>(
  (ref) => ref.watch(appDatabaseProvider).localMetaDao,
);

/// Provides the cached server configuration DAO.
final configDaoProvider = Provider<ConfigDao>(
  (ref) => ref.watch(appDatabaseProvider).configDao,
);

/// Provides the profiles DAO.
final profilesDaoProvider = Provider<ProfilesDao>(
  (ref) => ref.watch(appDatabaseProvider).profilesDao,
);

/// Provides the groups DAO.
final groupsDaoProvider = Provider<GroupsDao>(
  (ref) => ref.watch(appDatabaseProvider).groupsDao,
);

/// Provides the group members DAO.
final groupMembersDaoProvider = Provider<GroupMembersDao>(
  (ref) => ref.watch(appDatabaseProvider).groupMembersDao,
);

/// Provides the expenses DAO.
final expensesDaoProvider = Provider<ExpensesDao>(
  (ref) => ref.watch(appDatabaseProvider).expensesDao,
);

/// Provides the settlements DAO.
final settlementsDaoProvider = Provider<SettlementsDao>(
  (ref) => ref.watch(appDatabaseProvider).settlementsDao,
);

/// Provides the comments DAO.
final commentsDaoProvider = Provider<CommentsDao>(
  (ref) => ref.watch(appDatabaseProvider).commentsDao,
);

/// Provides the activities DAO.
final activitiesDaoProvider = Provider<ActivitiesDao>(
  (ref) => ref.watch(appDatabaseProvider).activitiesDao,
);

/// Provides the local invites DAO.
final localInvitesDaoProvider = Provider<LocalInvitesDao>(
  (ref) => ref.watch(appDatabaseProvider).localInvitesDao,
);
