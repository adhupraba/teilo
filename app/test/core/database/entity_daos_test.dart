import 'package:drift/drift.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teilo/core/database/app_database.dart';

import 'database_test_utils.dart';

void main() {
  late AppDatabase db;
  final now = DateTime.utc(2026, 6, 1, 10);

  setUp(() {
    db = openTestDatabase();
  });

  tearDown(() async {
    await db.close();
  });

  Future<void> insertGroup(String id, {bool deleted = false}) {
    return db
        .into(db.groups)
        .insert(
          GroupsCompanion.insert(
            id: id,
            name: 'Group $id',
            currency: 'EUR',
            icon: 'plane',
            color: 1,
            simplifyDebts: const Value(false),
            createdBy: 'u1',
            serverVersion: 1,
            updatedAt: now,
            deleted: Value(deleted),
          ),
        );
  }

  Future<void> insertMember(String groupId, String userId, {DateTime? leftAt}) {
    return db
        .into(db.groupMembers)
        .insert(
          GroupMembersCompanion.insert(
            groupId: groupId,
            userId: userId,
            role: 'member',
            joinedAt: now,
            leftAt: Value(leftAt),
            serverVersion: 1,
            updatedAt: now,
          ),
        );
  }

  Future<void> insertExpense(
    String id,
    String groupId, {
    bool deleted = false,
    String date = '2026-06-01',
  }) {
    return db
        .into(db.expenses)
        .insert(
          ExpensesCompanion.insert(
            id: id,
            groupId: groupId,
            description: 'Expense $id',
            amountMinor: 1000,
            currency: 'EUR',
            category: 'food',
            expenseDate: date,
            splitMode: 'equal',
            createdBy: 'u1',
            serverVersion: 1,
            updatedAt: now,
            deleted: Value(deleted),
          ),
        );
  }

  test(
    'groups watcher emits only active groups and re-emits on change',
    () async {
      final active = db.groupsDao.watchActiveGroups().firstWhere(
        (groups) => groups.length == 2,
      );
      await insertGroup('g1');
      await insertGroup('g2');
      await insertGroup('g3', deleted: true);

      final groups = await active;
      expect(groups.map((group) => group.id), unorderedEquals(['g1', 'g2']));

      final afterDelete = db.groupsDao.watchActiveGroups().firstWhere(
        (groups) => groups.length == 1,
      );
      await db.groupsDao.softDeleteGroup(
        'g1',
        serverVersion: 2,
        updatedAt: now,
      );
      expect((await afterDelete).map((group) => group.id), <String>['g2']);
    },
  );

  test(
    'group members watcher filters left memberships and inactive groups',
    () async {
      await insertGroup('g1');
      await insertGroup('g2', deleted: true);
      await insertMember('g1', 'u1');
      await insertMember('g1', 'u2', leftAt: now);
      await insertMember('g2', 'u1');

      final members = await db.groupMembersDao
          .watchMembers('g1')
          .firstWhere((rows) => rows.isNotEmpty);
      expect(members.map((member) => member.userId), <String>['u1']);

      final all = await db.groupMembersDao
          .watchAllMemberships('g1')
          .firstWhere((rows) => rows.isNotEmpty);
      expect(all.length, 2);

      final activeForDeletedGroup = await db.groupMembersDao
          .watchMembers('g2')
          .first
          .timeout(const Duration(seconds: 1));
      expect(activeForDeletedGroup, isEmpty);

      final afterLeave = db.groupMembersDao
          .watchMembers('g1')
          .firstWhere((rows) => rows.isEmpty);
      await db
          .into(db.groupMembers)
          .insertOnConflictUpdate(
            GroupMembersCompanion(
              groupId: const Value('g1'),
              userId: const Value('u1'),
              role: const Value('member'),
              muted: const Value(false),
              joinedAt: Value(now),
              leftAt: Value(now),
              serverVersion: const Value(2),
              updatedAt: Value(now),
            ),
          );
      expect(await afterLeave, isEmpty);
    },
  );

  test(
    'expenses watcher filters soft deletes and emits on group soft delete',
    () async {
      await insertGroup('g1');
      await insertGroup('g2', deleted: true);
      await insertExpense('e1', 'g1');
      await insertExpense('e2', 'g1', deleted: true);
      await insertExpense('e3', 'g2');
      await db
          .into(db.expensePayers)
          .insert(
            const ExpensePayersCompanion(
              expenseId: Value('e1'),
              userId: Value('u1'),
              amountMinor: Value(1000),
            ),
          );
      await db
          .into(db.expenseSplits)
          .insert(
            const ExpenseSplitsCompanion(
              expenseId: Value('e1'),
              userId: Value('u1'),
              amountMinor: Value(1000),
            ),
          );

      final expenses = await db.expensesDao
          .watchExpenses('g1')
          .firstWhere((rows) => rows.isNotEmpty);
      expect(expenses.map((expense) => expense.id), <String>['e1']);

      final payers = await db.expensesDao
          .watchPayers('e1')
          .firstWhere((rows) => rows.isNotEmpty);
      expect(payers.single.amountMinor, 1000);
      final splits = await db.expensesDao
          .watchSplits('e1')
          .firstWhere((rows) => rows.isNotEmpty);
      expect(splits.single.amountMinor, 1000);

      final cleared = db.expensesDao
          .watchExpenses('g1')
          .firstWhere((rows) => rows.isEmpty);
      await db.groupsDao.softDeleteGroup(
        'g1',
        serverVersion: 2,
        updatedAt: now,
      );
      expect(await cleared, isEmpty);
    },
  );

  test(
    'settlements, comments and activities watchers filter inactive groups',
    () async {
      await insertGroup('g1');
      await insertGroup('g2', deleted: true);
      await db
          .into(db.settlements)
          .insert(
            SettlementsCompanion.insert(
              id: 's1',
              groupId: 'g1',
              fromUserId: 'u2',
              toUserId: 'u1',
              amountMinor: 500,
              currency: 'EUR',
              settlementDate: '2026-06-01',
              createdBy: 'u2',
              serverVersion: 1,
              updatedAt: now,
            ),
          );
      await db
          .into(db.settlements)
          .insert(
            SettlementsCompanion.insert(
              id: 's2',
              groupId: 'g1',
              fromUserId: 'u2',
              toUserId: 'u1',
              amountMinor: 500,
              currency: 'EUR',
              settlementDate: '2026-06-01',
              createdBy: 'u2',
              serverVersion: 1,
              updatedAt: now,
              deleted: const Value(true),
            ),
          );
      await db
          .into(db.settlements)
          .insert(
            SettlementsCompanion.insert(
              id: 's3',
              groupId: 'g2',
              fromUserId: 'u2',
              toUserId: 'u1',
              amountMinor: 500,
              currency: 'EUR',
              settlementDate: '2026-06-01',
              createdBy: 'u2',
              serverVersion: 1,
              updatedAt: now,
            ),
          );
      await db
          .into(db.comments)
          .insert(
            CommentsCompanion.insert(
              id: 'c1',
              groupId: 'g1',
              expenseId: 'e1',
              authorId: 'u1',
              body: 'hi',
              serverVersion: 1,
              createdAt: now,
              updatedAt: now,
            ),
          );
      await db
          .into(db.comments)
          .insert(
            CommentsCompanion.insert(
              id: 'c2',
              groupId: 'g2',
              expenseId: 'e2',
              authorId: 'u1',
              body: 'hidden',
              serverVersion: 1,
              createdAt: now,
              updatedAt: now,
            ),
          );
      await db
          .into(db.activities)
          .insert(
            ActivitiesCompanion.insert(
              id: 'a1',
              groupId: 'g1',
              type: 'expense_created',
              actorId: 'u1',
              payload: '{}',
              createdAt: now,
            ),
          );
      await db
          .into(db.activities)
          .insert(
            ActivitiesCompanion.insert(
              id: 'a2',
              groupId: 'g2',
              type: 'expense_created',
              actorId: 'u1',
              payload: '{}',
              createdAt: now,
            ),
          );

      final settlements = await db.settlementsDao
          .watchSettlements('g1')
          .firstWhere((rows) => rows.isNotEmpty);
      expect(settlements.map((row) => row.id), <String>['s1']);

      final comments = await db.commentsDao
          .watchComments('g1')
          .firstWhere((rows) => rows.isNotEmpty);
      expect(comments.map((row) => row.id), <String>['c1']);
      final expenseComments = await db.commentsDao
          .watchExpenseComments('e1')
          .firstWhere((rows) => rows.isNotEmpty);
      expect(expenseComments.map((row) => row.id), <String>['c1']);

      final activities = await db.activitiesDao
          .watchActivities('g1')
          .firstWhere((rows) => rows.isNotEmpty);
      expect(activities.map((row) => row.id), <String>['a1']);

      final settlementsEmit = db.settlementsDao
          .watchSettlements('g1')
          .firstWhere((rows) => rows.isEmpty);
      await db.groupsDao.softDeleteGroup(
        'g1',
        serverVersion: 2,
        updatedAt: now,
      );
      expect(await settlementsEmit, isEmpty);
    },
  );

  test('profiles watcher hides soft-deleted profiles', () async {
    await db
        .into(db.profiles)
        .insert(
          ProfilesCompanion.insert(
            id: 'u1',
            email: 'u1@example.com',
            displayName: 'Ada',
            avatarColor: 1,
            locale: 'en',
            notificationPrefs: '{}',
            serverVersion: 1,
            updatedAt: now,
          ),
        );
    await db
        .into(db.profiles)
        .insert(
          ProfilesCompanion.insert(
            id: 'u2',
            email: 'u2@example.com',
            displayName: 'Bob',
            avatarColor: 2,
            locale: 'en',
            notificationPrefs: '{}',
            serverVersion: 1,
            updatedAt: now,
            deleted: const Value(true),
          ),
        );
    final profiles = await db.profilesDao.watchProfiles().firstWhere(
      (rows) => rows.isNotEmpty,
    );
    expect(profiles.map((row) => row.id), <String>['u1']);
  });

  test(
    'expense helper upserts parts atomically and markLeft updates membership',
    () async {
      await insertGroup('g1');
      await insertMember('g1', 'u1');
      await db.expensesDao.upsertExpenseWithParts(
        'e1',
        ExpensesCompanion.insert(
          id: 'e1',
          groupId: 'g1',
          description: 'Dinner',
          amountMinor: 1000,
          currency: 'EUR',
          category: 'food',
          expenseDate: '2026-06-01',
          splitMode: 'equal',
          createdBy: 'u1',
          serverVersion: 1,
          updatedAt: now,
        ),
        payers: const [
          ExpensePayersCompanion(
            expenseId: Value('e1'),
            userId: Value('u1'),
            amountMinor: Value(1000),
          ),
        ],
        splits: const [
          ExpenseSplitsCompanion(
            expenseId: Value('e1'),
            userId: Value('u1'),
            amountMinor: Value(1000),
          ),
        ],
      );
      expect((await db.expensesDao.getExpense('e1'))!.description, 'Dinner');
      expect((await db.expensesDao.getPayers('e1')).single.amountMinor, 1000);
      expect((await db.expensesDao.getSplits('e1')).single.amountMinor, 1000);

      await db.expensesDao.upsertExpenseWithParts(
        'e1',
        ExpensesCompanion(
          id: const Value('e1'),
          groupId: const Value('g1'),
          description: const Value('Lunch'),
          amountMinor: const Value(2000),
          currency: const Value('EUR'),
          category: const Value('food'),
          expenseDate: const Value('2026-06-01'),
          notes: const Value(null),
          splitMode: const Value('equal'),
          createdBy: const Value('u1'),
          serverVersion: const Value(2),
          updatedAt: Value(now),
        ),
        payers: const [
          ExpensePayersCompanion(
            expenseId: Value('e1'),
            userId: Value('u2'),
            amountMinor: Value(2000),
          ),
        ],
        splits: const [],
      );
      expect((await db.expensesDao.getExpense('e1'))!.description, 'Lunch');
      expect((await db.expensesDao.getPayers('e1')).single.userId, 'u2');
      expect(await db.expensesDao.getSplits('e1'), isEmpty);

      await db.groupMembersDao.markLeft(
        'g1',
        'u1',
        leftAt: now,
        serverVersion: 2,
        updatedAt: now,
      );
      final member = await db.groupMembersDao.getMember('g1', 'u1');
      expect(member!.leftAt!.toUtc(), now);
      expect(member.serverVersion, 2);
    },
  );
}
