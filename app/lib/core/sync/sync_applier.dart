import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:teilo/core/api/api.dart' as api;
import 'package:teilo/core/database/app_database.dart';

const List<String> _preservedLocalMetaKeys = <String>[
  LocalMetaKeys.serverUrl,
  LocalMetaKeys.installationId,
  LocalMetaKeys.cachedConfigServerUrl,
  LocalMetaKeys.pushPromptRequested,
];

/// Snapshot of pending outbox rows used to keep optimistic local state safe.
class PendingOutboxSnapshot {
  new _({
    required this.rows,
    required this._profiles,
    required this._groups,
    required this._expenses,
    required this._settlements,
    required this._comments,
    required this._membersByGroup,
  });

  /// Builds a pending snapshot from raw outbox [rows].
  factory fromRows(List<OutboxData> rows) {
    final profiles = <String>{};
    final groups = <String>{};
    final expenses = <String>{};
    final settlements = <String>{};
    final comments = <String>{};
    final membersByGroup = <String, Set<String>>{};
    for (final row in rows) {
      final groupId = rowGroupId(row);
      switch (row.entityType) {
        case 'profile':
          profiles.add(row.entityId);
        case 'group':
          groups.add(row.entityId);
        case 'group_member':
          if (groupId != null) {
            membersByGroup
                .putIfAbsent(groupId, () => <String>{})
                .add(row.entityId);
          }
        case 'expense':
          expenses.add(row.entityId);
        case 'settlement':
          settlements.add(row.entityId);
        case 'comment':
          comments.add(row.entityId);
      }
    }
    return PendingOutboxSnapshot._(
      rows: rows,
      profiles: profiles,
      groups: groups,
      expenses: expenses,
      settlements: settlements,
      comments: comments,
      membersByGroup: membersByGroup,
    );
  }

  /// Raw pending outbox rows.
  final List<OutboxData> rows;

  final Set<String> _profiles;
  final Set<String> _groups;
  final Set<String> _expenses;
  final Set<String> _settlements;
  final Set<String> _comments;
  final Map<String, Set<String>> _membersByGroup;

  /// Resolves the owning group id for an outbox row when present.
  static String? rowGroupId(OutboxData row) {
    final explicit = row.groupId;
    if (explicit != null && explicit.isNotEmpty) {
      return explicit;
    }
    final parts = row.scopeKey.split(':');
    if (parts.length >= 2 && parts[1].isNotEmpty) {
      final kind = parts.first;
      if (kind == 'group' ||
          kind == 'expense' ||
          kind == 'settlement' ||
          kind == 'comment' ||
          kind.startsWith('group_member_')) {
        return parts[1];
      }
    }
    return null;
  }

  /// Whether a profile row is pending.
  bool isProfilePending(String id) => _profiles.contains(id);

  /// Whether a group row is pending.
  bool isGroupPending(String id) => _groups.contains(id);

  /// Whether a membership row is pending.
  bool isGroupMemberPending(String groupId, String userId) {
    return _membersByGroup[groupId]?.contains(userId) ?? false;
  }

  /// Whether an expense row is pending.
  bool isExpensePending(String id) => _expenses.contains(id);

  /// Whether a settlement row is pending.
  bool isSettlementPending(String id) => _settlements.contains(id);

  /// Whether a comment row is pending.
  bool isCommentPending(String id) => _comments.contains(id);

  /// Whether any pending row belongs to [groupId].
  bool hasPendingInGroup(String groupId) {
    return rows.any((row) => rowGroupId(row) == groupId);
  }

  /// Returns the first pending row belonging to [groupId], if any.
  OutboxData? firstPendingInGroup(String groupId) {
    for (final row in rows) {
      if (rowGroupId(row) == groupId) {
        return row;
      }
    }
    return null;
  }
}

/// Builds the local companion for the caller's own profile.
ProfilesCompanion profileCompanionFor(api.Profile profile) {
  return ProfilesCompanion.insert(
    id: profile.id,
    email: profile.email,
    displayName: profile.displayName,
    avatarColor: profile.avatarColor,
    locale: profile.locale,
    notificationPrefs: jsonEncode(profile.notificationPrefs.toJson()),
    serverVersion: profile.version,
    updatedAt: profile.updatedAt.toUtc(),
    deleted: const Value(false),
  );
}

/// Builds a public-profile companion preserving [email] and [prefs].
ProfilesCompanion publicProfileCompanionFor(
  api.PublicProfile profile, {
  required String email,
  required String prefs,
}) {
  return ProfilesCompanion.insert(
    id: profile.id,
    email: email,
    displayName: profile.displayName,
    avatarColor: profile.avatarColor,
    locale: profile.locale,
    notificationPrefs: prefs,
    serverVersion: profile.version,
    updatedAt: profile.updatedAt.toUtc(),
    deleted: const Value(false),
  );
}

/// Builds a group companion for a [api.Group] DTO.
GroupsCompanion groupCompanionFor(api.Group group, {bool deleted = false}) {
  return GroupsCompanion.insert(
    id: group.id,
    name: group.name,
    currency: group.currency,
    icon: group.icon,
    color: group.color,
    simplifyDebts: Value(group.simplifyDebts),
    createdBy: group.createdBy,
    serverVersion: group.version,
    updatedAt: group.updatedAt.toUtc(),
    deleted: Value(deleted),
  );
}

/// Builds a group companion for a [api.GroupWithMemberships] DTO.
GroupsCompanion groupCompanionForMemberships(
  api.GroupWithMemberships group, {
  bool deleted = false,
}) {
  return GroupsCompanion.insert(
    id: group.id,
    name: group.name,
    currency: group.currency,
    icon: group.icon,
    color: group.color,
    simplifyDebts: Value(group.simplifyDebts),
    createdBy: group.createdBy,
    serverVersion: group.version,
    updatedAt: group.updatedAt.toUtc(),
    deleted: Value(deleted),
  );
}

/// Builds a membership companion for a [api.GroupMember] DTO.
GroupMembersCompanion memberCompanionFor(api.GroupMember member) {
  return GroupMembersCompanion.insert(
    groupId: member.groupId,
    userId: member.userId,
    role: member.role,
    muted: Value(member.muted),
    joinedAt: member.joinedAt.toUtc(),
    leftAt: Value(member.leftAt?.toUtc()),
    serverVersion: member.version,
    updatedAt: member.updatedAt.toUtc(),
  );
}

/// Builds an expense companion for a [api.Expense] DTO.
ExpensesCompanion expenseCompanionFor(
  api.Expense expense, {
  bool deleted = false,
}) {
  return ExpensesCompanion.insert(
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
    deleted: Value(deleted),
  );
}

/// Builds a settlement companion for a [api.Settlement] DTO.
SettlementsCompanion settlementCompanionFor(
  api.Settlement settlement, {
  bool deleted = false,
}) {
  return SettlementsCompanion.insert(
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
    deleted: Value(deleted),
  );
}

/// Builds a comment companion for a [api.Comment] DTO.
CommentsCompanion commentCompanionFor(
  api.Comment comment, {
  bool deleted = false,
}) {
  return CommentsCompanion.insert(
    id: comment.id,
    groupId: comment.groupId,
    expenseId: comment.expenseId,
    authorId: comment.authorId,
    body: comment.body,
    serverVersion: comment.version,
    createdAt: comment.createdAt.toUtc(),
    updatedAt: comment.updatedAt.toUtc(),
    deleted: Value(deleted),
  );
}

/// Builds an activity companion for a [api.Activity] DTO.
ActivitiesCompanion activityCompanionFor(api.Activity activity) {
  return ActivitiesCompanion.insert(
    id: activity.id,
    groupId: activity.groupId,
    type: activity.type,
    actorId: activity.actorId,
    expenseId: Value(activity.expenseId),
    settlementId: Value(activity.settlementId),
    commentId: Value(activity.commentId),
    payload: jsonEncode(activity.payload),
    createdAt: activity.createdAt.toUtc(),
  );
}

/// Upserts an expense and replaces its payers and splits.
Future<void> upsertExpenseWithParts(AppDatabase db, api.Expense expense) {
  return db.expensesDao.upsertExpenseWithParts(
    expense.id,
    expenseCompanionFor(expense),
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
}

/// Deletes all synced entity rows, the outbox and non-preserved sync metadata.
///
/// Device metadata and `cached_config` remain untouched. Callers run this
/// inside a Drift transaction.
Future<void> wipeSyncedEntities(AppDatabase db) async {
  await db.delete(db.outbox).go();
  await db.delete(db.activities).go();
  await db.delete(db.comments).go();
  await db.delete(db.settlements).go();
  await db.delete(db.expenseSplits).go();
  await db.delete(db.expensePayers).go();
  await db.delete(db.expenses).go();
  await db.delete(db.groupMembers).go();
  await db.delete(db.groups).go();
  await db.delete(db.profiles).go();
  await (db.delete(
    db.localMeta,
  )..where((row) => row.key.isNotIn(_preservedLocalMetaKeys))).go();
}

/// Replaces synced local state with [response] inside the current transaction.
Future<void> applyBootstrapRows(
  AppDatabase db,
  api.BootstrapResponse response, {
  required String userId,
}) async {
  await wipeSyncedEntities(db);

  for (final profile in response.profiles) {
    if (profile.id == response.me.id) {
      continue;
    }
    await db.profilesDao.upsertProfile(
      publicProfileCompanionFor(profile, email: '', prefs: '{}'),
    );
  }
  await db.profilesDao.upsertProfile(profileCompanionFor(response.me));

  for (final group in response.groups) {
    await db.groupsDao.upsertGroup(groupCompanionForMemberships(group));
    for (final member in group.memberships) {
      await db.groupMembersDao.upsertMember(memberCompanionFor(member));
    }
  }
  for (final expense in response.expenses) {
    await upsertExpenseWithParts(db, expense);
  }
  for (final settlement in response.settlements) {
    await db.settlementsDao.upsertSettlement(
      settlementCompanionFor(settlement),
    );
  }
  for (final comment in response.comments) {
    await db.commentsDao.upsertComment(commentCompanionFor(comment));
  }
  for (final activity in response.activity) {
    await db.activitiesDao.upsertActivity(activityCompanionFor(activity));
  }

  await db.localMetaDao.set(LocalMetaKeys.cursor, '${response.cursor}');
  await db.localMetaDao.set(LocalMetaKeys.userId, userId);
  await db.localMetaDao.set(LocalMetaKeys.bootstrapDone, 'true');
}

/// Merges [snapshot] for one group inside the current transaction.
///
/// The global sync cursor is never read or written. Pending entities are left
/// untouched and reported via the return value so callers can queue a resync.
/// Returns `true` when any pending entity or membership was skipped.
Future<bool> applySnapshotEntities(
  AppDatabase db,
  api.SnapshotResponse snapshot, {
  required String userId,
}) async {
  final pending = PendingOutboxSnapshot.fromRows(
    await db.select(db.outbox).get(),
  );
  var skippedPending = false;

  for (final profile in snapshot.profiles) {
    if (pending.isProfilePending(profile.id)) {
      skippedPending = true;
      continue;
    }
    final existing = await _profileRowOrNull(db, profile.id);
    await db.profilesDao.upsertProfile(
      publicProfileCompanionFor(
        profile,
        email: existing?.email ?? '',
        prefs: existing?.notificationPrefs ?? '{}',
      ),
    );
  }

  final group = snapshot.group;
  if (pending.isGroupPending(group.id)) {
    skippedPending = true;
  } else {
    await db.groupsDao.upsertGroup(groupCompanionForMemberships(group));
  }

  final localMembers = await (db.select(
    db.groupMembers,
  )..where((row) => row.groupId.equals(group.id))).get();
  final snapshotMemberKeys = <String>{};
  for (final member in group.memberships) {
    snapshotMemberKeys.add('${member.groupId}|${member.userId}');
    if (pending.isGroupMemberPending(member.groupId, member.userId)) {
      skippedPending = true;
      continue;
    }
    await db.groupMembersDao.upsertMember(memberCompanionFor(member));
  }
  for (final local in localMembers) {
    if (snapshotMemberKeys.contains('${local.groupId}|${local.userId}')) {
      continue;
    }
    if (pending.isGroupMemberPending(local.groupId, local.userId)) {
      skippedPending = true;
      continue;
    }
    await (db.delete(db.groupMembers)..where(
          (row) =>
              row.groupId.equals(local.groupId) &
              row.userId.equals(local.userId),
        ))
        .go();
  }

  final localExpenses = await (db.select(
    db.expenses,
  )..where((row) => row.groupId.equals(group.id))).get();
  final snapshotExpenseIds = <String>{};
  for (final expense in snapshot.expenses) {
    snapshotExpenseIds.add(expense.id);
    if (pending.isExpensePending(expense.id)) {
      skippedPending = true;
      continue;
    }
    await upsertExpenseWithParts(db, expense);
  }
  for (final local in localExpenses) {
    if (snapshotExpenseIds.contains(local.id)) {
      continue;
    }
    if (pending.isExpensePending(local.id)) {
      skippedPending = true;
      continue;
    }
    await _hardDeleteExpense(db, local.id);
  }

  final localSettlements = await (db.select(
    db.settlements,
  )..where((row) => row.groupId.equals(group.id))).get();
  final snapshotSettlementIds = <String>{};
  for (final settlement in snapshot.settlements) {
    snapshotSettlementIds.add(settlement.id);
    if (pending.isSettlementPending(settlement.id)) {
      skippedPending = true;
      continue;
    }
    await db.settlementsDao.upsertSettlement(
      settlementCompanionFor(settlement),
    );
  }
  for (final local in localSettlements) {
    if (snapshotSettlementIds.contains(local.id)) {
      continue;
    }
    if (pending.isSettlementPending(local.id)) {
      skippedPending = true;
      continue;
    }
    await (db.delete(
      db.settlements,
    )..where((row) => row.id.equals(local.id))).go();
  }

  final localComments = await (db.select(
    db.comments,
  )..where((row) => row.groupId.equals(group.id))).get();
  final snapshotCommentIds = <String>{};
  for (final comment in snapshot.comments) {
    snapshotCommentIds.add(comment.id);
    if (pending.isCommentPending(comment.id)) {
      skippedPending = true;
      continue;
    }
    await db.commentsDao.upsertComment(commentCompanionFor(comment));
  }
  for (final local in localComments) {
    if (snapshotCommentIds.contains(local.id)) {
      continue;
    }
    if (pending.isCommentPending(local.id)) {
      skippedPending = true;
      continue;
    }
    await (db.delete(
      db.comments,
    )..where((row) => row.id.equals(local.id))).go();
  }

  final localActivities = await (db.select(
    db.activities,
  )..where((row) => row.groupId.equals(group.id))).get();
  final snapshotActivityIds = {
    for (final activity in snapshot.activity) activity.id,
  };
  for (final local in localActivities) {
    if (snapshotActivityIds.contains(local.id)) {
      continue;
    }
    await (db.delete(
      db.activities,
    )..where((row) => row.id.equals(local.id))).go();
  }
  for (final activity in snapshot.activity) {
    await db.activitiesDao.upsertActivity(activityCompanionFor(activity));
  }

  // Keep the caller's own profile email/preferences when present in the
  // snapshot's public profile list.
  final self = snapshot.profiles.where((profile) => profile.id == userId);
  if (self.isNotEmpty && !pending.isProfilePending(userId)) {
    final existing = await _profileRowOrNull(db, userId);
    if (existing != null) {
      await db.profilesDao.upsertProfile(
        publicProfileCompanionFor(
          self.first,
          email: existing.email,
          prefs: existing.notificationPrefs,
        ),
      );
    }
  }

  return skippedPending;
}

Future<Profile?> _profileRowOrNull(AppDatabase db, String id) {
  final query = db.select(db.profiles)..where((row) => row.id.equals(id));
  return query.getSingleOrNull();
}

Future<void> _hardDeleteExpense(AppDatabase db, String id) async {
  await (db.delete(
    db.expensePayers,
  )..where((row) => row.expenseId.equals(id))).go();
  await (db.delete(
    db.expenseSplits,
  )..where((row) => row.expenseId.equals(id))).go();
  await (db.delete(db.expenses)..where((row) => row.id.equals(id))).go();
}
