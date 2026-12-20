import 'package:drift/drift.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/database/tables/local_meta.dart';
import 'package:teilo/core/database/tables/outbox.dart';
import 'package:uuid/uuid.dart';

part 'outbox_dao.g.dart';

/// Durable coalescing outbox with explicit in-flight attempt snapshots.
@DriftAccessor(tables: [Outbox, LocalMeta])
class OutboxDao extends DatabaseAccessor<AppDatabase> with _$OutboxDaoMixin {
  /// Creates a DAO bound to [attachedDatabase].
  new(super.attachedDatabase);

  static const Uuid _uuid = Uuid();

  /// Inserts or coalesces the pending row identified by [scopeKey].
  ///
  /// A new row receives the next global `localSeq` from
  /// `local_meta.outbox_local_seq` and a fresh UUIDv7 `opId`. Existing rows
  /// always refresh their pending fields and sequence, while any in-flight
  /// attempt snapshot is left untouched.
  Future<OutboxData> upsert({
    required String scopeKey,
    required String entityType,
    required String entityId,
    required String op,
    String? groupId,
    String? payload,
    int? baseVersion,
  }) {
    if (!OutboxOps.all.contains(op)) {
      throw ArgumentError.value(
        op,
        'op',
        'must be one of ${OutboxOps.all.join(', ')}',
      );
    }

    return transaction(() async {
      final existing = await get(scopeKey);
      final localSeq = await _nextLocalSeq();
      final pendingOpId = _uuid.v7();

      var nextOp = op;
      var nextBaseVersion = baseVersion;
      var nextGroupId = groupId;

      if (existing != null) {
        nextGroupId = groupId ?? existing.groupId;
        if (existing.op == OutboxOps.create && op != OutboxOps.delete) {
          nextOp = OutboxOps.create;
          nextBaseVersion = null;
        } else if (op == OutboxOps.delete) {
          nextOp = OutboxOps.delete;
          nextBaseVersion = baseVersion ?? existing.baseVersion;
        } else if (existing.op == OutboxOps.update ||
            existing.op == OutboxOps.delete) {
          nextOp = op;
          nextBaseVersion = existing.baseVersion ?? baseVersion;
        }
      }

      if (existing == null) {
        await into(outbox).insert(
          OutboxCompanion.insert(
            scopeKey: scopeKey,
            entityType: entityType,
            entityId: entityId,
            groupId: Value(nextGroupId),
            op: nextOp,
            payload: Value(payload),
            baseVersion: Value(nextBaseVersion),
            opId: pendingOpId,
            localSeq: localSeq,
          ),
        );
      } else {
        await (update(
          outbox,
        )..where((row) => row.scopeKey.equals(scopeKey))).write(
          OutboxCompanion(
            entityType: Value(entityType),
            entityId: Value(entityId),
            groupId: Value(nextGroupId),
            op: Value(nextOp),
            payload: Value(payload),
            baseVersion: Value(nextBaseVersion),
            opId: Value(pendingOpId),
            localSeq: Value(localSeq),
          ),
        );
      }

      return (await get(scopeKey))!;
    });
  }

  /// Reads the row for [scopeKey], or `null` when absent.
  Future<OutboxData?> get(String scopeKey) {
    final query = select(outbox)..where((row) => row.scopeKey.equals(scopeKey));
    return query.getSingleOrNull();
  }

  /// Returns every outbox row ordered by `localSeq`.
  Future<List<OutboxData>> getAll() {
    final query = select(outbox)
      ..orderBy([(row) => OrderingTerm.asc(row.localSeq)]);
    return query.get();
  }

  /// Watches every outbox row ordered by `localSeq`.
  Stream<List<OutboxData>> watchAll() {
    final query = select(outbox)
      ..orderBy([(row) => OrderingTerm.asc(row.localSeq)]);
    return query.watch();
  }

  /// Watches the number of pending outbox rows.
  Stream<int> watchPendingCount() => watchAll().map((rows) => rows.length);

  /// Deletes the row for [scopeKey], returning the number of deleted rows.
  Future<int> deleteByScopeKey(String scopeKey) {
    return (delete(outbox)..where((row) => row.scopeKey.equals(scopeKey))).go();
  }

  /// Deletes every outbox row belonging to [groupId].
  Future<int> deleteByGroupId(String groupId) {
    return (delete(outbox)..where((row) => row.groupId.equals(groupId))).go();
  }

  /// Deletes every outbox row.
  Future<int> deleteAll() => delete(outbox).go();

  /// Returns rows due at [now], ordered by `localSeq`.
  Future<List<OutboxData>> listDue(DateTime now, {int? limit}) {
    final query = select(outbox)
      ..where(
        (row) =>
            row.nextAttemptAt.isNull() |
            row.nextAttemptAt.isSmallerOrEqualValue(now),
      )
      ..orderBy([(row) => OrderingTerm.asc(row.localSeq)]);
    if (limit != null) {
      query.limit(limit);
    }
    return query.get();
  }

  /// Returns the next due row at [now] in `localSeq` order, if any.
  Future<OutboxData?> nextDue(DateTime now) async {
    final rows = await listDue(now, limit: 1);
    return rows.isEmpty ? null : rows.first;
  }

  /// Returns the earliest row by `localSeq`, regardless of its due time.
  Future<OutboxData?> nextInOrder() async {
    final query = select(outbox)
      ..orderBy([(row) => OrderingTerm.asc(row.localSeq)])
      ..limit(1);
    final rows = await query.get();
    return rows.isEmpty ? null : rows.first;
  }

  /// Starts an attempt for [scopeKey], snapshotting pending fields if needed.
  ///
  /// Returns `null` when no row exists. When a snapshot is already present it
  /// is preserved and only the `inFlight` flag is set.
  Future<OutboxData?> markAttemptStarted(String scopeKey) {
    return transaction(() async {
      final row = await get(scopeKey);
      if (row == null) {
        return null;
      }
      final hasSnapshot =
          row.inFlightLocalSeq != null ||
          row.inFlightOpId != null ||
          row.inFlightPayload != null ||
          row.inFlightOp != null ||
          row.inFlightBaseVersion != null;
      final companion = hasSnapshot
          ? const OutboxCompanion(inFlight: Value(true))
          : OutboxCompanion(
              inFlight: const Value(true),
              inFlightLocalSeq: Value(row.localSeq),
              inFlightOpId: Value(row.opId),
              inFlightPayload: Value(row.payload),
              inFlightOp: Value(row.op),
              inFlightBaseVersion: Value(row.baseVersion),
            );
      await (update(
        outbox,
      )..where((table) => table.scopeKey.equals(scopeKey))).write(companion);
      return await get(scopeKey);
    });
  }

  /// Clears only the `inFlight` flag, preserving any attempt snapshot.
  Future<void> clearInFlight(String scopeKey) async {
    await (update(outbox)..where((row) => row.scopeKey.equals(scopeKey))).write(
      const OutboxCompanion(inFlight: Value(false)),
    );
  }

  /// Clears the in-flight flag and every attempt snapshot field.
  Future<void> clearAttemptSnapshot(String scopeKey) async {
    await (update(outbox)..where((row) => row.scopeKey.equals(scopeKey))).write(
      const OutboxCompanion(
        inFlight: Value(false),
        inFlightLocalSeq: Value(null),
        inFlightOpId: Value(null),
        inFlightPayload: Value(null),
        inFlightOp: Value(null),
        inFlightBaseVersion: Value(null),
      ),
    );
  }

  /// Records retry metadata after a transient failure of the attempt snapshot.
  Future<void> recordAttemptFailure(
    String scopeKey, {
    required int attempts,
    DateTime? nextAttemptAt,
    String? lastError,
  }) async {
    await (update(outbox)..where((row) => row.scopeKey.equals(scopeKey))).write(
      OutboxCompanion(
        attempts: Value(attempts),
        nextAttemptAt: Value(nextAttemptAt),
        lastError: Value(lastError),
        inFlight: const Value(false),
      ),
    );
  }

  /// Clears `inFlight` flags on all rows while preserving snapshots.
  ///
  /// Used on restart recovery so the next push replays exact snapshots first.
  Future<void> resetInFlightFlags() async {
    await update(outbox).write(const OutboxCompanion(inFlight: Value(false)));
  }

  Future<int> _nextLocalSeq() async {
    final query = select(localMeta)
      ..where((row) => row.key.equals(LocalMetaKeys.outboxLocalSeq));
    final row = await query.getSingleOrNull();
    final current = int.tryParse(row?.value ?? '') ?? 0;
    final next = current + 1;
    await into(localMeta).insertOnConflictUpdate(
      LocalMetaCompanion.insert(
        key: LocalMetaKeys.outboxLocalSeq,
        value: '$next',
      ),
    );
    return next;
  }
}
