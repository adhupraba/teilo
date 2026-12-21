import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:teilo/core/api/models/models.dart'
    show
        CreateCommentRequest,
        CreateExpenseRequest,
        CreateGroupRequest,
        CreateSettlementRequest,
        ExpensePayerInput,
        ExpenseSplitInput,
        UpdateCommentRequest,
        UpdateExpenseRequest,
        UpdateGroupRequest,
        UpdateMeRequest,
        UpdateSettlementRequest;
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/sync/group_snapshot_refresher.dart';
import 'package:teilo/core/sync/outbox.dart';
import 'package:teilo/core/sync/sync_policy.dart';
import 'package:teilo/core/time/clock.dart';
import 'package:teilo/core/time/system_clock.dart';

/// Local-first writer that commits optimistic entity rows and one coalesced
/// outbox mutation in a single Drift transaction before kicking sync.
class MutationWriter {
  /// Creates a mutation writer for the signed-in `userId`.
  new({
    required this._db,
    required this._userId,
    required this._kickSync,
    TeiloClock? clock,
  }) : _clock = clock ?? const SystemClock();

  final AppDatabase _db;
  final String _userId;
  final void Function() _kickSync;
  final TeiloClock _clock;

  DateTime _now() => _clock.now().toUtc();

  /// Locally updates the caller's profile and queues a profile update.
  Future<void> upsertProfile(UpdateMeRequest req) async {
    final wrote = await _db.transaction(() async {
      await _recordOutbox(
        scopeKey: OutboxScopeKeys.profile(_userId),
        entityType: OutboxEntityTypes.profile,
        entityId: _userId,
        op: OutboxOp.update,
        payload: _encode(req.toJson()),
        baseVersion: req.baseVersion,
      );
      final existing = await _db.profilesDao.getProfile(_userId);
      await _db.profilesDao.upsertProfile(
        ProfilesCompanion.insert(
          id: _userId,
          email: existing?.email ?? '',
          displayName: req.displayName,
          avatarColor: req.avatarColor,
          locale: req.locale,
          notificationPrefs: _encode(req.notificationPrefs.toJson()),
          serverVersion: existing?.serverVersion ?? req.baseVersion,
          updatedAt: _now(),
          deleted: const Value(false),
        ),
      );
      return true;
    });
    if (wrote) {
      _kickSync();
    }
  }

  /// Locally creates a group version 1 with an owner membership version 1 and
  /// queues a group create.
  Future<void> createGroup(CreateGroupRequest req) async {
    final wrote = await _db.transaction(() async {
      await _recordOutbox(
        scopeKey: OutboxScopeKeys.group(req.id),
        entityType: OutboxEntityTypes.group,
        entityId: req.id,
        groupId: req.id,
        op: OutboxOp.create,
        payload: _encode(req.toJson()),
      );
      final now = _now();
      await _db.groupsDao.upsertGroup(
        GroupsCompanion.insert(
          id: req.id,
          name: req.name,
          currency: req.currency,
          icon: req.icon,
          color: req.color,
          simplifyDebts: Value(req.simplifyDebts),
          createdBy: _userId,
          serverVersion: 1,
          updatedAt: now,
          deleted: const Value(false),
        ),
      );
      await _db.groupMembersDao.upsertMember(
        GroupMembersCompanion.insert(
          groupId: req.id,
          userId: _userId,
          role: 'owner',
          muted: const Value(false),
          joinedAt: now,
          leftAt: const Value(null),
          serverVersion: 1,
          updatedAt: now,
        ),
      );
      return true;
    });
    if (wrote) {
      _kickSync();
    }
  }

  /// Locally updates group settings and queues a group update.
  Future<void> updateGroup(String groupId, UpdateGroupRequest req) async {
    final wrote = await _db.transaction(() async {
      await _recordOutbox(
        scopeKey: OutboxScopeKeys.group(groupId),
        entityType: OutboxEntityTypes.group,
        entityId: groupId,
        groupId: groupId,
        op: OutboxOp.update,
        payload: _encode(req.toJson()),
        baseVersion: req.baseVersion,
      );
      final existing = await _findGroupRow(groupId);
      await _db.groupsDao.upsertGroup(
        GroupsCompanion.insert(
          id: groupId,
          name: req.name,
          currency: req.currency,
          icon: req.icon,
          color: req.color,
          simplifyDebts: Value(req.simplifyDebts),
          createdBy: existing?.createdBy ?? _userId,
          serverVersion: existing?.serverVersion ?? req.baseVersion,
          updatedAt: _now(),
          deleted: Value(existing?.deleted ?? false),
        ),
      );
      return true;
    });
    if (wrote) {
      _kickSync();
    }
  }

  /// Soft-deletes a group locally (or removes an unsent local create) and
  /// queues a group delete.
  Future<void> deleteGroup(String groupId, int baseVersion) async {
    final wrote = await _db.transaction(() async {
      final existing = await _findGroupRow(groupId);
      if (existing == null) {
        throw StateError('Unknown group $groupId');
      }
      final action = await _recordOutbox(
        scopeKey: OutboxScopeKeys.group(groupId),
        entityType: OutboxEntityTypes.group,
        entityId: groupId,
        groupId: groupId,
        op: OutboxOp.delete,
        baseVersion: baseVersion,
      );
      if (action.kind == OutboxCoalesceKind.remove) {
        await _db.outboxDao.deleteByGroupId(groupId);
        await _hardDeleteGroup(groupId);
        return false;
      }
      await _db.groupsDao.softDeleteGroup(
        groupId,
        serverVersion: existing.serverVersion,
        updatedAt: _now(),
      );
      await _db.localInvitesDao.deleteForGroup(groupId);
      return true;
    });
    if (wrote) {
      _kickSync();
    }
  }

  /// Adds an active membership locally and queues a group member add command.
  Future<void> addMember(String groupId, String userId) async {
    final wrote = await _db.transaction(() async {
      await _recordOutbox(
        scopeKey: OutboxScopeKeys.groupMemberAdd(groupId, userId),
        entityType: OutboxEntityTypes.groupMember,
        entityId: userId,
        groupId: groupId,
        op: OutboxOp.create,
        payload: _encode(<String, dynamic>{'user_id': userId}),
      );
      final existing = await _db.groupMembersDao.getMember(groupId, userId);
      final now = _now();
      final reactivating = existing != null && existing.leftAt != null;
      await _db.groupMembersDao.upsertMember(
        GroupMembersCompanion.insert(
          groupId: groupId,
          userId: userId,
          role: existing == null || reactivating ? 'member' : existing.role,
          muted: Value(existing != null && !reactivating && existing.muted),
          joinedAt: existing?.joinedAt ?? now,
          leftAt: const Value(null),
          serverVersion: existing?.serverVersion ?? 1,
          updatedAt: now,
        ),
      );
      return true;
    });
    if (wrote) {
      _kickSync();
    }
  }

  /// Sets the caller's own mute flag locally and queues a mute command.
  Future<void> setMuted(String groupId, bool muted) async {
    final wrote = await _db.transaction(() async {
      await _recordOutbox(
        scopeKey: OutboxScopeKeys.groupMemberMute(groupId, _userId),
        entityType: OutboxEntityTypes.groupMember,
        entityId: _userId,
        groupId: groupId,
        op: OutboxOp.update,
        payload: _encode(<String, dynamic>{'muted': muted}),
      );
      final existing = await _db.groupMembersDao.getMember(groupId, _userId);
      final now = _now();
      await _db.groupMembersDao.upsertMember(
        GroupMembersCompanion.insert(
          groupId: groupId,
          userId: _userId,
          role: existing?.role ?? 'member',
          muted: Value(muted),
          joinedAt: existing?.joinedAt ?? now,
          leftAt: Value(existing?.leftAt),
          serverVersion: existing?.serverVersion ?? 1,
          updatedAt: now,
        ),
      );
      return true;
    });
    if (wrote) {
      _kickSync();
    }
  }

  /// Marks the caller's own membership left locally and queues a remove
  /// command for the caller.
  Future<void> leaveGroup(String groupId) => _removeMember(groupId, _userId);

  /// Marks [userId]'s membership left locally and queues a remove command.
  Future<void> removeMember(String groupId, String userId) {
    return _removeMember(groupId, userId);
  }

  Future<void> _removeMember(String groupId, String userId) async {
    final wrote = await _db.transaction(() async {
      await _recordOutbox(
        scopeKey: OutboxScopeKeys.groupMemberRemove(groupId, userId),
        entityType: OutboxEntityTypes.groupMember,
        entityId: userId,
        groupId: groupId,
        op: OutboxOp.delete,
      );
      final existing = await _db.groupMembersDao.getMember(groupId, userId);
      if (existing != null) {
        final now = _now();
        await _db.groupMembersDao.markLeft(
          groupId,
          userId,
          leftAt: now,
          updatedAt: now,
        );
      }
      if (userId == _userId) {
        await removeResyncGroupId(_db, groupId);
        await _db.localInvitesDao.deleteForGroup(groupId);
      }
      return true;
    });
    if (wrote) {
      _kickSync();
    }
  }

  /// Creates an expense locally with its payers and splits and queues a create.
  Future<void> createExpense(CreateExpenseRequest req) async {
    final wrote = await _db.transaction(() async {
      await _recordOutbox(
        scopeKey: OutboxScopeKeys.expense(req.groupId, req.id),
        entityType: OutboxEntityTypes.expense,
        entityId: req.id,
        groupId: req.groupId,
        op: OutboxOp.create,
        payload: _encode(req.toJson()),
      );
      await _upsertExpenseLocal(
        id: req.id,
        groupId: req.groupId,
        description: req.description,
        amountMinor: req.amountMinor,
        category: req.category,
        expenseDate: req.expenseDate,
        splitMode: req.splitMode,
        notes: req.notes,
        payers: req.payers,
        splits: req.splits,
        existing: await _findExpenseRow(req.id),
        isCreate: true,
        baseVersion: 1,
      );
      return true;
    });
    if (wrote) {
      _kickSync();
    }
  }

  /// Updates an expense locally and queues a version-gated update.
  Future<void> updateExpense(String id, UpdateExpenseRequest req) async {
    final wrote = await _db.transaction(() async {
      await _recordOutbox(
        scopeKey: OutboxScopeKeys.expense(req.groupId, id),
        entityType: OutboxEntityTypes.expense,
        entityId: id,
        groupId: req.groupId,
        op: OutboxOp.update,
        payload: _encode(req.toJson()),
        baseVersion: req.baseVersion,
      );
      await _upsertExpenseLocal(
        id: id,
        groupId: req.groupId,
        description: req.description,
        amountMinor: req.amountMinor,
        category: req.category,
        expenseDate: req.expenseDate,
        splitMode: req.splitMode,
        notes: req.notes,
        payers: req.payers,
        splits: req.splits,
        existing: await _findExpenseRow(id),
        isCreate: false,
        baseVersion: req.baseVersion,
      );
      return true;
    });
    if (wrote) {
      _kickSync();
    }
  }

  Future<void> _upsertExpenseLocal({
    required String id,
    required String groupId,
    required String description,
    required int amountMinor,
    required String category,
    required String expenseDate,
    required String splitMode,
    required String? notes,
    required List<ExpensePayerInput> payers,
    required List<ExpenseSplitInput> splits,
    required Expense? existing,
    required bool isCreate,
    required int baseVersion,
  }) async {
    final currency = await _requireGroupCurrency(groupId);
    await _db.expensesDao.upsertExpenseWithParts(
      id,
      ExpensesCompanion.insert(
        id: id,
        groupId: groupId,
        description: description,
        amountMinor: amountMinor,
        currency: currency,
        category: category,
        expenseDate: expenseDate,
        notes: Value(notes),
        splitMode: splitMode,
        createdBy: existing?.createdBy ?? _userId,
        serverVersion: isCreate ? 1 : (existing?.serverVersion ?? baseVersion),
        updatedAt: _now(),
        deleted: Value(existing?.deleted ?? false),
      ),
      payers: <ExpensePayersCompanion>[
        for (final payer in payers)
          ExpensePayersCompanion.insert(
            expenseId: id,
            userId: payer.userId,
            amountMinor: payer.amountMinor,
          ),
      ],
      splits: <ExpenseSplitsCompanion>[
        for (final split in splits)
          ExpenseSplitsCompanion.insert(
            expenseId: id,
            userId: split.userId,
            amountMinor: split.amountMinor,
            inputValue: Value(split.inputValue),
          ),
      ],
    );
  }

  /// Soft-deletes an expense locally (or removes an unsent create) and queues
  /// a delete.
  Future<void> deleteExpense(String id, int baseVersion) async {
    final wrote = await _db.transaction(() async {
      final existing = await _findExpenseRow(id);
      if (existing == null) {
        throw StateError('Unknown expense $id');
      }
      final action = await _recordOutbox(
        scopeKey: OutboxScopeKeys.expense(existing.groupId, id),
        entityType: OutboxEntityTypes.expense,
        entityId: id,
        groupId: existing.groupId,
        op: OutboxOp.delete,
        baseVersion: baseVersion,
      );
      if (action.kind == OutboxCoalesceKind.remove) {
        await _hardDeleteExpense(id, groupId: existing.groupId);
        return false;
      }
      await _db.expensesDao.softDeleteExpense(
        id,
        serverVersion: existing.serverVersion,
        updatedAt: _now(),
      );
      return true;
    });
    if (wrote) {
      _kickSync();
    }
  }

  /// Creates a settlement locally and queues a create.
  Future<void> createSettlement(CreateSettlementRequest req) async {
    final wrote = await _db.transaction(() async {
      await _createSettlementInTx(req);
      return true;
    });
    if (wrote) {
      _kickSync();
    }
  }

  /// Creates all settlements and their outbox rows in one transaction.
  Future<void> createSettlements(List<CreateSettlementRequest> reqs) async {
    if (reqs.isEmpty) {
      return;
    }
    final wrote = await _db.transaction(() async {
      for (final req in reqs) {
        await _createSettlementInTx(req);
      }
      return true;
    });
    if (wrote) {
      _kickSync();
    }
  }

  Future<void> _createSettlementInTx(CreateSettlementRequest req) async {
    await _recordOutbox(
      scopeKey: OutboxScopeKeys.settlement(req.groupId, req.id),
      entityType: OutboxEntityTypes.settlement,
      entityId: req.id,
      groupId: req.groupId,
      op: OutboxOp.create,
      payload: _encode(req.toJson()),
    );
    final currency = await _requireGroupCurrency(req.groupId);
    final now = _now();
    await _db.settlementsDao.upsertSettlement(
      SettlementsCompanion.insert(
        id: req.id,
        groupId: req.groupId,
        fromUserId: req.fromUserId,
        toUserId: req.toUserId,
        amountMinor: req.amountMinor,
        currency: currency,
        settlementDate: req.settlementDate,
        note: Value(req.note),
        createdBy: _userId,
        serverVersion: 1,
        updatedAt: now,
        deleted: const Value(false),
      ),
    );
  }

  /// Updates a settlement locally and queues a version-gated update.
  Future<void> updateSettlement(String id, UpdateSettlementRequest req) async {
    final wrote = await _db.transaction(() async {
      await _recordOutbox(
        scopeKey: OutboxScopeKeys.settlement(req.groupId, id),
        entityType: OutboxEntityTypes.settlement,
        entityId: id,
        groupId: req.groupId,
        op: OutboxOp.update,
        payload: _encode(req.toJson()),
        baseVersion: req.baseVersion,
      );
      final existing = await _findSettlementRow(id);
      final currency = await _requireGroupCurrency(req.groupId);
      await _db.settlementsDao.upsertSettlement(
        SettlementsCompanion.insert(
          id: id,
          groupId: req.groupId,
          fromUserId: req.fromUserId,
          toUserId: req.toUserId,
          amountMinor: req.amountMinor,
          currency: currency,
          settlementDate: req.settlementDate,
          note: Value(req.note),
          createdBy: existing?.createdBy ?? _userId,
          serverVersion: existing?.serverVersion ?? req.baseVersion,
          updatedAt: _now(),
          deleted: Value(existing?.deleted ?? false),
        ),
      );
      return true;
    });
    if (wrote) {
      _kickSync();
    }
  }

  /// Soft-deletes a settlement locally (or removes an unsent create) and
  /// queues a delete.
  Future<void> deleteSettlement(String id, int baseVersion) async {
    final wrote = await _db.transaction(() async {
      final existing = await _findSettlementRow(id);
      if (existing == null) {
        throw StateError('Unknown settlement $id');
      }
      final action = await _recordOutbox(
        scopeKey: OutboxScopeKeys.settlement(existing.groupId, id),
        entityType: OutboxEntityTypes.settlement,
        entityId: id,
        groupId: existing.groupId,
        op: OutboxOp.delete,
        baseVersion: baseVersion,
      );
      if (action.kind == OutboxCoalesceKind.remove) {
        await (_db.delete(
          _db.settlements,
        )..where((row) => row.id.equals(id))).go();
        return false;
      }
      await _db.settlementsDao.softDeleteSettlement(
        id,
        serverVersion: existing.serverVersion,
        updatedAt: _now(),
      );
      return true;
    });
    if (wrote) {
      _kickSync();
    }
  }

  /// Creates a comment on [expenseId] locally and queues a create.
  Future<void> createComment(String expenseId, CreateCommentRequest req) async {
    final wrote = await _db.transaction(() async {
      final expense = await _findExpenseRow(expenseId);
      if (expense == null) {
        throw StateError('Unknown expense $expenseId');
      }
      await _recordOutbox(
        scopeKey: OutboxScopeKeys.comment(expense.groupId, req.id),
        entityType: OutboxEntityTypes.comment,
        entityId: req.id,
        groupId: expense.groupId,
        op: OutboxOp.create,
        payload: _encode(req.toJson()),
      );
      final now = _now();
      await _db.commentsDao.upsertComment(
        CommentsCompanion.insert(
          id: req.id,
          groupId: expense.groupId,
          expenseId: expenseId,
          authorId: _userId,
          body: req.body,
          serverVersion: 1,
          createdAt: now,
          updatedAt: now,
          deleted: const Value(false),
        ),
      );
      return true;
    });
    if (wrote) {
      _kickSync();
    }
  }

  /// Updates a comment body locally and queues a version-gated update.
  Future<void> updateComment(String id, UpdateCommentRequest req) async {
    final wrote = await _db.transaction(() async {
      final existing = await _findCommentRow(id);
      if (existing == null) {
        throw StateError('Unknown comment $id');
      }
      await _recordOutbox(
        scopeKey: OutboxScopeKeys.comment(existing.groupId, id),
        entityType: OutboxEntityTypes.comment,
        entityId: id,
        groupId: existing.groupId,
        op: OutboxOp.update,
        payload: _encode(req.toJson()),
        baseVersion: req.baseVersion,
      );
      await _db.commentsDao.upsertComment(
        CommentsCompanion.insert(
          id: id,
          groupId: existing.groupId,
          expenseId: existing.expenseId,
          authorId: existing.authorId,
          body: req.body,
          serverVersion: existing.serverVersion,
          createdAt: existing.createdAt,
          updatedAt: _now(),
          deleted: Value(existing.deleted),
        ),
      );
      return true;
    });
    if (wrote) {
      _kickSync();
    }
  }

  /// Soft-deletes a comment locally (or removes an unsent create) and queues a
  /// delete.
  Future<void> deleteComment(String id, int baseVersion) async {
    final wrote = await _db.transaction(() async {
      final existing = await _findCommentRow(id);
      if (existing == null) {
        throw StateError('Unknown comment $id');
      }
      final action = await _recordOutbox(
        scopeKey: OutboxScopeKeys.comment(existing.groupId, id),
        entityType: OutboxEntityTypes.comment,
        entityId: id,
        groupId: existing.groupId,
        op: OutboxOp.delete,
        baseVersion: baseVersion,
      );
      if (action.kind == OutboxCoalesceKind.remove) {
        await (_db.delete(
          _db.comments,
        )..where((row) => row.id.equals(id))).go();
        return false;
      }
      await _db.commentsDao.softDeleteComment(
        id,
        serverVersion: existing.serverVersion,
        updatedAt: _now(),
      );
      return true;
    });
    if (wrote) {
      _kickSync();
    }
  }

  Future<OutboxCoalesceAction> _recordOutbox({
    required String scopeKey,
    required String entityType,
    required String entityId,
    required OutboxOp op,
    String? groupId,
    String? payload,
    int? baseVersion,
  }) async {
    final existingRow = await _db.outboxDao.get(scopeKey);
    final action = coalesceOutbox(
      existing: existingRow?.toOutboxEntry(),
      incoming: OutboxMutation(
        scopeKey: scopeKey,
        entityType: entityType,
        entityId: entityId,
        groupId: groupId,
        op: op,
        payload: payload,
        baseVersion: baseVersion,
      ),
      localSeq: await _nextLocalSeq(),
      freshOpId: generateOutboxOpId(),
    );
    switch (action.kind) {
      case OutboxCoalesceKind.insert:
        final entry = action.entry!;
        await _db
            .into(_db.outbox)
            .insert(
              OutboxCompanion.insert(
                scopeKey: entry.scopeKey,
                entityType: entry.entityType,
                entityId: entry.entityId,
                groupId: Value(entry.groupId),
                op: entry.op.value,
                payload: Value(entry.payload),
                baseVersion: Value(entry.baseVersion),
                opId: entry.opId,
                localSeq: entry.localSeq,
              ),
            );
      case OutboxCoalesceKind.update:
        final entry = action.entry!;
        await (_db.update(
          _db.outbox,
        )..where((row) => row.scopeKey.equals(scopeKey))).write(
          OutboxCompanion(
            entityType: Value(entry.entityType),
            entityId: Value(entry.entityId),
            groupId: Value(entry.groupId),
            op: Value(entry.op.value),
            payload: Value(entry.payload),
            baseVersion: Value(entry.baseVersion),
            opId: Value(entry.opId),
            localSeq: Value(entry.localSeq),
          ),
        );
      case OutboxCoalesceKind.remove:
        await _db.outboxDao.deleteByScopeKey(scopeKey);
    }
    return action;
  }

  Future<int> _nextLocalSeq() async {
    final raw = await _db.localMetaDao.get(LocalMetaKeys.outboxLocalSeq);
    final current = int.tryParse(raw ?? '') ?? 0;
    final next = current + 1;
    await _db.localMetaDao.set(LocalMetaKeys.outboxLocalSeq, '$next');
    return next;
  }

  String _encode(Map<String, dynamic> json) => jsonEncode(json);

  Future<Group?> _findGroupRow(String id) {
    final query = _db.select(_db.groups)..where((row) => row.id.equals(id));
    return query.getSingleOrNull();
  }

  Future<Expense?> _findExpenseRow(String id) {
    final query = _db.select(_db.expenses)..where((row) => row.id.equals(id));
    return query.getSingleOrNull();
  }

  Future<Settlement?> _findSettlementRow(String id) {
    final query = _db.select(_db.settlements)
      ..where((row) => row.id.equals(id));
    return query.getSingleOrNull();
  }

  Future<Comment?> _findCommentRow(String id) {
    final query = _db.select(_db.comments)..where((row) => row.id.equals(id));
    return query.getSingleOrNull();
  }

  Future<String> _requireGroupCurrency(String groupId) async {
    final group = await _findGroupRow(groupId);
    if (group == null) {
      throw StateError('Unknown group $groupId');
    }
    return group.currency;
  }

  Future<void> _hardDeleteGroup(String groupId) async {
    final expenseIds = await (_db.select(
      _db.expenses,
    )..where((row) => row.groupId.equals(groupId))).map((row) => row.id).get();
    if (expenseIds.isNotEmpty) {
      await (_db.delete(
        _db.expensePayers,
      )..where((row) => row.expenseId.isIn(expenseIds))).go();
      await (_db.delete(
        _db.expenseSplits,
      )..where((row) => row.expenseId.isIn(expenseIds))).go();
    }
    await _db.localInvitesDao.deleteForGroup(groupId);
    await (_db.delete(
      _db.activities,
    )..where((row) => row.groupId.equals(groupId))).go();
    await (_db.delete(
      _db.comments,
    )..where((row) => row.groupId.equals(groupId))).go();
    await (_db.delete(
      _db.settlements,
    )..where((row) => row.groupId.equals(groupId))).go();
    await (_db.delete(
      _db.expenses,
    )..where((row) => row.groupId.equals(groupId))).go();
    await (_db.delete(
      _db.groupMembers,
    )..where((row) => row.groupId.equals(groupId))).go();
    await (_db.delete(_db.groups)..where((row) => row.id.equals(groupId))).go();
  }

  Future<void> _hardDeleteExpense(String id, {required String groupId}) async {
    final commentIds = await (_db.select(
      _db.comments,
    )..where((row) => row.expenseId.equals(id))).map((row) => row.id).get();
    for (final commentId in commentIds) {
      await _db.outboxDao.deleteByScopeKey(
        OutboxScopeKeys.comment(groupId, commentId),
      );
    }
    await (_db.delete(
      _db.comments,
    )..where((row) => row.expenseId.equals(id))).go();
    await (_db.delete(
      _db.expensePayers,
    )..where((row) => row.expenseId.equals(id))).go();
    await (_db.delete(
      _db.expenseSplits,
    )..where((row) => row.expenseId.equals(id))).go();
    await (_db.delete(_db.expenses)..where((row) => row.id.equals(id))).go();
  }
}
