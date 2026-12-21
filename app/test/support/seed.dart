import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:teilo/core/api/api.dart' as api;
import 'package:teilo/core/database/app_database.dart';

/// Synthetic signed-in user id used by deterministic integration fixtures.
const String seedSelfId = 'user-1';

/// Synthetic first co-member user id.
const String seedBobId = 'bob';

/// Synthetic second co-member user id.
const String seedCaraId = 'cara';

/// Synthetic three-member group id with simplified/direct parity.
const String seedGroupId = 'g-cabin';

/// Synthetic group display name.
const String seedGroupName = 'Cabin Weekend';

/// Synthetic expense paid by the signed-in user.
const String seedGroceriesId = 'e-groceries';

/// Synthetic expense paid by Bob.
const String seedTrainId = 'e-train';

/// Synthetic activity row id for the fixture group.
const String seedActivityId = 'a-cabin-1';

/// Fixed UTC clock instant used for fixture timestamps.
final DateTime seedNow = DateTime.utc(2026, 12, 19, 12);

/// Notification preferences with every push type enabled.
const api.NotificationPrefs seedNotificationPrefs = api.NotificationPrefs(
  expenseAdded: true,
  expenseUpdated: true,
  expenseDeleted: true,
  settlementRecorded: true,
  commentAdded: true,
  memberJoined: true,
);

/// Builds the signed-in viewer's synthetic profile.
api.Profile seedSelfProfile({int version = 3}) {
  return api.Profile(
    id: seedSelfId,
    email: 'alice@example.com',
    displayName: 'Alice',
    avatarColor: 0,
    locale: 'en',
    notificationPrefs: seedNotificationPrefs,
    version: version,
    createdAt: DateTime.utc(2026, 1, 2, 3, 4, 5),
    updatedAt: DateTime.utc(2026, 1, 3, 3, 4, 5),
  );
}

/// Builds the viewer as a public profile.
api.PublicProfile seedSelfPublicProfile({int version = 3}) {
  return api.PublicProfile(
    id: seedSelfId,
    displayName: 'Alice',
    avatarColor: 0,
    locale: 'en',
    version: version,
    createdAt: DateTime.utc(2026, 1, 2, 3, 4, 5),
    updatedAt: DateTime.utc(2026, 1, 3, 3, 4, 5),
  );
}

/// Builds Bob's synthetic public profile.
api.PublicProfile seedBobProfile({int version = 2}) {
  return api.PublicProfile(
    id: seedBobId,
    displayName: 'Bob',
    avatarColor: 1,
    locale: 'en',
    version: version,
    createdAt: DateTime.utc(2026, 1, 2, 3, 4, 5),
    updatedAt: DateTime.utc(2026, 1, 3, 3, 4, 5),
  );
}

/// Builds Cara's synthetic public profile.
api.PublicProfile seedCaraProfile({int version = 2}) {
  return api.PublicProfile(
    id: seedCaraId,
    displayName: 'Cara',
    avatarColor: 2,
    locale: 'en',
    version: version,
    createdAt: DateTime.utc(2026, 1, 2, 3, 4, 5),
    updatedAt: DateTime.utc(2026, 1, 3, 3, 4, 5),
  );
}

/// Deterministic three-member group fixture with two members owing and one
/// owed member so simplified (2 transfers) and direct (3 IOUs) plans differ.
///
/// Expenses (EUR minor units):
/// - `e-groceries`: 3000 paid by Alice, split 1000 each.
/// - `e-train`: 2400 paid by Bob, split 800 each.
///
/// Nets: Alice +1200, Bob +600, Cara -1800.
/// Simplified plan: Cara -> Alice 1200, Cara -> Bob 600.
/// Direct plan: Cara -> Bob 800, Bob -> Alice 200, Cara -> Alice 1000.
class GroupWithPlanSeed {
  /// Creates a deterministic group-with-plan fixture.
  const new({
    this.groupId = seedGroupId,
    this.groupName = seedGroupName,
    this.currency = 'EUR',
    this.simplifyDebts = true,
    this.version = 1,
  });

  /// Group identifier.
  final String groupId;

  /// Group display name.
  final String groupName;

  /// Group currency code.
  final String currency;

  /// Whether the group simplifies debts.
  final bool simplifyDebts;

  /// Group and membership version recorded in DTOs.
  final int version;

  /// Builds the group DTO with optional overrides.
  api.Group group({bool? simplifyDebtsOverride, int? versionOverride}) {
    return api.Group(
      id: groupId,
      name: groupName,
      currency: currency,
      icon: 'home',
      color: 1,
      simplifyDebts: simplifyDebtsOverride ?? simplifyDebts,
      createdBy: seedSelfId,
      version: versionOverride ?? version,
      createdAt: DateTime.utc(2026, 1, 2, 3, 4, 5),
      updatedAt: DateTime.utc(2026, 1, 3, 3, 4, 5),
    );
  }

  /// Builds the group with its three active memberships.
  api.GroupWithMemberships groupWithMemberships({
    bool? simplifyDebtsOverride,
    int? versionOverride,
  }) {
    final dto = group(
      simplifyDebtsOverride: simplifyDebtsOverride,
      versionOverride: versionOverride,
    );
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
      memberships: memberships(versionOverride: versionOverride),
    );
  }

  /// Builds the three membership rows.
  List<api.GroupMember> memberships({int? versionOverride}) {
    final resolvedVersion = versionOverride ?? version;
    api.GroupMember member(String userId, String role) {
      return api.GroupMember(
        groupId: groupId,
        userId: userId,
        role: role,
        muted: false,
        joinedAt: DateTime.utc(2026, 1, 2, 3, 4, 5),
        leftAt: null,
        version: resolvedVersion,
        updatedAt: DateTime.utc(2026, 1, 3, 3, 4, 5),
      );
    }

    return <api.GroupMember>[
      member(seedSelfId, 'owner'),
      member(seedBobId, 'member'),
      member(seedCaraId, 'member'),
    ];
  }

  /// Builds the two fixture expenses.
  List<api.Expense> expenses({
    int? versionOverride,
    String? groceriesDescription,
    String? trainDescription,
  }) {
    final resolvedVersion = versionOverride ?? version;
    final updatedAt = DateTime.utc(2026, 1, 3, 3, 4, 5);
    return <api.Expense>[
      _expense(
        groupId: groupId,
        currency: currency,
        id: seedGroceriesId,
        description: groceriesDescription ?? 'Cabin groceries',
        amountMinor: 3000,
        category: 'groceries',
        expenseDate: '2026-12-18',
        createdBy: seedSelfId,
        version: resolvedVersion,
        updatedAt: updatedAt,
        payerUserId: seedSelfId,
        splitAmounts: const <String, int>{
          seedSelfId: 1000,
          seedBobId: 1000,
          seedCaraId: 1000,
        },
      ),
      _expense(
        groupId: groupId,
        currency: currency,
        id: seedTrainId,
        description: trainDescription ?? 'Group train tickets',
        amountMinor: 2400,
        category: 'transport',
        expenseDate: '2026-12-19',
        createdBy: seedBobId,
        version: resolvedVersion,
        updatedAt: updatedAt,
        payerUserId: seedBobId,
        splitAmounts: const <String, int>{
          seedSelfId: 800,
          seedBobId: 800,
          seedCaraId: 800,
        },
      ),
    ];
  }

  /// Builds the fixture's cached co-member and self public profiles.
  List<api.PublicProfile> publicProfiles() {
    return <api.PublicProfile>[
      seedBobProfile(),
      seedCaraProfile(),
      seedSelfPublicProfile(),
    ];
  }

  /// Builds one deterministic activity row for the group.
  List<api.Activity> activities() {
    return <api.Activity>[
      api.Activity(
        id: seedActivityId,
        groupId: groupId,
        type: 'expense_added',
        actorId: seedBobId,
        expenseId: seedTrainId,
        settlementId: null,
        commentId: null,
        payload: const <String, dynamic>{
          'amount_minor': 2400,
          'description': 'Group train tickets',
        },
        createdAt: DateTime.utc(2026, 12, 19, 9),
      ),
    ];
  }

  /// Builds a bootstrap response containing the fixture group and rows.
  api.BootstrapResponse bootstrap({
    int cursor = 10,
    api.Profile? me,
    bool? simplifyDebtsOverride,
    String? groupNameOverride,
  }) {
    final seededGroup = groupWithMemberships(
      simplifyDebtsOverride: simplifyDebtsOverride,
    );
    return api.BootstrapResponse(
      cursor: cursor,
      me: me ?? seedSelfProfile(),
      groups: <api.GroupWithMemberships>[
        if (groupNameOverride == null)
          seededGroup
        else
          seededGroup.copyWith(name: groupNameOverride),
      ],
      profiles: <api.PublicProfile>[seedBobProfile(), seedCaraProfile()],
      expenses: expenses(),
      settlements: const <api.Settlement>[],
      comments: const <api.Comment>[],
      activity: activities(),
    );
  }

  /// Builds a group snapshot for the fixture group.
  api.SnapshotResponse snapshot({
    int cursor = 11,
    bool? simplifyDebtsOverride,
    int? versionOverride,
    List<api.Expense>? expenseList,
    List<api.Settlement> settlements = const <api.Settlement>[],
    List<api.Comment> comments = const <api.Comment>[],
    List<api.Activity>? activityList,
  }) {
    return api.SnapshotResponse(
      cursor: cursor,
      group: groupWithMemberships(
        simplifyDebtsOverride: simplifyDebtsOverride,
        versionOverride: versionOverride,
      ),
      profiles: publicProfiles(),
      expenses: expenseList ?? expenses(versionOverride: versionOverride),
      settlements: settlements,
      comments: comments,
      activity: activityList ?? activities(),
    );
  }

  /// Writes the fixture into a local [AppDatabase].
  Future<void> seed(AppDatabase db) async {
    final me = seedSelfProfile();
    final profileTime = seedNow;
    await db.profilesDao.upsertProfile(
      ProfilesCompanion.insert(
        id: me.id,
        email: me.email,
        displayName: me.displayName,
        avatarColor: me.avatarColor,
        locale: me.locale,
        notificationPrefs: jsonEncode(me.notificationPrefs.toJson()),
        serverVersion: me.version,
        updatedAt: profileTime,
      ),
    );
    for (final profile in <api.PublicProfile>[
      seedBobProfile(),
      seedCaraProfile(),
    ]) {
      await db.profilesDao.upsertProfile(
        ProfilesCompanion.insert(
          id: profile.id,
          email: '${profile.id}@example.com',
          displayName: profile.displayName,
          avatarColor: profile.avatarColor,
          locale: profile.locale,
          notificationPrefs: '{}',
          serverVersion: profile.version,
          updatedAt: profileTime,
        ),
      );
    }
    await db.groupsDao.upsertGroup(
      GroupsCompanion.insert(
        id: groupId,
        name: groupName,
        currency: currency,
        icon: 'home',
        color: 1,
        simplifyDebts: Value(simplifyDebts),
        createdBy: seedSelfId,
        serverVersion: version,
        updatedAt: seedNow,
        deleted: const Value(false),
      ),
    );
    for (final member in memberships()) {
      await db.groupMembersDao.upsertMember(
        GroupMembersCompanion.insert(
          groupId: member.groupId,
          userId: member.userId,
          role: member.role,
          muted: Value(member.muted),
          joinedAt: member.joinedAt,
          leftAt: Value(member.leftAt),
          serverVersion: member.version,
          updatedAt: member.updatedAt,
        ),
      );
    }
    for (final expense in expenses()) {
      await db.expensesDao.upsertExpenseWithParts(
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
          updatedAt: expense.updatedAt,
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
    }
    for (final activity in activities()) {
      await db.activitiesDao.upsertActivity(
        ActivitiesCompanion.insert(
          id: activity.id,
          groupId: activity.groupId,
          type: activity.type,
          actorId: activity.actorId,
          expenseId: Value(activity.expenseId),
          settlementId: Value(activity.settlementId),
          commentId: Value(activity.commentId),
          payload: jsonEncode(activity.payload),
          createdAt: activity.createdAt,
        ),
      );
    }
  }
}

/// Builds the canonical deterministic three-member group with simplified and
/// direct parity. All names, emails and identifiers are synthetic.
GroupWithPlanSeed seedGroupWithPlan({
  String groupId = seedGroupId,
  String groupName = seedGroupName,
  String currency = 'EUR',
  bool simplifyDebts = true,
  int version = 1,
}) {
  return GroupWithPlanSeed(
    groupId: groupId,
    groupName: groupName,
    currency: currency,
    simplifyDebts: simplifyDebts,
    version: version,
  );
}

api.Expense _expense({
  required String groupId,
  required String currency,
  required String id,
  required String description,
  required int amountMinor,
  required String category,
  required String expenseDate,
  required String createdBy,
  required int version,
  required DateTime updatedAt,
  required String payerUserId,
  required Map<String, int> splitAmounts,
}) {
  return api.Expense(
    id: id,
    groupId: groupId,
    description: description,
    amountMinor: amountMinor,
    currency: currency,
    category: category,
    expenseDate: expenseDate,
    notes: null,
    splitMode: 'equal',
    createdBy: createdBy,
    version: version,
    createdAt: DateTime.utc(2026, 1, 2, 3, 4, 5),
    updatedAt: updatedAt,
    payers: <api.ExpensePayer>[
      api.ExpensePayer(userId: payerUserId, amountMinor: amountMinor),
    ],
    splits: <api.ExpenseSplit>[
      for (final entry in splitAmounts.entries)
        api.ExpenseSplit(
          userId: entry.key,
          amountMinor: entry.value,
          inputValue: null,
        ),
    ],
  );
}
