import 'package:teilo/core/database/app_database.dart';
import 'package:uuid/uuid.dart';

/// Canonical `entity_type` values stored in outbox rows and typed notices.
abstract final class OutboxEntityTypes {
  /// Caller profile update.
  static const String profile = 'profile';

  /// Group create, update or delete.
  static const String group = 'group';

  /// Group membership command (add, mute or remove).
  static const String groupMember = 'group_member';

  /// Expense create, update or delete.
  static const String expense = 'expense';

  /// Settlement create, update or delete.
  static const String settlement = 'settlement';

  /// Comment create, update or delete.
  static const String comment = 'comment';
}

/// Outbox operation kinds mirroring the database `op` column.
enum OutboxOp {
  /// Insert a new entity on the server.
  create(OutboxOps.create),

  /// Replace an existing entity on the server.
  update(OutboxOps.update),

  /// Soft-delete an existing entity on the server.
  delete(OutboxOps.delete);

  /// Creates an outbox operation with its stored [value].
  new(this.value);

  /// Wire/database string value (`create`, `update` or `delete`).
  final String value;

  /// Parses a stored operation string into an [OutboxOp].
  static OutboxOp parse(String value) {
    return values.firstWhere((op) => op.value == value);
  }
}

/// Immutable snapshot of the exact request sent for the current attempt.
class OutboxAttempt {
  /// Creates an attempt snapshot.
  const new({
    required this.localSeq,
    required this.opId,
    required this.payload,
    required this.op,
    required this.baseVersion,
  });

  /// Pending sequence captured when the attempt started.
  final int localSeq;

  /// Idempotency key sent for this attempt.
  final String opId;

  /// JSON payload sent for this attempt.
  final String? payload;

  /// Operation sent for this attempt.
  final OutboxOp op;

  /// Base version sent for this attempt.
  final int? baseVersion;
}

/// Immutable view of an outbox row with its pending and attempt fields.
class OutboxEntry {
  /// Creates an outbox entry.
  const new({
    required this.scopeKey,
    required this.entityType,
    required this.entityId,
    required this.op,
    required this.opId,
    required this.localSeq,
    this.groupId,
    this.payload,
    this.baseVersion,
    this.attempts = 0,
    this.nextAttemptAt,
    this.lastError,
    this.inFlight = false,
    this.attempt,
  });

  /// Normative command-specific coalescing key.
  final String scopeKey;

  /// Synced entity type.
  final String entityType;

  /// Synced entity identifier.
  final String entityId;

  /// Owning group identifier for group-scoped rows.
  final String? groupId;

  /// Pending operation.
  final OutboxOp op;

  /// JSON-encoded pending request payload.
  final String? payload;

  /// Pending base version for optimistic concurrency.
  final int? baseVersion;

  /// Fresh idempotency key for the pending attempt.
  final String opId;

  /// Global monotonic ordering sequence.
  final int localSeq;

  /// Number of failed attempts recorded for the snapshot.
  final int attempts;

  /// Earliest instant the row may next be pushed.
  final DateTime? nextAttemptAt;

  /// Stable error key from the last failure, if any.
  final String? lastError;

  /// Whether an attempt request is currently executing.
  final bool inFlight;

  /// Persisted attempt snapshot, when one exists.
  final OutboxAttempt? attempt;

  /// Whether an attempt snapshot is present.
  bool get hasAttempt => attempt != null;
}

/// Incoming local mutation to coalesce into the outbox.
class OutboxMutation {
  /// Creates an incoming local mutation.
  const new({
    required this.scopeKey,
    required this.entityType,
    required this.entityId,
    required this.op,
    this.groupId,
    this.payload,
    this.baseVersion,
  });

  /// Normative command-specific coalescing key.
  final String scopeKey;

  /// Synced entity type.
  final String entityType;

  /// Synced entity identifier.
  final String entityId;

  /// Owning group identifier for group-scoped rows.
  final String? groupId;

  /// Operation requested by the local mutation.
  final OutboxOp op;

  /// JSON-encoded request payload.
  final String? payload;

  /// Requested base version, when applicable.
  final int? baseVersion;
}

/// Mapping from Drift outbox rows to pure [OutboxEntry] values.
extension OutboxDataMapping on OutboxData {
  /// Converts this Drift row into an [OutboxEntry].
  OutboxEntry toOutboxEntry() {
    final hasSnapshot =
        inFlightLocalSeq != null ||
        inFlightOpId != null ||
        inFlightPayload != null ||
        inFlightOp != null ||
        inFlightBaseVersion != null;
    final snapshot = hasSnapshot
        ? OutboxAttempt(
            localSeq: inFlightLocalSeq ?? localSeq,
            opId: inFlightOpId ?? opId,
            payload: inFlightPayload,
            op: OutboxOp.parse(inFlightOp ?? op),
            baseVersion: inFlightBaseVersion,
          )
        : null;
    return OutboxEntry(
      scopeKey: scopeKey,
      entityType: entityType,
      entityId: entityId,
      groupId: groupId,
      op: OutboxOp.parse(op),
      payload: payload,
      baseVersion: baseVersion,
      opId: opId,
      localSeq: localSeq,
      attempts: attempts,
      nextAttemptAt: nextAttemptAt,
      lastError: lastError,
      inFlight: inFlight,
      attempt: snapshot,
    );
  }
}

const Uuid _uuid = Uuid();

/// Generates a fresh UUIDv7 pending operation/idempotency key.
String generateOutboxOpId() => _uuid.v7();
