import 'package:drift/drift.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/database/tables/comments.dart';
import 'package:teilo/core/database/tables/groups.dart';

part 'comments_dao.g.dart';

/// Reads and writes locally cached comments.
@DriftAccessor(tables: [Comments, Groups])
class CommentsDao extends DatabaseAccessor<AppDatabase>
    with _$CommentsDaoMixin {
  /// Creates a DAO bound to [attachedDatabase].
  new(super.attachedDatabase);

  /// Watches non-deleted comments of an active group.
  Stream<List<Comment>> watchComments(String groupId) {
    final query =
        select(comments)
            .join([innerJoin(groups, groups.id.equalsExp(comments.groupId))])
          ..where(
            comments.groupId.equals(groupId) &
                comments.deleted.equals(false) &
                groups.deleted.equals(false),
          )
          ..orderBy([
            OrderingTerm.asc(comments.createdAt),
            OrderingTerm.asc(comments.id),
          ]);
    return query.watch().map(
      (rows) => rows.map((row) => row.readTable(comments)).toList(),
    );
  }

  /// Watches non-deleted comments for a specific expense.
  Stream<List<Comment>> watchExpenseComments(String expenseId) {
    final query =
        select(comments)
            .join([innerJoin(groups, groups.id.equalsExp(comments.groupId))])
          ..where(
            comments.expenseId.equals(expenseId) &
                comments.deleted.equals(false) &
                groups.deleted.equals(false),
          )
          ..orderBy([
            OrderingTerm.asc(comments.createdAt),
            OrderingTerm.asc(comments.id),
          ]);
    return query.watch().map(
      (rows) => rows.map((row) => row.readTable(comments)).toList(),
    );
  }

  /// Watches a single non-deleted comment in an active group.
  Stream<Comment?> watchComment(String id) {
    final query =
        select(comments)
            .join([innerJoin(groups, groups.id.equalsExp(comments.groupId))])
          ..where(
            comments.id.equals(id) &
                comments.deleted.equals(false) &
                groups.deleted.equals(false),
          );
    return query.watch().map((rows) {
      return rows.isEmpty ? null : rows.first.readTable(comments);
    });
  }

  /// Returns non-deleted comments of an active group.
  Future<List<Comment>> getComments(String groupId) async {
    final query =
        select(comments)
            .join([innerJoin(groups, groups.id.equalsExp(comments.groupId))])
          ..where(
            comments.groupId.equals(groupId) &
                comments.deleted.equals(false) &
                groups.deleted.equals(false),
          )
          ..orderBy([
            OrderingTerm.asc(comments.createdAt),
            OrderingTerm.asc(comments.id),
          ]);
    final rows = await query.get();
    return rows.map((row) => row.readTable(comments)).toList();
  }

  /// Inserts or replaces [comment].
  Future<void> upsertComment(CommentsCompanion comment) {
    return into(comments).insertOnConflictUpdate(comment);
  }

  /// Marks [id] as soft-deleted at the given server version and timestamp.
  Future<void> softDeleteComment(
    String id, {
    required int serverVersion,
    required DateTime updatedAt,
  }) async {
    await (update(comments)..where((row) => row.id.equals(id))).write(
      CommentsCompanion(
        deleted: const Value(true),
        serverVersion: Value(serverVersion),
        updatedAt: Value(updatedAt),
      ),
    );
  }
}
