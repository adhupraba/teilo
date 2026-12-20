import 'package:drift/drift.dart' show Value;
import 'package:teilo/core/api/api.dart' as api;
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/sync/group_snapshot_refresher.dart';

const api.NotificationPrefs testPrefs = api.NotificationPrefs(
  expenseAdded: true,
  expenseUpdated: true,
  expenseDeleted: false,
  settlementRecorded: true,
  commentAdded: true,
  memberJoined: false,
);

final DateTime testNow = DateTime.utc(2026, 6, 1, 12);

api.Profile testProfile({String id = 'u1', int version = 3}) {
  return api.Profile(
    id: id,
    email: '$id@example.com',
    displayName: 'Ava',
    avatarColor: 2,
    locale: 'en',
    notificationPrefs: testPrefs,
    version: version,
    createdAt: DateTime.utc(2026, 1, 2, 3, 4, 5),
    updatedAt: DateTime.utc(2026, 1, 3, 3, 4, 5),
  );
}

api.Group testGroupDto({
  String id = 'g1',
  String name = 'Trip',
  String currency = 'EUR',
  String icon = 'plane',
  int color = 2,
  bool simplifyDebts = true,
  String createdBy = 'u1',
  int version = 1,
}) {
  return api.Group(
    id: id,
    name: name,
    currency: currency,
    icon: icon,
    color: color,
    simplifyDebts: simplifyDebts,
    createdBy: createdBy,
    version: version,
    createdAt: DateTime.utc(2026, 1, 2, 3, 4, 5),
    updatedAt: DateTime.utc(2026, 1, 3, 3, 4, 5),
  );
}

api.GroupMember testMemberDto({
  String groupId = 'g1',
  String userId = 'u1',
  String role = 'owner',
  bool muted = false,
  DateTime? leftAt,
  int version = 1,
}) {
  return api.GroupMember(
    groupId: groupId,
    userId: userId,
    role: role,
    muted: muted,
    joinedAt: DateTime.utc(2026, 1, 2, 3, 4, 5),
    leftAt: leftAt,
    version: version,
    updatedAt: DateTime.utc(2026, 1, 3, 3, 4, 5),
  );
}

api.Expense testExpenseDto({
  String id = 'e1',
  String groupId = 'g1',
  String description = 'Dinner',
  int amountMinor = 2500,
  String currency = 'EUR',
  String category = 'food_drink',
  String expenseDate = '2026-01-05',
  String? notes,
  String splitMode = 'equal',
  String createdBy = 'u1',
  int version = 1,
  List<api.ExpensePayer>? payers,
  List<api.ExpenseSplit>? splits,
}) {
  return api.Expense(
    id: id,
    groupId: groupId,
    description: description,
    amountMinor: amountMinor,
    currency: currency,
    category: category,
    expenseDate: expenseDate,
    notes: notes,
    splitMode: splitMode,
    createdBy: createdBy,
    version: version,
    createdAt: DateTime.utc(2026, 1, 2, 3, 4, 5),
    updatedAt: DateTime.utc(2026, 1, 3, 3, 4, 5),
    payers:
        payers ??
        const <api.ExpensePayer>[
          api.ExpensePayer(userId: 'u1', amountMinor: 2500),
        ],
    splits:
        splits ??
        const <api.ExpenseSplit>[
          api.ExpenseSplit(userId: 'u1', amountMinor: 2500, inputValue: null),
        ],
  );
}

api.Settlement testSettlementDto({
  String id = 's1',
  String groupId = 'g1',
  String fromUserId = 'u1',
  String toUserId = 'u2',
  int amountMinor = 1250,
  String currency = 'EUR',
  String settlementDate = '2026-01-06',
  String? note,
  String createdBy = 'u1',
  int version = 1,
}) {
  return api.Settlement(
    id: id,
    groupId: groupId,
    fromUserId: fromUserId,
    toUserId: toUserId,
    amountMinor: amountMinor,
    currency: currency,
    settlementDate: settlementDate,
    note: note,
    createdBy: createdBy,
    version: version,
    createdAt: DateTime.utc(2026, 1, 2, 3, 4, 5),
    updatedAt: DateTime.utc(2026, 1, 3, 3, 4, 5),
  );
}

api.Comment testCommentDto({
  String id = 'c1',
  String groupId = 'g1',
  String expenseId = 'e1',
  String authorId = 'u1',
  String body = 'Split evenly?',
  int version = 1,
}) {
  return api.Comment(
    id: id,
    groupId: groupId,
    expenseId: expenseId,
    authorId: authorId,
    body: body,
    version: version,
    createdAt: DateTime.utc(2026, 1, 2, 3, 4, 5),
    updatedAt: DateTime.utc(2026, 1, 3, 3, 4, 5),
  );
}

api.DeletedEntity testDeletedDto({String id = 'e1', int version = 2}) {
  return api.DeletedEntity(id: id, deleted: true, version: version);
}

Future<void> seedProfile(
  AppDatabase db, {
  String id = 'u1',
  int version = 3,
  String displayName = 'Ava',
}) async {
  await db.profilesDao.upsertProfile(
    ProfilesCompanion.insert(
      id: id,
      email: '$id@example.com',
      displayName: displayName,
      avatarColor: 2,
      locale: 'en',
      notificationPrefs: '{}',
      serverVersion: version,
      updatedAt: testNow,
    ),
  );
}

Future<void> seedGroup(
  AppDatabase db, {
  String id = 'g1',
  String name = 'Trip',
  String currency = 'EUR',
  String createdBy = 'u1',
  int version = 1,
  bool deleted = false,
}) async {
  await db.groupsDao.upsertGroup(
    GroupsCompanion.insert(
      id: id,
      name: name,
      currency: currency,
      icon: 'plane',
      color: 2,
      simplifyDebts: const Value(true),
      createdBy: createdBy,
      serverVersion: version,
      updatedAt: testNow,
      deleted: Value(deleted),
    ),
  );
}

Future<void> seedMember(
  AppDatabase db, {
  String groupId = 'g1',
  String userId = 'u1',
  String role = 'owner',
  bool muted = false,
  DateTime? leftAt,
  int version = 1,
}) async {
  await db.groupMembersDao.upsertMember(
    GroupMembersCompanion.insert(
      groupId: groupId,
      userId: userId,
      role: role,
      muted: Value(muted),
      joinedAt: testNow,
      leftAt: Value(leftAt),
      serverVersion: version,
      updatedAt: testNow,
    ),
  );
}

Future<void> seedExpense(
  AppDatabase db, {
  String id = 'e1',
  String groupId = 'g1',
  String description = 'Dinner',
  int amountMinor = 2500,
  String currency = 'EUR',
  String createdBy = 'u1',
  int version = 1,
  bool deleted = false,
}) async {
  await db.expensesDao.upsertExpenseWithParts(
    id,
    ExpensesCompanion.insert(
      id: id,
      groupId: groupId,
      description: description,
      amountMinor: amountMinor,
      currency: currency,
      category: 'food_drink',
      expenseDate: '2026-01-05',
      splitMode: 'equal',
      createdBy: createdBy,
      serverVersion: version,
      updatedAt: testNow,
      deleted: Value(deleted),
    ),
    payers: [
      ExpensePayersCompanion.insert(
        expenseId: id,
        userId: createdBy,
        amountMinor: amountMinor,
      ),
    ],
    splits: [
      ExpenseSplitsCompanion.insert(
        expenseId: id,
        userId: createdBy,
        amountMinor: amountMinor,
      ),
    ],
  );
}

Future<void> seedSettlement(
  AppDatabase db, {
  String id = 's1',
  String groupId = 'g1',
  String fromUserId = 'u1',
  String toUserId = 'u2',
  int amountMinor = 1250,
  String currency = 'EUR',
  int version = 1,
  bool deleted = false,
}) async {
  await db.settlementsDao.upsertSettlement(
    SettlementsCompanion.insert(
      id: id,
      groupId: groupId,
      fromUserId: fromUserId,
      toUserId: toUserId,
      amountMinor: amountMinor,
      currency: currency,
      settlementDate: '2026-01-06',
      createdBy: fromUserId,
      serverVersion: version,
      updatedAt: testNow,
      deleted: Value(deleted),
    ),
  );
}

Future<void> seedComment(
  AppDatabase db, {
  String id = 'c1',
  String groupId = 'g1',
  String expenseId = 'e1',
  String authorId = 'u1',
  String body = 'Split evenly?',
  int version = 1,
  bool deleted = false,
}) async {
  await db.commentsDao.upsertComment(
    CommentsCompanion.insert(
      id: id,
      groupId: groupId,
      expenseId: expenseId,
      authorId: authorId,
      body: body,
      serverVersion: version,
      createdAt: testNow,
      updatedAt: testNow,
      deleted: Value(deleted),
    ),
  );
}

Future<void> seedOutboxRow(
  AppDatabase db, {
  required String scopeKey,
  required String entityType,
  required String entityId,
  required String op,
  String? groupId,
  String? payload,
  int? baseVersion,
  String? opId,
  int? localSeq,
}) async {
  final row = await db.outboxDao.upsert(
    scopeKey: scopeKey,
    entityType: entityType,
    entityId: entityId,
    groupId: groupId,
    op: op,
    payload: payload,
    baseVersion: baseVersion,
  );
  if (localSeq != null || opId != null) {
    await (db.update(
      db.outbox,
    )..where((table) => table.scopeKey.equals(row.scopeKey))).write(
      OutboxCompanion(
        localSeq: localSeq == null ? const Value.absent() : Value(localSeq),
        opId: opId == null ? const Value.absent() : Value(opId),
      ),
    );
  }
}

class FakeGroupSnapshotRefresher implements GroupSnapshotRefresher {
  final List<String> calls = <String>[];
  final List<Exception> failures = <Exception>[];

  @override
  Future<void> refresh(String groupId) async {
    calls.add(groupId);
    if (failures.isNotEmpty) {
      throw failures.removeAt(0);
    }
  }
}

api.PublicProfile testPublicProfile({
  String id = 'u2',
  String displayName = 'Ben',
  int avatarColor = 1,
  String locale = 'en',
  int version = 2,
}) {
  return api.PublicProfile(
    id: id,
    displayName: displayName,
    avatarColor: avatarColor,
    locale: locale,
    version: version,
    createdAt: DateTime.utc(2026, 1, 2, 3, 4, 5),
    updatedAt: DateTime.utc(2026, 1, 3, 3, 4, 5),
  );
}

api.GroupWithMemberships testGroupWithMemberships({
  api.Group? group,
  List<api.GroupMember> memberships = const <api.GroupMember>[],
}) {
  final dto = group ?? testGroupDto();
  return api.GroupWithMemberships(
    id: dto.id,
    name: dto.name,
    currency: dto.currency,
    icon: dto.icon,
    color: dto.color,
    simplifyDebts: dto.simplifyDebts,
    createdBy: dto.createdBy,
    version: dto.version,
    createdAt: dto.createdAt,
    updatedAt: dto.updatedAt,
    memberships: memberships,
  );
}

api.BootstrapResponse testBootstrapResponse({
  int cursor = 10,
  api.Profile? me,
  List<api.GroupWithMemberships> groups = const <api.GroupWithMemberships>[],
  List<api.PublicProfile> profiles = const <api.PublicProfile>[],
  List<api.Expense> expenses = const <api.Expense>[],
  List<api.Settlement> settlements = const <api.Settlement>[],
  List<api.Comment> comments = const <api.Comment>[],
  List<api.Activity> activity = const <api.Activity>[],
}) {
  return api.BootstrapResponse(
    cursor: cursor,
    me: me ?? testProfile(),
    groups: groups,
    profiles: profiles,
    expenses: expenses,
    settlements: settlements,
    comments: comments,
    activity: activity,
  );
}

api.SnapshotResponse testSnapshotResponse({
  int cursor = 10,
  api.GroupWithMemberships? group,
  List<api.PublicProfile> profiles = const <api.PublicProfile>[],
  List<api.Expense> expenses = const <api.Expense>[],
  List<api.Settlement> settlements = const <api.Settlement>[],
  List<api.Comment> comments = const <api.Comment>[],
  List<api.Activity> activity = const <api.Activity>[],
}) {
  return api.SnapshotResponse(
    cursor: cursor,
    group:
        group ??
        testGroupWithMemberships(
          memberships: <api.GroupMember>[testMemberDto()],
        ),
    profiles: profiles,
    expenses: expenses,
    settlements: settlements,
    comments: comments,
    activity: activity,
  );
}

api.Activity testActivityDto({
  String id = 'a1',
  String groupId = 'g1',
  String type = 'expense_added',
  String actorId = 'u1',
  String? expenseId = 'e1',
  Map<String, dynamic> payload = const <String, dynamic>{'seq': 1},
}) {
  return api.Activity(
    id: id,
    groupId: groupId,
    type: type,
    actorId: actorId,
    expenseId: expenseId,
    settlementId: null,
    commentId: null,
    payload: payload,
    createdAt: DateTime.utc(2026, 1, 2, 3, 4, 5),
  );
}

api.SyncChange testSyncChange({
  required int seq,
  required String type,
  required String id,
  String groupId = 'g1',
  String op = 'upsert',
  int version = 1,
  Map<String, dynamic>? data,
}) {
  return api.SyncChange(
    seq: seq,
    type: type,
    id: id,
    groupId: groupId,
    op: op,
    version: version,
    data: data,
  );
}

Map<String, dynamic> testDeleteStub(int version) {
  return <String, dynamic>{'deleted': true, 'version': version};
}

Future<void> seedActivity(
  AppDatabase db, {
  String id = 'a1',
  String groupId = 'g1',
  String type = 'expense_added',
  String actorId = 'u1',
  String? expenseId = 'e1',
  String payload = '{"seq":1}',
}) async {
  await db.activitiesDao.upsertActivity(
    ActivitiesCompanion.insert(
      id: id,
      groupId: groupId,
      type: type,
      actorId: actorId,
      expenseId: Value(expenseId),
      payload: payload,
      createdAt: testNow,
    ),
  );
}
