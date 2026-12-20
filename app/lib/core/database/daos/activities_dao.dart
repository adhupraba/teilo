import 'package:drift/drift.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/database/tables/activities.dart';
import 'package:teilo/core/database/tables/groups.dart';

part 'activities_dao.g.dart';

/// Reads and writes locally cached activity entries.
@DriftAccessor(tables: [Activities, Groups])
class ActivitiesDao extends DatabaseAccessor<AppDatabase>
    with _$ActivitiesDaoMixin {
  /// Creates a DAO bound to [attachedDatabase].
  new(super.attachedDatabase);

  /// Watches activities of an active group, newest first.
  Stream<List<Activity>> watchActivities(String groupId) {
    final query =
        select(activities)
            .join([innerJoin(groups, groups.id.equalsExp(activities.groupId))])
          ..where(
            activities.groupId.equals(groupId) & groups.deleted.equals(false),
          )
          ..orderBy([
            OrderingTerm.desc(activities.createdAt),
            OrderingTerm.asc(activities.id),
          ]);
    return query.watch().map(
      (rows) => rows.map((row) => row.readTable(activities)).toList(),
    );
  }

  /// Returns activities of an active group, newest first.
  Future<List<Activity>> getActivities(String groupId) async {
    final query =
        select(activities)
            .join([innerJoin(groups, groups.id.equalsExp(activities.groupId))])
          ..where(
            activities.groupId.equals(groupId) & groups.deleted.equals(false),
          )
          ..orderBy([
            OrderingTerm.desc(activities.createdAt),
            OrderingTerm.asc(activities.id),
          ]);
    final rows = await query.get();
    return rows.map((row) => row.readTable(activities)).toList();
  }

  /// Watches activities of an expense, newest first.
  Stream<List<Activity>> watchExpenseActivities(String expenseId) {
    final query =
        select(activities)
            .join([innerJoin(groups, groups.id.equalsExp(activities.groupId))])
          ..where(
            activities.expenseId.equals(expenseId) &
                groups.deleted.equals(false),
          )
          ..orderBy([
            OrderingTerm.desc(activities.createdAt),
            OrderingTerm.desc(activities.id),
          ]);
    return query.watch().map(
      (rows) => rows.map((row) => row.readTable(activities)).toList(),
    );
  }

  /// Returns activities of an expense, newest first.
  Future<List<Activity>> getExpenseActivities(String expenseId) async {
    final query =
        select(activities)
            .join([innerJoin(groups, groups.id.equalsExp(activities.groupId))])
          ..where(
            activities.expenseId.equals(expenseId) &
                groups.deleted.equals(false),
          )
          ..orderBy([
            OrderingTerm.desc(activities.createdAt),
            OrderingTerm.desc(activities.id),
          ]);
    final rows = await query.get();
    return rows.map((row) => row.readTable(activities)).toList();
  }

  /// Inserts or replaces [activity].
  Future<void> upsertActivity(ActivitiesCompanion activity) {
    return into(activities).insertOnConflictUpdate(activity);
  }
}
