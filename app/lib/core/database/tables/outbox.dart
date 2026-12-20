import 'package:drift/drift.dart';

/// Durable coalesced outbox for local mutations awaiting sync.
@TableIndex(name: 'outbox_local_seq_idx', columns: {#localSeq})
class Outbox extends Table {
  /// Normative command-specific coalescing key.
  TextColumn get scopeKey => text()();

  /// Synced entity type.
  TextColumn get entityType => text()();

  /// Synced entity id.
  TextColumn get entityId => text()();

  /// Owning group id for group-scoped commands.
  TextColumn get groupId => text().nullable()();

  /// Pending operation (`create`, `update`, `delete`).
  TextColumn get op => text()();

  /// JSON-encoded pending request payload.
  TextColumn get payload => text().nullable()();

  /// Base version captured for optimistic concurrency.
  IntColumn get baseVersion => integer().nullable()();

  /// Fresh idempotency key for the pending attempt.
  TextColumn get opId => text()();

  /// Global monotonic ordering sequence from `local_meta.outbox_local_seq`.
  IntColumn get localSeq => integer()();

  /// Delivery attempts recorded for the in-flight snapshot.
  IntColumn get attempts => integer().withDefault(const Constant(0))();

  /// Earliest instant the row may next be pushed.
  DateTimeColumn get nextAttemptAt => dateTime().nullable()();

  /// Last delivery error message, if any.
  TextColumn get lastError => text().nullable()();

  /// Whether a request for the attempt snapshot is currently executing.
  BoolColumn get inFlight => boolean().withDefault(const Constant(false))();

  /// Snapshot of the pending local sequence at attempt start.
  IntColumn get inFlightLocalSeq => integer().nullable()();

  /// Snapshot of the op id sent for the in-flight attempt.
  TextColumn get inFlightOpId => text().nullable()();

  /// Snapshot of the JSON payload sent for the in-flight attempt.
  TextColumn get inFlightPayload => text().nullable()();

  /// Snapshot of the operation sent for the in-flight attempt.
  TextColumn get inFlightOp => text().nullable()();

  /// Snapshot of the base version sent for the in-flight attempt.
  IntColumn get inFlightBaseVersion => integer().nullable()();

  @override
  Set<Column> get primaryKey => {scopeKey};
}
