import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:teilo/core/api/api.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/sync/mutation_writer.dart';
import 'package:teilo/core/sync/outbox.dart';

import '../../support/fake_clock.dart';
import '../database/database_test_utils.dart';
import 'sync_test_helpers.dart';

void main() {
  late AppDatabase db;
  late FakeClock clock;
  late int kicks;
  late MutationWriter writer;

  setUp(() async {
    db = openTestDatabase();
    clock = FakeClock(initialTime: testNow);
    kicks = 0;
    writer = MutationWriter(
      db: db,
      userId: 'u1',
      clock: clock,
      kickSync: () => kicks++,
    );
    await seedProfile(db);
    await seedGroup(db, version: 2);
    await seedMember(db, version: 2);
    await seedMember(db, userId: 'u2', role: 'member');
    await seedExpense(db, version: 2);
    await seedSettlement(db, version: 2);
    await seedComment(db, version: 2);
  });

  tearDown(() async {
    await db.close();
  });

  Future<OutboxData> onlyOutbox() async {
    final rows = await db.outboxDao.getAll();
    expect(rows, hasLength(1));
    return rows.single;
  }

  UpdateMeRequest updateMeReq() {
    return const UpdateMeRequest(
      displayName: 'Ava Updated',
      avatarColor: 4,
      locale: 'es',
      notificationPrefs: testPrefs,
      baseVersion: 3,
    );
  }

  CreateGroupRequest createGroupReq({String id = 'g2'}) {
    return CreateGroupRequest(
      id: id,
      name: 'New Trip',
      currency: 'USD',
      icon: 'home',
      color: 3,
      simplifyDebts: true,
    );
  }

  UpdateGroupRequest updateGroupReq({int baseVersion = 2}) {
    return UpdateGroupRequest(
      name: 'Updated Trip',
      currency: 'GBP',
      icon: 'star',
      color: 4,
      simplifyDebts: false,
      baseVersion: baseVersion,
    );
  }

  CreateExpenseRequest createExpenseReq({
    String id = 'e2',
    String groupId = 'g1',
  }) {
    return CreateExpenseRequest(
      id: id,
      groupId: groupId,
      description: 'Lunch',
      amountMinor: 1500,
      category: 'food_drink',
      expenseDate: '2026-06-01',
      splitMode: 'equal',
      notes: 'note',
      payers: const [ExpensePayerInput(userId: 'u1', amountMinor: 1500)],
      splits: const [
        ExpenseSplitInput(userId: 'u1', amountMinor: 750),
        ExpenseSplitInput(userId: 'u2', amountMinor: 750),
      ],
    );
  }

  UpdateExpenseRequest updateExpenseReq({int baseVersion = 2}) {
    return UpdateExpenseRequest(
      groupId: 'g1',
      description: 'Dinner edited',
      amountMinor: 3000,
      category: 'transport',
      expenseDate: '2026-06-02',
      splitMode: 'exact',
      payers: const [ExpensePayerInput(userId: 'u2', amountMinor: 3000)],
      splits: const [
        ExpenseSplitInput(userId: 'u1', amountMinor: 1000, inputValue: 1),
        ExpenseSplitInput(userId: 'u2', amountMinor: 2000, inputValue: 2),
      ],
      baseVersion: baseVersion,
    );
  }

  CreateSettlementRequest createSettlementReq({String id = 's2'}) {
    return CreateSettlementRequest(
      id: id,
      groupId: 'g1',
      fromUserId: 'u1',
      toUserId: 'u2',
      amountMinor: 900,
      settlementDate: '2026-06-01',
      note: 'cash',
    );
  }

  UpdateSettlementRequest updateSettlementReq({int baseVersion = 2}) {
    return UpdateSettlementRequest(
      groupId: 'g1',
      fromUserId: 'u2',
      toUserId: 'u1',
      amountMinor: 700,
      settlementDate: '2026-06-02',
      baseVersion: baseVersion,
    );
  }

  CreateCommentRequest createCommentReq({String id = 'c2'}) {
    return CreateCommentRequest(id: id, body: 'Hello');
  }

  UpdateCommentRequest updateCommentReq({int baseVersion = 2}) {
    return const UpdateCommentRequest(body: 'Edited', baseVersion: 2);
  }

  group('MutationWriter method table: local row + outbox row', () {
    final cases =
        <
          ({
            String name,
            Future<void> Function() run,
            String scopeKey,
            String entityType,
            String entityId,
            String? groupId,
            String op,
            int? baseVersion,
            Map<String, dynamic>? payload,
          })
        >[
          (
            name: 'upsertProfile',
            run: () => writer.upsertProfile(updateMeReq()),
            scopeKey: 'profile:u1',
            entityType: 'profile',
            entityId: 'u1',
            groupId: null,
            op: 'update',
            baseVersion: 3,
            payload: updateMeReq().toJson(),
          ),
          (
            name: 'createGroup',
            run: () => writer.createGroup(createGroupReq()),
            scopeKey: 'group:g2',
            entityType: 'group',
            entityId: 'g2',
            groupId: 'g2',
            op: 'create',
            baseVersion: null,
            payload: createGroupReq().toJson(),
          ),
          (
            name: 'updateGroup',
            run: () => writer.updateGroup('g1', updateGroupReq()),
            scopeKey: 'group:g1',
            entityType: 'group',
            entityId: 'g1',
            groupId: 'g1',
            op: 'update',
            baseVersion: 2,
            payload: updateGroupReq().toJson(),
          ),
          (
            name: 'deleteGroup',
            run: () => writer.deleteGroup('g1', 2),
            scopeKey: 'group:g1',
            entityType: 'group',
            entityId: 'g1',
            groupId: 'g1',
            op: 'delete',
            baseVersion: 2,
            payload: null,
          ),
          (
            name: 'addMember',
            run: () => writer.addMember('g1', 'u3'),
            scopeKey: 'group_member_add:g1:u3',
            entityType: 'group_member',
            entityId: 'u3',
            groupId: 'g1',
            op: 'create',
            baseVersion: null,
            payload: {'user_id': 'u3'},
          ),
          (
            name: 'setMuted',
            run: () => writer.setMuted('g1', true),
            scopeKey: 'group_member_mute:g1:u1',
            entityType: 'group_member',
            entityId: 'u1',
            groupId: 'g1',
            op: 'update',
            baseVersion: null,
            payload: {'muted': true},
          ),
          (
            name: 'leaveGroup',
            run: () => writer.leaveGroup('g1'),
            scopeKey: 'group_member_remove:g1:u1',
            entityType: 'group_member',
            entityId: 'u1',
            groupId: 'g1',
            op: 'delete',
            baseVersion: null,
            payload: null,
          ),
          (
            name: 'removeMember',
            run: () => writer.removeMember('g1', 'u2'),
            scopeKey: 'group_member_remove:g1:u2',
            entityType: 'group_member',
            entityId: 'u2',
            groupId: 'g1',
            op: 'delete',
            baseVersion: null,
            payload: null,
          ),
          (
            name: 'createExpense',
            run: () => writer.createExpense(createExpenseReq()),
            scopeKey: 'expense:g1:e2',
            entityType: 'expense',
            entityId: 'e2',
            groupId: 'g1',
            op: 'create',
            baseVersion: null,
            payload: createExpenseReq().toJson(),
          ),
          (
            name: 'updateExpense',
            run: () => writer.updateExpense('e1', updateExpenseReq()),
            scopeKey: 'expense:g1:e1',
            entityType: 'expense',
            entityId: 'e1',
            groupId: 'g1',
            op: 'update',
            baseVersion: 2,
            payload: updateExpenseReq().toJson(),
          ),
          (
            name: 'deleteExpense',
            run: () => writer.deleteExpense('e1', 2),
            scopeKey: 'expense:g1:e1',
            entityType: 'expense',
            entityId: 'e1',
            groupId: 'g1',
            op: 'delete',
            baseVersion: 2,
            payload: null,
          ),
          (
            name: 'createSettlement',
            run: () => writer.createSettlement(createSettlementReq()),
            scopeKey: 'settlement:g1:s2',
            entityType: 'settlement',
            entityId: 's2',
            groupId: 'g1',
            op: 'create',
            baseVersion: null,
            payload: createSettlementReq().toJson(),
          ),
          (
            name: 'updateSettlement',
            run: () => writer.updateSettlement('s1', updateSettlementReq()),
            scopeKey: 'settlement:g1:s1',
            entityType: 'settlement',
            entityId: 's1',
            groupId: 'g1',
            op: 'update',
            baseVersion: 2,
            payload: updateSettlementReq().toJson(),
          ),
          (
            name: 'deleteSettlement',
            run: () => writer.deleteSettlement('s1', 2),
            scopeKey: 'settlement:g1:s1',
            entityType: 'settlement',
            entityId: 's1',
            groupId: 'g1',
            op: 'delete',
            baseVersion: 2,
            payload: null,
          ),
          (
            name: 'createComment',
            run: () => writer.createComment('e1', createCommentReq()),
            scopeKey: 'comment:g1:c2',
            entityType: 'comment',
            entityId: 'c2',
            groupId: 'g1',
            op: 'create',
            baseVersion: null,
            payload: createCommentReq().toJson(),
          ),
          (
            name: 'updateComment',
            run: () => writer.updateComment('c1', updateCommentReq()),
            scopeKey: 'comment:g1:c1',
            entityType: 'comment',
            entityId: 'c1',
            groupId: 'g1',
            op: 'update',
            baseVersion: 2,
            payload: updateCommentReq().toJson(),
          ),
          (
            name: 'deleteComment',
            run: () => writer.deleteComment('c1', 2),
            scopeKey: 'comment:g1:c1',
            entityType: 'comment',
            entityId: 'c1',
            groupId: 'g1',
            op: 'delete',
            baseVersion: 2,
            payload: null,
          ),
        ];

    for (final testCase in cases) {
      test(testCase.name, () async {
        await testCase.run();

        final row = await onlyOutbox();
        expect(row.scopeKey, testCase.scopeKey);
        expect(row.entityType, testCase.entityType);
        expect(row.entityId, testCase.entityId);
        expect(row.groupId, testCase.groupId);
        expect(row.op, testCase.op);
        expect(row.baseVersion, testCase.baseVersion);
        expect(row.localSeq, 1);
        expect(row.opId, isNotEmpty);
        expect(row.attempts, 0);
        expect(row.inFlight, isFalse);
        expect(row.inFlightOpId, isNull);
        if (testCase.payload == null) {
          expect(row.payload, isNull);
        } else {
          expect(jsonDecode(row.payload!), testCase.payload);
        }
        expect(kicks, 1);
      });
    }
  });

  group('local optimistic rows', () {
    test(
      'upsertProfile updates local profile fields and keeps version',
      () async {
        await writer.upsertProfile(updateMeReq());
        final profile = await db.profilesDao.getProfile('u1');
        expect(profile!.displayName, 'Ava Updated');
        expect(profile.avatarColor, 4);
        expect(profile.locale, 'es');
        expect(profile.notificationPrefs, jsonEncode(testPrefs.toJson()));
        expect(profile.email, 'u1@example.com');
        expect(profile.serverVersion, 3);
        expect(profile.updatedAt.toUtc(), testNow);
      },
    );

    test(
      'createGroup creates group version 1 and owner membership version 1',
      () async {
        await writer.createGroup(createGroupReq());
        final group = await db.groupsDao.getGroup('g2');
        expect(group, isNotNull);
        expect(group!.name, 'New Trip');
        expect(group.currency, 'USD');
        expect(group.createdBy, 'u1');
        expect(group.serverVersion, 1);
        expect(group.deleted, isFalse);
        expect(group.updatedAt.toUtc(), testNow);

        final owner = await db.groupMembersDao.getMember('g2', 'u1');
        expect(owner, isNotNull);
        expect(owner!.role, 'owner');
        expect(owner.muted, isFalse);
        expect(owner.leftAt, isNull);
        expect(owner.joinedAt.toUtc(), testNow);
        expect(owner.serverVersion, 1);
        expect(owner.updatedAt.toUtc(), testNow);
      },
    );

    test('updateGroup updates local fields and keeps serverVersion', () async {
      await writer.updateGroup('g1', updateGroupReq());
      final group = await db.groupsDao.getGroup('g1');
      expect(group!.name, 'Updated Trip');
      expect(group.currency, 'GBP');
      expect(group.icon, 'star');
      expect(group.color, 4);
      expect(group.simplifyDebts, isFalse);
      expect(group.createdBy, 'u1');
      expect(group.serverVersion, 2);
      expect(group.updatedAt.toUtc(), testNow);
    });

    test('deleteGroup tombstones local group', () async {
      await writer.deleteGroup('g1', 2);
      final row = await (db.select(
        db.groups,
      )..where((table) => table.id.equals('g1'))).getSingle();
      expect(row.deleted, isTrue);
      expect(row.serverVersion, 2);
      expect(row.updatedAt.toUtc(), testNow);
    });

    test(
      'deleteGroup on unsent create removes local group, membership and outbox',
      () async {
        await writer.createGroup(createGroupReq());
        expect(kicks, 1);
        await writer.deleteGroup('g2', 1);

        expect(await db.groupsDao.getGroup('g2'), isNull);
        expect(await db.groupMembersDao.getMember('g2', 'u1'), isNull);
        expect(await db.outboxDao.get('group:g2'), isNull);
        expect(kicks, 1);
      },
    );

    test(
      'addMember inserts active membership and reactivates left member',
      () async {
        await writer.addMember('g1', 'u3');
        final added = await db.groupMembersDao.getMember('g1', 'u3');
        expect(added!.role, 'member');
        expect(added.muted, isFalse);
        expect(added.leftAt, isNull);
        expect(added.serverVersion, 1);
        expect(added.joinedAt.toUtc(), testNow);

        await seedMember(
          db,
          userId: 'u4',
          muted: true,
          leftAt: testNow.subtract(const Duration(days: 1)),
          version: 4,
        );
        await writer.addMember('g1', 'u4');
        final reactivated = await db.groupMembersDao.getMember('g1', 'u4');
        expect(reactivated!.role, 'member');
        expect(reactivated.muted, isFalse);
        expect(reactivated.leftAt, isNull);
        expect(reactivated.serverVersion, 4);
      },
    );

    test('setMuted updates own membership immediately', () async {
      await writer.setMuted('g1', true);
      final member = await db.groupMembersDao.getMember('g1', 'u1');
      expect(member!.muted, isTrue);
      expect(member.updatedAt.toUtc(), testNow);
      expect(member.leftAt, isNull);
    });

    test('leaveGroup and removeMember set leftAt immediately', () async {
      await writer.leaveGroup('g1');
      final own = await db.groupMembersDao.getMember('g1', 'u1');
      expect(own!.leftAt!.toUtc(), testNow);
      expect(own.updatedAt.toUtc(), testNow);

      await writer.removeMember('g1', 'u2');
      final removed = await db.groupMembersDao.getMember('g1', 'u2');
      expect(removed!.leftAt!.toUtc(), testNow);
      expect(removed.updatedAt.toUtc(), testNow);
    });

    test(
      'createExpense writes expense, payers and splits with group currency',
      () async {
        await writer.createExpense(createExpenseReq());
        final expense = await (db.select(
          db.expenses,
        )..where((table) => table.id.equals('e2'))).getSingle();
        expect(expense.groupId, 'g1');
        expect(expense.description, 'Lunch');
        expect(expense.amountMinor, 1500);
        expect(expense.currency, 'EUR');
        expect(expense.category, 'food_drink');
        expect(expense.expenseDate, '2026-06-01');
        expect(expense.notes, 'note');
        expect(expense.splitMode, 'equal');
        expect(expense.createdBy, 'u1');
        expect(expense.serverVersion, 1);
        expect(expense.updatedAt.toUtc(), testNow);

        final payers = await db.expensesDao.getPayers('e2');
        expect(payers.single.userId, 'u1');
        expect(payers.single.amountMinor, 1500);
        final splits = await db.expensesDao.getSplits('e2');
        expect(splits.map((row) => row.userId), ['u1', 'u2']);
        expect(splits.map((row) => row.amountMinor), [750, 750]);
      },
    );

    test('updateExpense replaces local fields, payers and splits', () async {
      await writer.updateExpense('e1', updateExpenseReq());
      final expense = await (db.select(
        db.expenses,
      )..where((table) => table.id.equals('e1'))).getSingle();
      expect(expense.description, 'Dinner edited');
      expect(expense.amountMinor, 3000);
      expect(expense.category, 'transport');
      expect(expense.expenseDate, '2026-06-02');
      expect(expense.notes, isNull);
      expect(expense.splitMode, 'exact');
      expect(expense.serverVersion, 2);
      expect(expense.updatedAt.toUtc(), testNow);

      final payers = await db.expensesDao.getPayers('e1');
      expect(payers.single.userId, 'u2');
      expect(payers.single.amountMinor, 3000);
      final splits = await db.expensesDao.getSplits('e1');
      expect(splits.map((row) => row.inputValue), [1, 2]);
    });

    test('deleteExpense tombstones local expense', () async {
      await writer.deleteExpense('e1', 2);
      final row = await (db.select(
        db.expenses,
      )..where((table) => table.id.equals('e1'))).getSingle();
      expect(row.deleted, isTrue);
      expect(row.serverVersion, 2);
      expect(row.updatedAt.toUtc(), testNow);
    });

    test(
      'deleteExpense on unsent create removes local rows and outbox',
      () async {
        await writer.createExpense(createExpenseReq());
        await writer.deleteExpense('e2', 1);
        expect(
          await (db.select(
            db.expenses,
          )..where((table) => table.id.equals('e2'))).getSingleOrNull(),
          isNull,
        );
        expect(await db.expensesDao.getPayers('e2'), isEmpty);
        expect(await db.expensesDao.getSplits('e2'), isEmpty);
        expect(await db.outboxDao.get('expense:g1:e2'), isNull);
      },
    );

    test(
      'createSettlement, updateSettlement and deleteSettlement local rows',
      () async {
        await writer.createSettlement(createSettlementReq());
        final created = await (db.select(
          db.settlements,
        )..where((table) => table.id.equals('s2'))).getSingle();
        expect(created.groupId, 'g1');
        expect(created.fromUserId, 'u1');
        expect(created.toUserId, 'u2');
        expect(created.amountMinor, 900);
        expect(created.currency, 'EUR');
        expect(created.settlementDate, '2026-06-01');
        expect(created.note, 'cash');
        expect(created.createdBy, 'u1');
        expect(created.serverVersion, 1);
        expect(created.updatedAt.toUtc(), testNow);

        await writer.updateSettlement('s1', updateSettlementReq());
        final updated = await (db.select(
          db.settlements,
        )..where((table) => table.id.equals('s1'))).getSingle();
        expect(updated.fromUserId, 'u2');
        expect(updated.toUserId, 'u1');
        expect(updated.amountMinor, 700);
        expect(updated.settlementDate, '2026-06-02');
        expect(updated.note, isNull);
        expect(updated.serverVersion, 2);
        expect(updated.updatedAt.toUtc(), testNow);

        await writer.deleteSettlement('s1', 2);
        final deleted = await (db.select(
          db.settlements,
        )..where((table) => table.id.equals('s1'))).getSingle();
        expect(deleted.deleted, isTrue);
        expect(deleted.serverVersion, 2);
        expect(deleted.updatedAt.toUtc(), testNow);
      },
    );

    test('delete on unsent settlement removes local row and outbox', () async {
      await writer.createSettlement(createSettlementReq());
      await writer.deleteSettlement('s2', 1);
      expect(
        await (db.select(
          db.settlements,
        )..where((table) => table.id.equals('s2'))).getSingleOrNull(),
        isNull,
      );
      expect(await db.outboxDao.get('settlement:g1:s2'), isNull);
    });

    test('createComment, updateComment and deleteComment local rows', () async {
      await writer.createComment('e1', createCommentReq());
      final created = await (db.select(
        db.comments,
      )..where((table) => table.id.equals('c2'))).getSingle();
      expect(created.groupId, 'g1');
      expect(created.expenseId, 'e1');
      expect(created.authorId, 'u1');
      expect(created.body, 'Hello');
      expect(created.serverVersion, 1);
      expect(created.createdAt.toUtc(), testNow);
      expect(created.updatedAt.toUtc(), testNow);

      await writer.updateComment('c1', updateCommentReq());
      final updated = await (db.select(
        db.comments,
      )..where((table) => table.id.equals('c1'))).getSingle();
      expect(updated.body, 'Edited');
      expect(updated.authorId, 'u1');
      expect(updated.expenseId, 'e1');
      expect(updated.serverVersion, 2);
      expect(updated.updatedAt.toUtc(), testNow);

      await writer.deleteComment('c1', 2);
      final deleted = await (db.select(
        db.comments,
      )..where((table) => table.id.equals('c1'))).getSingle();
      expect(deleted.deleted, isTrue);
      expect(deleted.serverVersion, 2);
      expect(deleted.updatedAt.toUtc(), testNow);
    });

    test('delete on unsent comment removes local row and outbox', () async {
      await writer.createComment('e1', createCommentReq());
      await writer.deleteComment('c2', 1);
      expect(
        await (db.select(
          db.comments,
        )..where((table) => table.id.equals('c2'))).getSingleOrNull(),
        isNull,
      );
      expect(await db.outboxDao.get('comment:g1:c2'), isNull);
    });

    test(
      'createSettlements writes all rows and outbox rows in one transaction',
      () async {
        await writer.createSettlements([
          createSettlementReq(),
          createSettlementReq(id: 's3'),
        ]);

        final rows = await db.select(db.settlements).get();
        expect(rows.map((row) => row.id).toSet(), {'s1', 's2', 's3'});
        final outbox = await db.outboxDao.getAll();
        expect(outbox.map((row) => row.scopeKey), [
          'settlement:g1:s2',
          'settlement:g1:s3',
        ]);
        expect(outbox.map((row) => row.localSeq), [1, 2]);
        expect(kicks, 1);
      },
    );

    test('createSettlements rolls back every row when one fails', () async {
      await expectLater(
        writer.createSettlements([
          createSettlementReq(),
          const CreateSettlementRequest(
            id: 's3',
            groupId: 'missing-group',
            fromUserId: 'u1',
            toUserId: 'u2',
            amountMinor: 100,
            settlementDate: '2026-06-01',
          ),
        ]),
        throwsStateError,
      );

      final rows = await db.select(db.settlements).get();
      expect(rows.map((row) => row.id), ['s1']);
      expect(await db.outboxDao.getAll(), isEmpty);
      expect(kicks, 0);
    });
  });

  group('coalescing and atomicity', () {
    test(
      'create then edit stays create with null baseVersion and fresh seq',
      () async {
        await writer.createGroup(createGroupReq());
        final first = await db.outboxDao.get('group:g2');
        await writer.updateGroup('g2', updateGroupReq(baseVersion: 1));
        final row = await db.outboxDao.get('group:g2');

        expect(row!.op, 'create');
        expect(row.baseVersion, isNull);
        expect(row.localSeq, greaterThan(first!.localSeq));
        expect(row.opId, isNot(first.opId));
        final payload = jsonDecode(row.payload!) as Map<String, dynamic>;
        expect(payload['id'], 'g2');
        expect(payload['name'], updateGroupReq().name);
        expect(payload['currency'], updateGroupReq().currency);
        expect(payload['icon'], updateGroupReq().icon);
        expect(payload['color'], updateGroupReq().color);
        expect(payload['simplify_debts'], updateGroupReq().simplifyDebts);
        expect(payload.containsKey('base_version'), isFalse);
        expect(kicks, 2);
      },
    );

    test('edit then edit preserves original baseVersion', () async {
      await writer.updateGroup('g1', updateGroupReq());
      final first = await db.outboxDao.get('group:g1');
      await writer.updateGroup(
        'g1',
        const UpdateGroupRequest(
          name: 'Again',
          currency: 'EUR',
          icon: 'plane',
          color: 2,
          simplifyDebts: true,
          baseVersion: 5,
        ),
      );
      final row = await db.outboxDao.get('group:g1');
      expect(row!.op, 'update');
      expect(row.baseVersion, 2);
      expect(row.localSeq, 2);
      expect(row.opId, isNot(first!.opId));
      expect(row.attempts, 0);
    });

    test(
      'rolls back local and outbox writes when outbox insert fails',
      () async {
        await db.customStatement(
          'CREATE TRIGGER fail_outbox BEFORE INSERT ON outbox '
          "BEGIN SELECT RAISE(ABORT, 'boom'); END;",
        );
        await expectLater(
          writer.createGroup(createGroupReq()),
          throwsA(isA<Exception>()),
        );
        expect(await db.groupsDao.getGroup('g2'), isNull);
        expect(await db.groupMembersDao.getMember('g2', 'u1'), isNull);
        expect(await db.outboxDao.getAll(), isEmpty);
        expect(kicks, 0);
      },
    );

    test('rolls back outbox write when local update fails', () async {
      await db.customStatement(
        'CREATE TRIGGER fail_group_update BEFORE UPDATE ON groups '
        "BEGIN SELECT RAISE(ABORT, 'boom'); END;",
      );
      await expectLater(
        writer.updateGroup('g1', updateGroupReq()),
        throwsA(isA<Exception>()),
      );
      final group = await db.groupsDao.getGroup('g1');
      expect(group!.name, 'Trip');
      expect(await db.outboxDao.getAll(), isEmpty);
      expect(kicks, 0);
    });

    test('rolls back outbox coalesce when local update fails', () async {
      await writer.updateGroup('g1', updateGroupReq());
      final before = await db.outboxDao.get('group:g1');
      await db.customStatement(
        'CREATE TRIGGER fail_group_update BEFORE UPDATE ON groups '
        "BEGIN SELECT RAISE(ABORT, 'boom'); END;",
      );
      await expectLater(
        writer.updateGroup(
          'g1',
          const UpdateGroupRequest(
            name: 'Again',
            currency: 'EUR',
            icon: 'plane',
            color: 2,
            simplifyDebts: true,
            baseVersion: 2,
          ),
        ),
        throwsA(isA<Exception>()),
      );
      final after = await db.outboxDao.get('group:g1');
      expect(after!.payload, before!.payload);
      expect(after.localSeq, before.localSeq);
      expect(after.opId, before.opId);
      expect((await db.groupsDao.getGroup('g1'))!.name, 'Updated Trip');
      expect(kicks, 1);
    });

    test(
      'createSettlements rolls back on induced Drift trigger failure',
      () async {
        await db.customStatement(
          'CREATE TRIGGER fail_settlement_s3 BEFORE INSERT ON settlements '
          "WHEN NEW.id = 's3' BEGIN SELECT RAISE(ABORT, 'boom'); END;",
        );
        await expectLater(
          writer.createSettlements([
            createSettlementReq(),
            createSettlementReq(id: 's3'),
          ]),
          throwsA(isA<Exception>()),
        );
        final rows = await db.select(db.settlements).get();
        expect(rows.map((row) => row.id), ['s1']);
        expect(await db.outboxDao.getAll(), isEmpty);
        expect(kicks, 0);
      },
    );
  });

  group('outbox model helpers', () {
    test('maps Drift rows including attempt snapshots', () async {
      await db.outboxDao.upsert(
        scopeKey: 'group:g9',
        entityType: 'group',
        entityId: 'g9',
        groupId: 'g9',
        op: 'update',
        payload: '{"name":"A"}',
        baseVersion: 3,
      );
      final plain = (await db.outboxDao.get('group:g9'))!.toOutboxEntry();
      expect(plain.op, OutboxOp.update);
      expect(plain.hasAttempt, isFalse);
      expect(plain.attempt, isNull);
      expect(plain.groupId, 'g9');
      expect(plain.baseVersion, 3);

      await db.outboxDao.markAttemptStarted('group:g9');
      final started = (await db.outboxDao.get('group:g9'))!.toOutboxEntry();
      expect(started.hasAttempt, isTrue);
      expect(started.attempt!.op, OutboxOp.update);
      expect(started.attempt!.payload, '{"name":"A"}');
      expect(started.attempt!.baseVersion, 3);
      expect(started.attempt!.opId, plain.opId);
      expect(started.attempt!.localSeq, plain.localSeq);
      expect(started.inFlight, isTrue);
    });

    test('parses every operation and rejects unknown values', () {
      expect(OutboxOp.parse('create'), OutboxOp.create);
      expect(OutboxOp.parse('update'), OutboxOp.update);
      expect(OutboxOp.parse('delete'), OutboxOp.delete);
      expect(() => OutboxOp.parse('bogus'), throwsStateError);
    });

    test('generates distinct UUIDv7 op ids', () {
      final first = generateOutboxOpId();
      final second = generateOutboxOpId();
      expect(first, isNot(second));
      expect(first, matches(RegExp('^[0-9a-f]{8}-[0-9a-f]{4}-7')));
      expect(second, matches(RegExp('^[0-9a-f]{8}-[0-9a-f]{4}-7')));
    });
  });
}
