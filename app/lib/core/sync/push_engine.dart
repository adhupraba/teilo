import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:teilo/core/api/api.dart' as api;
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/sync/conflict.dart';
import 'package:teilo/core/sync/group_snapshot_refresher.dart';
import 'package:teilo/core/sync/outbox.dart';
import 'package:teilo/core/sync/sync_policy.dart';
import 'package:teilo/core/time/clock.dart';
import 'package:teilo/core/time/system_clock.dart';

/// Callback receiving typed notice events produced by rejection handling.
typedef NoticeSink = void Function(NoticeEvent event);

/// Drains the durable outbox in ascending global `localSeq` order.
///
/// Each row is sent using its attempt snapshot idempotency key. Success applies
/// the returned server entity and clears or advances the row; transient
/// failures keep the snapshot and schedule exponential backoff; rejections drop
/// the row, emit a typed notice and restore server state.
class PushEngine {
  /// Creates a push engine bound to `db`, `api` and `refresher`.
  new({
    required this._db,
    required this._api,
    required this._userId,
    required this._refresher,
    TeiloClock? clock,
    this._onNotice,
    this._onAuthRequired,
  }) : _clock = clock ?? const SystemClock();

  final AppDatabase _db;
  final api.ApiClient _api;
  final String _userId;
  final GroupSnapshotRefresher _refresher;
  final TeiloClock _clock;
  final NoticeSink? _onNotice;
  final Future<void> Function()? _onAuthRequired;

  Future<void>? _drainInFlight;
  bool _drainRequested = false;
  api.ApiFailure? _lastTransientFailure;

  DateTime _now() => _clock.now().toUtc();

  /// Returns and clears the latest transient push failure observed by a
  /// drain, if any. Used by the sync controller to surface status.
  api.ApiFailure? consumeLastTransientFailure() {
    final failure = _lastTransientFailure;
    _lastTransientFailure = null;
    return failure;
  }

  /// Clears stale `inFlight` flags after a restart while preserving attempt
  /// snapshots and pending fields.
  ///
  /// Call at boot when no drain is active; a no-op while [drain] is running so
  /// an active request's in-flight marker is never cleared.
  Future<void> recoverFromRestart() async {
    if (_drainInFlight != null) {
      return;
    }
    await _db.outboxDao.resetInFlightFlags();
  }

  /// Refreshes every group id queued for snapshot resync.
  Future<void> drainResyncGroups() {
    return drainResyncGroupIds(
      db: _db,
      refresher: _refresher,
      userId: _userId,
      clock: _clock,
    );
  }

  /// Drains all due outbox rows sequentially until none remain due.
  ///
  /// Concurrent calls share one active single-flight run; a call arriving
  /// while a run is active requests one follow-up pass before the shared
  /// future completes, preventing out-of-order or duplicate sends.
  Future<void> drain({bool includeResync = true}) {
    final active = _drainInFlight;
    if (active != null) {
      _drainRequested = true;
      return active;
    }
    late final Future<void> future;
    future = _drainLoop(includeResync).whenComplete(() {
      if (identical(_drainInFlight, future)) {
        _drainInFlight = null;
      }
    });
    _drainInFlight = future;
    return future;
  }

  Future<void> _drainLoop(bool includeResync) async {
    do {
      _drainRequested = false;
      await _drainOnce(includeResync: includeResync);
    } while (_drainRequested);
  }

  Future<void> _drainOnce({required bool includeResync}) async {
    if (includeResync) {
      await drainResyncGroups();
    }
    while (true) {
      final now = _now();
      final head = await _db.outboxDao.nextInOrder();
      if (head == null) {
        return;
      }
      final nextAttemptAt = head.nextAttemptAt?.toUtc();
      if (nextAttemptAt != null && nextAttemptAt.isAfter(now)) {
        return;
      }
      final started = await _db.outboxDao.markAttemptStarted(head.scopeKey);
      if (started == null) {
        continue;
      }
      final row = started.toOutboxEntry();
      final attempt = row.attempt!;
      final Object response;
      try {
        response = await _send(row, attempt);
      } on api.ApiFailure catch (failure) {
        final stop = await _handleFailure(row, failure, _now());
        if (stop) {
          return;
        }
        continue;
      }
      final version = _versionOf(response);
      await _db.transaction(() async {
        final latestRaw = await _db.outboxDao.get(row.scopeKey);
        if (latestRaw == null) {
          await _applyServerResponse(row, response, replaceFields: false);
          return;
        }
        final latest = latestRaw.toOutboxEntry();
        final decision = onPushSuccess(row: latest, serverVersion: version);
        await _applyServerResponse(
          latest,
          response,
          replaceFields: decision.deleteRow,
        );
        if (decision.deleteRow) {
          await _db.outboxDao.deleteByScopeKey(row.scopeKey);
        } else {
          final next = decision.nextRow!;
          await (_db.update(
            _db.outbox,
          )..where((table) => table.scopeKey.equals(row.scopeKey))).write(
            OutboxCompanion(
              op: Value(next.op.value),
              payload: Value(next.payload),
              baseVersion: Value(next.baseVersion),
              opId: Value(next.opId),
              localSeq: Value(next.localSeq),
              attempts: const Value(0),
              nextAttemptAt: const Value(null),
              lastError: const Value(null),
              inFlight: const Value(false),
              inFlightLocalSeq: const Value(null),
              inFlightOpId: const Value(null),
              inFlightPayload: const Value(null),
              inFlightOp: const Value(null),
              inFlightBaseVersion: const Value(null),
            ),
          );
        }
      });
    }
  }

  Future<bool> _handleFailure(
    OutboxEntry row,
    api.ApiFailure failure,
    DateTime now,
  ) async {
    final decision = onPushFailure(row: row, failure: failure, now: now);
    switch (decision.disposition) {
      case PushFailureDisposition.retry:
      case PushFailureDisposition.rateLimited:
        _lastTransientFailure = failure;
        await _db.outboxDao.recordAttemptFailure(
          row.scopeKey,
          attempts: decision.attempts,
          nextAttemptAt: decision.nextAttemptAt,
          lastError: failure.messageKey,
        );
        // Preserve strict localSeq head-of-line ordering: later rows wait
        // until the blocked head succeeds or is rejected.
        return true;
      case PushFailureDisposition.authRequired:
        await _db.outboxDao.clearInFlight(row.scopeKey);
        final handler = _onAuthRequired;
        if (handler != null) {
          await handler();
        }
        return true;
      case PushFailureDisposition.reject:
        final rejection = onRejection(row: row, failure: failure);
        await _executeRejection(row, rejection);
        return false;
    }
  }

  Future<void> _executeRejection(
    OutboxEntry row,
    RejectionDecision rejection,
  ) async {
    final groupId = row.groupId ?? _scopeGroupIdOrNull(row);
    await _db.transaction(() async {
      if (rejection.dropGroupRows && groupId != null) {
        await _db.outboxDao.deleteByGroupId(groupId);
      } else {
        await _db.outboxDao.deleteByScopeKey(row.scopeKey);
      }
      if (rejection.restore == RestoreTarget.markGroupLeft && groupId != null) {
        await removeResyncGroupId(_db, groupId);
        final existing = await _db.groupMembersDao.getMember(groupId, _userId);
        if (existing != null) {
          final now = _now();
          await _db.groupMembersDao.markLeft(
            groupId,
            _userId,
            leftAt: now,
            updatedAt: now,
          );
        }
      }
    });
    final notice = rejection.notice;
    switch (rejection.restore) {
      case RestoreTarget.none:
      case RestoreTarget.markGroupLeft:
        break;
      case RestoreTarget.groupSnapshot:
        if (groupId == null) {
          break;
        }
        try {
          await _refresher.refresh(groupId);
          if (!await hasPendingOutboxForGroup(_db, groupId)) {
            await removeResyncGroupId(_db, groupId);
          }
        } on Object catch (error) {
          if (isTerminalSnapshotFailure(error)) {
            final rejectedLocalCreate =
                row.entityType == OutboxEntityTypes.group &&
                row.op == OutboxOp.create;
            await reconcileTerminalSnapshotFailure(
              db: _db,
              groupId: groupId,
              error: error,
              userId: _userId,
              now: _now(),
              removeLocalGroup: rejectedLocalCreate,
            );
          } else {
            await addResyncGroupId(_db, groupId);
          }
        }
      case RestoreTarget.profile:
        try {
          final profile = await _api.getMe();
          await _applyProfile(profile, replaceFields: true);
        } on Object {
          // Keep the rejected row dropped; the next sync can refresh again.
        }
    }
    _onNotice?.call(notice);
  }

  String? _scopeGroupIdOrNull(OutboxEntry row) {
    final parts = row.scopeKey.split(':');
    if (parts.length > 1 && parts[1].isNotEmpty) {
      return parts[1];
    }
    return null;
  }

  String _scopeGroupId(OutboxEntry row) {
    final groupId = row.groupId ?? _scopeGroupIdOrNull(row);
    if (groupId == null) {
      throw StateError('Missing group id for ${row.scopeKey}');
    }
    return groupId;
  }

  Map<String, dynamic> _decodePayload(OutboxAttempt attempt) {
    final raw = attempt.payload;
    if (raw == null) {
      return <String, dynamic>{};
    }
    final decoded = jsonDecode(raw);
    return Map<String, dynamic>.from(decoded as Map);
  }

  Map<String, dynamic> _withBaseVersion(
    Map<String, dynamic> payload,
    OutboxAttempt attempt,
  ) {
    final body = Map<String, dynamic>.from(payload);
    if (attempt.baseVersion != null) {
      body['base_version'] = attempt.baseVersion;
    }
    return body;
  }

  api.MutationContext _context(OutboxAttempt attempt) {
    return api.MutationContext(idempotencyKey: attempt.opId);
  }

  OutboxOp _effectiveOp(OutboxAttempt attempt) {
    if (attempt.op == OutboxOp.create && attempt.baseVersion != null) {
      return OutboxOp.update;
    }
    return attempt.op;
  }

  Future<Object> _send(OutboxEntry row, OutboxAttempt attempt) {
    final kind = row.scopeKey.split(':').first;
    final payload = _decodePayload(attempt);
    final context = _context(attempt);
    final effectiveOp = _effectiveOp(attempt);
    switch (kind) {
      case 'profile':
        return _api.updateMe(
          api.UpdateMeRequest.fromJson(_withBaseVersion(payload, attempt)),
          context: context,
        );
      case 'group':
        if (effectiveOp == OutboxOp.create) {
          return _api.createGroup(
            api.CreateGroupRequest.fromJson(payload),
            context: context,
          );
        }
        if (effectiveOp == OutboxOp.update) {
          return _api.updateGroup(
            row.entityId,
            api.UpdateGroupRequest.fromJson(_withBaseVersion(payload, attempt)),
            context: context,
          );
        }
        return _api.deleteGroup(
          row.entityId,
          attempt.baseVersion!,
          context: context,
        );
      case 'group_member_add':
        final userId = payload['user_id'] as String? ?? row.entityId;
        return _api.addGroupMember(
          _scopeGroupId(row),
          userId,
          context: context,
        );
      case 'group_member_mute':
        return _api.setMyMuted(
          _scopeGroupId(row),
          payload['muted'] as bool? ?? false,
          context: context,
        );
      case 'group_member_remove':
        return _api.removeGroupMember(
          _scopeGroupId(row),
          row.entityId,
          context: context,
        );
      case 'expense':
        if (effectiveOp == OutboxOp.create) {
          return _api.createExpense(
            api.CreateExpenseRequest.fromJson(payload),
            context: context,
          );
        }
        if (effectiveOp == OutboxOp.update) {
          return _api.updateExpense(
            row.entityId,
            api.UpdateExpenseRequest.fromJson(
              _withBaseVersion(payload, attempt),
            ),
            context: context,
          );
        }
        return _api.deleteExpense(
          row.entityId,
          attempt.baseVersion!,
          context: context,
        );
      case 'settlement':
        if (effectiveOp == OutboxOp.create) {
          return _api.createSettlement(
            api.CreateSettlementRequest.fromJson(payload),
            context: context,
          );
        }
        if (effectiveOp == OutboxOp.update) {
          return _api.updateSettlement(
            row.entityId,
            api.UpdateSettlementRequest.fromJson(
              _withBaseVersion(payload, attempt),
            ),
            context: context,
          );
        }
        return _api.deleteSettlement(
          row.entityId,
          attempt.baseVersion!,
          context: context,
        );
      case 'comment':
        if (effectiveOp == OutboxOp.create) {
          return _commentExpenseId(row.entityId).then(
            (expenseId) => _api.createComment(
              expenseId,
              api.CreateCommentRequest.fromJson(payload),
              context: context,
            ),
          );
        }
        if (effectiveOp == OutboxOp.update) {
          return _api.updateComment(
            row.entityId,
            api.UpdateCommentRequest.fromJson(
              _withBaseVersion(payload, attempt),
            ),
            context: context,
          );
        }
        return _api.deleteComment(
          row.entityId,
          attempt.baseVersion!,
          context: context,
        );
      default:
        throw StateError('Unsupported outbox scope ${row.scopeKey}');
    }
  }

  Future<String> _commentExpenseId(String commentId) async {
    final row = await (_db.select(
      _db.comments,
    )..where((table) => table.id.equals(commentId))).getSingleOrNull();
    if (row == null) {
      throw StateError('Unknown comment $commentId');
    }
    return row.expenseId;
  }

  int _versionOf(Object response) {
    return switch (response) {
      api.Profile(:final version) => version,
      api.Group(:final version) => version,
      api.GroupMember(:final version) => version,
      api.Expense(:final version) => version,
      api.Settlement(:final version) => version,
      api.Comment(:final version) => version,
      api.DeletedEntity(:final version) => version,
      _ => throw StateError('Unsupported response'),
    };
  }

  Future<void> _applyServerResponse(
    OutboxEntry row,
    Object response, {
    required bool replaceFields,
  }) async {
    switch (response) {
      case final api.Profile profile:
        await _applyProfile(profile, replaceFields: replaceFields);
        return;
      case final api.Group group:
        await _applyGroup(group, replaceFields: replaceFields);
        return;
      case final api.GroupMember member:
        await _applyMember(member, replaceFields: replaceFields);
        return;
      case final api.Expense expense:
        await _applyExpense(expense, replaceFields: replaceFields);
        return;
      case final api.Settlement settlement:
        await _applySettlement(settlement, replaceFields: replaceFields);
        return;
      case final api.Comment comment:
        await _applyComment(comment, replaceFields: replaceFields);
        return;
      case final api.DeletedEntity deleted:
        await _applyDeleted(row, deleted);
        return;
      default:
        throw StateError('Unsupported response for ${row.scopeKey}');
    }
  }

  Future<void> _applyProfile(
    api.Profile profile, {
    required bool replaceFields,
  }) async {
    final existing = await _db.profilesDao.getProfile(profile.id);
    if (replaceFields || existing == null) {
      await _db.profilesDao.upsertProfile(
        ProfilesCompanion.insert(
          id: profile.id,
          email: profile.email,
          displayName: profile.displayName,
          avatarColor: profile.avatarColor,
          locale: profile.locale,
          notificationPrefs: jsonEncode(profile.notificationPrefs.toJson()),
          serverVersion: profile.version,
          updatedAt: profile.updatedAt.toUtc(),
          deleted: const Value(false),
        ),
      );
      return;
    }
    await (_db.update(
      _db.profiles,
    )..where((row) => row.id.equals(profile.id))).write(
      ProfilesCompanion(
        serverVersion: Value(profile.version),
        updatedAt: Value(profile.updatedAt.toUtc()),
      ),
    );
  }

  Future<void> _applyGroup(
    api.Group group, {
    required bool replaceFields,
  }) async {
    if (replaceFields) {
      await _db.groupsDao.upsertGroup(
        GroupsCompanion.insert(
          id: group.id,
          name: group.name,
          currency: group.currency,
          icon: group.icon,
          color: group.color,
          simplifyDebts: Value(group.simplifyDebts),
          createdBy: group.createdBy,
          serverVersion: group.version,
          updatedAt: group.updatedAt.toUtc(),
          deleted: const Value(false),
        ),
      );
      return;
    }
    await (_db.update(
      _db.groups,
    )..where((row) => row.id.equals(group.id))).write(
      GroupsCompanion(
        serverVersion: Value(group.version),
        updatedAt: Value(group.updatedAt.toUtc()),
      ),
    );
  }

  Future<void> _applyMember(
    api.GroupMember member, {
    required bool replaceFields,
  }) async {
    if (replaceFields) {
      await _db.groupMembersDao.upsertMember(
        GroupMembersCompanion.insert(
          groupId: member.groupId,
          userId: member.userId,
          role: member.role,
          muted: Value(member.muted),
          joinedAt: member.joinedAt.toUtc(),
          leftAt: Value(member.leftAt?.toUtc()),
          serverVersion: member.version,
          updatedAt: member.updatedAt.toUtc(),
        ),
      );
      return;
    }
    await (_db.update(_db.groupMembers)..where(
          (row) =>
              row.groupId.equals(member.groupId) &
              row.userId.equals(member.userId),
        ))
        .write(
          GroupMembersCompanion(
            serverVersion: Value(member.version),
            updatedAt: Value(member.updatedAt.toUtc()),
          ),
        );
  }

  Future<void> _applyExpense(
    api.Expense expense, {
    required bool replaceFields,
  }) async {
    if (replaceFields) {
      await _db.expensesDao.upsertExpenseWithParts(
        expense.id,
        ExpensesCompanion.insert(
          id: expense.id,
          groupId: expense.groupId,
          description: expense.description,
          amountMinor: expense.amountMinor,
          currency: expense.currency,
          category: expense.category,
          expenseDate: expense.expenseDate,
          notes: Value(expense.notes),
          splitMode: expense.splitMode,
          createdBy: expense.createdBy,
          serverVersion: expense.version,
          updatedAt: expense.updatedAt.toUtc(),
          deleted: const Value(false),
        ),
        payers: <ExpensePayersCompanion>[
          for (final payer in expense.payers)
            ExpensePayersCompanion.insert(
              expenseId: expense.id,
              userId: payer.userId,
              amountMinor: payer.amountMinor,
            ),
        ],
        splits: <ExpenseSplitsCompanion>[
          for (final split in expense.splits)
            ExpenseSplitsCompanion.insert(
              expenseId: expense.id,
              userId: split.userId,
              amountMinor: split.amountMinor,
              inputValue: Value(split.inputValue),
            ),
        ],
      );
      return;
    }
    await (_db.update(
      _db.expenses,
    )..where((row) => row.id.equals(expense.id))).write(
      ExpensesCompanion(
        serverVersion: Value(expense.version),
        updatedAt: Value(expense.updatedAt.toUtc()),
      ),
    );
  }

  Future<void> _applySettlement(
    api.Settlement settlement, {
    required bool replaceFields,
  }) async {
    if (replaceFields) {
      await _db.settlementsDao.upsertSettlement(
        SettlementsCompanion.insert(
          id: settlement.id,
          groupId: settlement.groupId,
          fromUserId: settlement.fromUserId,
          toUserId: settlement.toUserId,
          amountMinor: settlement.amountMinor,
          currency: settlement.currency,
          settlementDate: settlement.settlementDate,
          note: Value(settlement.note),
          createdBy: settlement.createdBy,
          serverVersion: settlement.version,
          updatedAt: settlement.updatedAt.toUtc(),
          deleted: const Value(false),
        ),
      );
      return;
    }
    await (_db.update(
      _db.settlements,
    )..where((row) => row.id.equals(settlement.id))).write(
      SettlementsCompanion(
        serverVersion: Value(settlement.version),
        updatedAt: Value(settlement.updatedAt.toUtc()),
      ),
    );
  }

  Future<void> _applyComment(
    api.Comment comment, {
    required bool replaceFields,
  }) async {
    if (replaceFields) {
      await _db.commentsDao.upsertComment(
        CommentsCompanion.insert(
          id: comment.id,
          groupId: comment.groupId,
          expenseId: comment.expenseId,
          authorId: comment.authorId,
          body: comment.body,
          serverVersion: comment.version,
          createdAt: comment.createdAt.toUtc(),
          updatedAt: comment.updatedAt.toUtc(),
          deleted: const Value(false),
        ),
      );
      return;
    }
    await (_db.update(
      _db.comments,
    )..where((row) => row.id.equals(comment.id))).write(
      CommentsCompanion(
        serverVersion: Value(comment.version),
        updatedAt: Value(comment.updatedAt.toUtc()),
      ),
    );
  }

  Future<void> _applyDeleted(OutboxEntry row, api.DeletedEntity deleted) async {
    final kind = row.scopeKey.split(':').first;
    final now = _now();
    switch (kind) {
      case 'group':
        await (_db.update(
          _db.groups,
        )..where((table) => table.id.equals(deleted.id))).write(
          GroupsCompanion(
            deleted: const Value(true),
            serverVersion: Value(deleted.version),
            updatedAt: Value(now),
          ),
        );
        return;
      case 'expense':
        await (_db.update(
          _db.expenses,
        )..where((table) => table.id.equals(deleted.id))).write(
          ExpensesCompanion(
            deleted: const Value(true),
            serverVersion: Value(deleted.version),
            updatedAt: Value(now),
          ),
        );
        return;
      case 'settlement':
        await (_db.update(
          _db.settlements,
        )..where((table) => table.id.equals(deleted.id))).write(
          SettlementsCompanion(
            deleted: const Value(true),
            serverVersion: Value(deleted.version),
            updatedAt: Value(now),
          ),
        );
        return;
      case 'comment':
        await (_db.update(
          _db.comments,
        )..where((table) => table.id.equals(deleted.id))).write(
          CommentsCompanion(
            deleted: const Value(true),
            serverVersion: Value(deleted.version),
            updatedAt: Value(now),
          ),
        );
        return;
      case 'group_member_remove':
        final groupId = _scopeGroupId(row);
        final existing = await _db.groupMembersDao.getMember(
          groupId,
          row.entityId,
        );
        if (existing != null) {
          await _db.groupMembersDao.upsertMember(
            GroupMembersCompanion.insert(
              groupId: existing.groupId,
              userId: existing.userId,
              role: existing.role,
              muted: Value(existing.muted),
              joinedAt: existing.joinedAt,
              leftAt: Value(existing.leftAt ?? now),
              serverVersion: deleted.version,
              updatedAt: now,
            ),
          );
        }
        return;
      default:
        throw StateError('Unsupported delete scope ${row.scopeKey}');
    }
  }
}
