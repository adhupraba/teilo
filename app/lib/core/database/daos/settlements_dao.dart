import 'package:drift/drift.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/database/tables/groups.dart';
import 'package:teilo/core/database/tables/settlements.dart';

part 'settlements_dao.g.dart';

/// Reads and writes locally cached settlements.
@DriftAccessor(tables: [Settlements, Groups])
class SettlementsDao extends DatabaseAccessor<AppDatabase>
    with _$SettlementsDaoMixin {
  /// Creates a DAO bound to [attachedDatabase].
  new(super.attachedDatabase);

  /// Watches non-deleted settlements of an active group.
  Stream<List<Settlement>> watchSettlements(String groupId) {
    final query =
        select(settlements)
            .join([innerJoin(groups, groups.id.equalsExp(settlements.groupId))])
          ..where(
            settlements.groupId.equals(groupId) &
                settlements.deleted.equals(false) &
                groups.deleted.equals(false),
          )
          ..orderBy([
            OrderingTerm.desc(settlements.settlementDate),
            OrderingTerm.asc(settlements.id),
          ]);
    return query.watch().map(
      (rows) => rows.map((row) => row.readTable(settlements)).toList(),
    );
  }

  /// Watches a single non-deleted settlement in an active group.
  Stream<Settlement?> watchSettlement(String id) {
    final query =
        select(settlements)
            .join([innerJoin(groups, groups.id.equalsExp(settlements.groupId))])
          ..where(
            settlements.id.equals(id) &
                settlements.deleted.equals(false) &
                groups.deleted.equals(false),
          );
    return query.watch().map((rows) {
      return rows.isEmpty ? null : rows.first.readTable(settlements);
    });
  }

  /// Returns non-deleted settlements of an active group.
  Future<List<Settlement>> getSettlements(String groupId) async {
    final query =
        select(settlements)
            .join([innerJoin(groups, groups.id.equalsExp(settlements.groupId))])
          ..where(
            settlements.groupId.equals(groupId) &
                settlements.deleted.equals(false) &
                groups.deleted.equals(false),
          )
          ..orderBy([
            OrderingTerm.desc(settlements.settlementDate),
            OrderingTerm.asc(settlements.id),
          ]);
    final rows = await query.get();
    return rows.map((row) => row.readTable(settlements)).toList();
  }

  /// Inserts or replaces [settlement].
  Future<void> upsertSettlement(SettlementsCompanion settlement) {
    return into(settlements).insertOnConflictUpdate(settlement);
  }

  /// Marks [id] as soft-deleted at the given server version and timestamp.
  Future<void> softDeleteSettlement(
    String id, {
    required int serverVersion,
    required DateTime updatedAt,
  }) async {
    await (update(settlements)..where((row) => row.id.equals(id))).write(
      SettlementsCompanion(
        deleted: const Value(true),
        serverVersion: Value(serverVersion),
        updatedAt: Value(updatedAt),
      ),
    );
  }
}
