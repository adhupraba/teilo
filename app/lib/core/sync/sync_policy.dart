import 'dart:convert';

import 'package:teilo/core/api/failures.dart';
import 'package:teilo/core/sync/conflict.dart';
import 'package:teilo/core/sync/outbox.dart';
import 'package:teilo/core/time/operational_timings.dart';

/// Storage action selected by [coalesceOutbox].
enum OutboxCoalesceKind {
  /// Insert a brand-new outbox row.
  insert,

  /// Update the pending fields of an existing row.
  update,

  /// Remove an unsent pending create and its never-synced local entity.
  remove,
}

/// Pure result of coalescing a local mutation into an outbox row.
class OutboxCoalesceAction {
  /// Creates a coalesce action.
  const new(this.kind, [this.entry]);

  /// Storage action to execute.
  final OutboxCoalesceKind kind;

  /// Resulting row for [OutboxCoalesceKind.insert] and
  /// [OutboxCoalesceKind.update]; `null` for [OutboxCoalesceKind.remove].
  final OutboxEntry? entry;
}

/// Coalesces an incoming local mutation into [existing] (if any).
///
/// Pending fields always take the new payload, a bumped global [localSeq] and
/// [freshOpId]. An existing attempt snapshot, in-flight flag and retry
/// metadata are preserved untouched. Pending creates stay creates with a null
/// base version until a create attempt is acknowledged, and a create followed
/// by a delete before any attempt removes the row.
OutboxCoalesceAction coalesceOutbox({
  required OutboxEntry? existing,
  required OutboxMutation incoming,
  required int localSeq,
  required String freshOpId,
}) {
  if (existing == null) {
    return OutboxCoalesceAction(
      OutboxCoalesceKind.insert,
      OutboxEntry(
        scopeKey: incoming.scopeKey,
        entityType: incoming.entityType,
        entityId: incoming.entityId,
        groupId: incoming.groupId,
        op: incoming.op,
        payload: incoming.payload,
        baseVersion: incoming.op == OutboxOp.create
            ? null
            : incoming.baseVersion,
        opId: freshOpId,
        localSeq: localSeq,
      ),
    );
  }

  if (existing.op == OutboxOp.create &&
      existing.baseVersion == null &&
      !existing.hasAttempt &&
      incoming.op == OutboxOp.delete) {
    return const OutboxCoalesceAction(OutboxCoalesceKind.remove);
  }

  late final OutboxOp nextOp;
  late final int? nextBaseVersion;
  if (existing.op == OutboxOp.create) {
    nextOp = incoming.op == OutboxOp.delete ? OutboxOp.delete : OutboxOp.create;
    nextBaseVersion = existing.baseVersion;
  } else if (incoming.op == OutboxOp.delete) {
    nextOp = OutboxOp.delete;
    nextBaseVersion = existing.baseVersion ?? incoming.baseVersion;
  } else {
    nextOp = incoming.op;
    nextBaseVersion = existing.baseVersion ?? incoming.baseVersion;
  }

  final payload =
      existing.op == OutboxOp.create && incoming.op == OutboxOp.update
      ? _mergeCreatePayload(existing.payload, incoming.payload)
      : incoming.payload;

  return OutboxCoalesceAction(
    OutboxCoalesceKind.update,
    OutboxEntry(
      scopeKey: incoming.scopeKey,
      entityType: incoming.entityType,
      entityId: incoming.entityId,
      groupId: incoming.groupId ?? existing.groupId,
      op: nextOp,
      payload: payload,
      baseVersion: nextBaseVersion,
      opId: freshOpId,
      localSeq: localSeq,
      attempts: existing.attempts,
      nextAttemptAt: existing.nextAttemptAt,
      lastError: existing.lastError,
      inFlight: existing.inFlight,
      attempt: existing.attempt,
    ),
  );
}

String? _mergeCreatePayload(String? createPayload, String? updatePayload) {
  if (createPayload == null || updatePayload == null) {
    return updatePayload;
  }
  try {
    final existing = jsonDecode(createPayload);
    final incoming = jsonDecode(updatePayload);
    if (existing is! Map<String, dynamic> ||
        incoming is! Map<String, dynamic>) {
      return updatePayload;
    }
    final merged = <String, dynamic>{...existing, ...incoming}
      ..remove('base_version');
    return jsonEncode(merged);
  } on FormatException {
    return updatePayload;
  }
}

/// Pure result of applying a successful push response to an outbox row.
class PushSuccessDecision {
  /// Creates a success decision.
  const new({required this.deleteRow, this.nextRow});

  /// Whether the outbox row is complete and must be removed.
  final bool deleteRow;

  /// Retained pending row advanced to `serverVersion` when [deleteRow] is
  /// false.
  final OutboxEntry? nextRow;
}

/// Decides how a successful server response advances [row].
///
/// When the pending edit still matches the attempted snapshot, the row is
/// complete. Otherwise the newer pending edit is retained with its payload,
/// operation, sequence and fresh key, `baseVersion` becomes [serverVersion],
/// retry metadata resets, and the attempt snapshot clears.
PushSuccessDecision onPushSuccess({
  required OutboxEntry row,
  required int serverVersion,
}) {
  final attempt = row.attempt!;
  if (row.localSeq == attempt.localSeq) {
    return const PushSuccessDecision(deleteRow: true);
  }
  return PushSuccessDecision(
    deleteRow: false,
    nextRow: OutboxEntry(
      scopeKey: row.scopeKey,
      entityType: row.entityType,
      entityId: row.entityId,
      groupId: row.groupId,
      op: row.op,
      payload: row.payload,
      baseVersion: serverVersion,
      opId: row.opId,
      localSeq: row.localSeq,
    ),
  );
}

/// Classification of an [ApiFailure] during a push attempt.
enum PushFailureDisposition {
  /// Transient failure: retry after exponential backoff.
  retry,

  /// Rate limited: retry after `Retry-After` or backoff.
  rateLimited,

  /// Authentication must be refreshed or signed out before retrying.
  authRequired,

  /// Rejection: drop the outbox row and restore server state.
  reject,
}

/// Pure decision describing how a failed push attempt proceeds.
class PushFailureDecision {
  /// Creates a failure decision.
  const new({required this.disposition, this.attempts = 0, this.nextAttemptAt});

  /// Failure classification.
  final PushFailureDisposition disposition;

  /// Failed attempt count after this failure.
  final int attempts;

  /// Earliest instant the row may next be pushed.
  final DateTime? nextAttemptAt;
}

/// Backoff delay for the given one-based [attempt] count.
Duration outboxBackoffForAttempt(int attempt) {
  const schedule = OperationalTimings.outboxRetryBackoff;
  return schedule[(attempt - 1).clamp(0, schedule.length - 1)];
}

/// Classifies [failure] for [row] at [now] without performing I/O.
PushFailureDecision onPushFailure({
  required OutboxEntry row,
  required ApiFailure failure,
  required DateTime now,
}) {
  return switch (failure) {
    AuthFailure() => const PushFailureDecision(
      disposition: PushFailureDisposition.authRequired,
    ),
    RateLimitedFailure(:final retryAfter) => _scheduledFailure(
      row,
      now,
      PushFailureDisposition.rateLimited,
      retryAfter,
    ),
    ConflictFailure() ||
    ValidationFailure() ||
    ForbiddenFailure() ||
    AlreadyExistsFailure() ||
    MemberFailure() ||
    NotFoundFailure() => const PushFailureDecision(
      disposition: PushFailureDisposition.reject,
    ),
    NetworkFailure() ||
    TimeoutFailure() ||
    ServerFailure() ||
    UnknownFailure() ||
    CursorExpiredFailure() => _scheduledFailure(
      row,
      now,
      PushFailureDisposition.retry,
      null,
    ),
  };
}

PushFailureDecision _scheduledFailure(
  OutboxEntry row,
  DateTime now,
  PushFailureDisposition disposition,
  Duration? retryAfter,
) {
  final attempts = row.attempts + 1;
  final delay = retryAfter ?? outboxBackoffForAttempt(attempts);
  return PushFailureDecision(
    disposition: disposition,
    attempts: attempts,
    nextAttemptAt: now.add(delay),
  );
}

/// Routes a rejection [failure] for [row] to notice, drop and restore actions.
RejectionDecision onRejection({
  required OutboxEntry row,
  required ApiFailure failure,
}) {
  final entityType = row.entityType;
  final groupId = row.groupId;
  final entityId = row.entityId;
  final isProfile = entityType == OutboxEntityTypes.profile;
  return switch (failure) {
    ConflictFailure(
      :final problem,
      :final actorId,
      :final currentVersion,
      :final currentDeleted,
    ) =>
      RejectionDecision(
        kind: RejectionKind.conflict,
        notice: NoticeEvent.conflict(
          entityType: entityType,
          actorUserId: actorId,
          currentVersion: currentVersion,
          currentDeleted: currentDeleted,
          groupId: groupId,
          entityId: entityId,
          problemCode: problem.code,
        ),
        restore: _groupOrProfileRestore(isProfile: isProfile, groupId: groupId),
        dropGroupRows: false,
      ),
    ValidationFailure(:final problem) => RejectionDecision(
      kind: RejectionKind.validationRejected,
      notice: NoticeEvent.validationRejected(
        entityType: entityType,
        groupId: groupId,
        entityId: entityId,
        problemCode: problem.code,
      ),
      restore: _groupOrProfileRestore(isProfile: isProfile, groupId: groupId),
      dropGroupRows: false,
    ),
    ForbiddenFailure() => RejectionDecision(
      kind: RejectionKind.forbidden,
      notice: NoticeEvent.forbidden(
        entityType: entityType,
        groupId: groupId,
        entityId: entityId,
      ),
      restore: isProfile ? RestoreTarget.none : _groupRestore(groupId),
      dropGroupRows: false,
    ),
    AlreadyExistsFailure() => RejectionDecision(
      kind: RejectionKind.alreadyExists,
      notice: NoticeEvent.alreadyExists(
        entityType: entityType,
        groupId: groupId,
        entityId: entityId,
      ),
      restore: _groupRestore(groupId),
      dropGroupRows: false,
    ),
    MemberFailure() || NotFoundFailure(code: 'not_member') => RejectionDecision(
      kind: RejectionKind.membership,
      notice: NoticeEvent.leftGroup(
        groupId: groupId ?? '',
        entityType: entityType,
        entityId: entityId,
      ),
      restore: RestoreTarget.markGroupLeft,
      dropGroupRows: true,
    ),
    NotFoundFailure(:final code) => RejectionDecision(
      kind: RejectionKind.notFound,
      notice: NoticeEvent.notFound(
        entityType: entityType,
        groupId: groupId,
        entityId: entityId,
        code: code,
      ),
      restore: _groupRestore(groupId),
      dropGroupRows: false,
    ),
    _ => throw ArgumentError.value(failure, 'failure', 'not a rejection'),
  };
}

RestoreTarget _groupOrProfileRestore({
  required bool isProfile,
  required String? groupId,
}) {
  if (isProfile) {
    return RestoreTarget.profile;
  }
  return _groupRestore(groupId);
}

RestoreTarget _groupRestore(String? groupId) {
  if (groupId != null) {
    return RestoreTarget.groupSnapshot;
  }
  return RestoreTarget.none;
}
