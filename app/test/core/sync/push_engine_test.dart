import 'dart:async';
import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:teilo/core/api/api.dart' as api;
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/sync/conflict.dart';
import 'package:teilo/core/sync/group_snapshot_refresher.dart';
import 'package:teilo/core/sync/mutation_writer.dart';
import 'package:teilo/core/sync/push_engine.dart';
import 'package:teilo/core/sync/snapshot_loader.dart';
import 'package:teilo/features/common/presentation/notice_copy.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

import '../../support/fake_api.dart';
import '../../support/fake_clock.dart';
import '../database/database_test_utils.dart';
import 'sync_test_helpers.dart';

class _DelayedUpdateGroupApi extends FakeApi {
  final Completer<void> entered = Completer<void>();
  final Completer<void> release = Completer<void>();
  int updateGroupCalls = 0;

  @override
  Future<api.Group> updateGroup(
    String groupId,
    api.UpdateGroupRequest request, {
    api.IdempotencyKey? idempotencyKey,
    api.MutationContext? context,
  }) async {
    updateGroupCalls++;
    if (!entered.isCompleted) {
      entered.complete();
    }
    await release.future;
    return await super.updateGroup(
      groupId,
      request,
      idempotencyKey: idempotencyKey,
      context: context,
    );
  }
}

class _TwoPhaseUpdateGroupApi extends FakeApi {
  final Completer<void> firstEntered = Completer<void>();
  final Completer<void> firstRelease = Completer<void>();
  final Completer<void> secondEntered = Completer<void>();
  final Completer<void> secondRelease = Completer<void>();
  int updateGroupCalls = 0;

  @override
  Future<api.Group> updateGroup(
    String groupId,
    api.UpdateGroupRequest request, {
    api.IdempotencyKey? idempotencyKey,
    api.MutationContext? context,
  }) async {
    updateGroupCalls++;
    if (updateGroupCalls == 1) {
      if (!firstEntered.isCompleted) {
        firstEntered.complete();
      }
      await firstRelease.future;
    } else if (updateGroupCalls == 2) {
      if (!secondEntered.isCompleted) {
        secondEntered.complete();
      }
      await secondRelease.future;
    }
    return await super.updateGroup(
      groupId,
      request,
      idempotencyKey: idempotencyKey,
      context: context,
    );
  }
}

class _RacingUpdateGroupApi extends FakeApi {
  final Completer<void> entered = Completer<void>();
  final Completer<void> release = Completer<void>();
  void Function()? onBeforeReturn;
  int updateGroupCalls = 0;

  @override
  Future<api.Group> updateGroup(
    String groupId,
    api.UpdateGroupRequest request, {
    api.IdempotencyKey? idempotencyKey,
    api.MutationContext? context,
  }) async {
    updateGroupCalls++;
    if (updateGroupCalls == 1) {
      if (!entered.isCompleted) {
        entered.complete();
      }
      await release.future;
      onBeforeReturn?.call();
    }
    return await super.updateGroup(
      groupId,
      request,
      idempotencyKey: idempotencyKey,
      context: context,
    );
  }
}

class _RacingDatabase extends AppDatabase {
  new(super.e) : super.forTesting();

  Future<void> Function()? beforeNextTransaction;

  @override
  Future<T> transaction<T>(
    Future<T> Function() action, {
    bool requireNew = false,
  }) async {
    final hook = beforeNextTransaction;
    if (hook != null) {
      beforeNextTransaction = null;
      await hook();
    }
    return await super.transaction<T>(action, requireNew: requireNew);
  }
}

class _MappingExpectation {
  const new({
    required this.operation,
    required this.method,
    required this.path,
    required this.opId,
    this.query,
    this.body,
  });

  final String operation;
  final String method;
  final String path;
  final String opId;
  final Map<String, dynamic>? query;
  final Object? body;
}

class _MappingCase {
  const new({required this.name, required this.setup});

  final String name;
  final Future<_MappingExpectation> Function() setup;
}

api.UpdateMeRequest _updateMeReq() {
  return const api.UpdateMeRequest(
    displayName: 'Ava Updated',
    avatarColor: 4,
    locale: 'es',
    notificationPrefs: testPrefs,
    baseVersion: 3,
  );
}

api.CreateGroupRequest _createGroupReq() {
  return const api.CreateGroupRequest(
    id: 'g2',
    name: 'New Trip',
    currency: 'USD',
    icon: 'home',
    color: 3,
    simplifyDebts: true,
  );
}

api.UpdateGroupRequest _updateGroupReq({int baseVersion = 2}) {
  return api.UpdateGroupRequest(
    name: 'Updated Trip',
    currency: 'GBP',
    icon: 'star',
    color: 4,
    simplifyDebts: false,
    baseVersion: baseVersion,
  );
}

api.CreateExpenseRequest _createExpenseReq() {
  return const api.CreateExpenseRequest(
    id: 'e2',
    groupId: 'g1',
    description: 'Lunch',
    amountMinor: 1500,
    category: 'food_drink',
    expenseDate: '2026-06-01',
    splitMode: 'equal',
    notes: 'note',
    payers: [api.ExpensePayerInput(userId: 'u1', amountMinor: 1500)],
    splits: [
      api.ExpenseSplitInput(userId: 'u1', amountMinor: 750),
      api.ExpenseSplitInput(userId: 'u2', amountMinor: 750),
    ],
  );
}

api.UpdateExpenseRequest _updateExpenseReq({int baseVersion = 2}) {
  return api.UpdateExpenseRequest(
    groupId: 'g1',
    description: 'Dinner edited',
    amountMinor: 3000,
    category: 'transport',
    expenseDate: '2026-06-02',
    splitMode: 'exact',
    payers: const [api.ExpensePayerInput(userId: 'u2', amountMinor: 3000)],
    splits: const [
      api.ExpenseSplitInput(userId: 'u1', amountMinor: 1000, inputValue: 1),
      api.ExpenseSplitInput(userId: 'u2', amountMinor: 2000, inputValue: 2),
    ],
    baseVersion: baseVersion,
  );
}

api.CreateSettlementRequest _createSettlementReq({String id = 's2'}) {
  return api.CreateSettlementRequest(
    id: id,
    groupId: 'g1',
    fromUserId: 'u1',
    toUserId: 'u2',
    amountMinor: 900,
    settlementDate: '2026-06-01',
    note: 'cash',
  );
}

api.UpdateSettlementRequest _updateSettlementReq({int baseVersion = 2}) {
  return api.UpdateSettlementRequest(
    groupId: 'g1',
    fromUserId: 'u2',
    toUserId: 'u1',
    amountMinor: 700,
    settlementDate: '2026-06-02',
    baseVersion: baseVersion,
  );
}

api.CreateCommentRequest _createCommentReq({String id = 'c2'}) {
  return api.CreateCommentRequest(id: id, body: 'Hello');
}

api.UpdateCommentRequest _updateCommentReq({int baseVersion = 2}) {
  return api.UpdateCommentRequest(body: 'Edited', baseVersion: baseVersion);
}

api.ApiFailure _problemFailure({
  required int status,
  required String code,
  String? actorId,
  int? currentVersion,
  bool? currentDeleted,
}) {
  final problem = api.Problem(
    type: 'https://teilo.app/problems/$code',
    title: 'Failure',
    status: status,
    code: code,
    actorId: actorId,
    currentVersion: currentVersion,
    currentDeleted: currentDeleted,
  );
  return switch (status) {
    409 => api.ConflictFailure(
      problem: problem,
      actorId: actorId,
      currentVersion: currentVersion,
      currentDeleted: currentDeleted,
    ),
    422 => api.ValidationFailure(problem: problem),
    _ => throw StateError('unsupported status'),
  };
}

void main() {
  late AppDatabase db;
  late FakeClock clock;
  late FakeApi fakeApi;
  late FakeGroupSnapshotRefresher refresher;
  late MutationWriter writer;
  late List<NoticeEvent> notices;
  late int authCalls;

  PushEngine makeEngine() {
    return PushEngine(
      db: db,
      api: fakeApi,
      userId: 'u1',
      clock: clock,
      refresher: refresher,
      onNotice: notices.add,
      onAuthRequired: () async {
        authCalls++;
      },
    );
  }

  Future<OutboxData> onlyRow([String? scopeKey]) async {
    final rows = await db.outboxDao.getAll();
    expect(rows, hasLength(1));
    if (scopeKey != null) {
      expect(rows.single.scopeKey, scopeKey);
    }
    return rows.single;
  }

  setUp(() async {
    db = openTestDatabase();
    clock = FakeClock(initialTime: testNow);
    fakeApi = FakeApi();
    refresher = FakeGroupSnapshotRefresher();
    notices = <NoticeEvent>[];
    authCalls = 0;
    writer = MutationWriter(
      db: db,
      userId: 'u1',
      clock: clock,
      kickSync: () {},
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

  group('PushEngine endpoint/op table', () {
    final cases = <_MappingCase>[
      _MappingCase(
        name: 'profile update -> PATCH /v1/me',
        setup: () async {
          final req = _updateMeReq();
          await writer.upsertProfile(req);
          final row = await onlyRow();
          fakeApi.enqueueResult('updateMe', testProfile(version: 4));
          return _MappingExpectation(
            operation: 'updateMe',
            method: 'PATCH',
            path: '/v1/me',
            body: req,
            opId: row.opId,
          );
        },
      ),
      _MappingCase(
        name: 'group create -> POST /v1/groups',
        setup: () async {
          final req = _createGroupReq();
          await writer.createGroup(req);
          final row = await onlyRow();
          fakeApi.enqueueResult('createGroup', testGroupDto(id: 'g2'));
          return _MappingExpectation(
            operation: 'createGroup',
            method: 'POST',
            path: '/v1/groups',
            body: req,
            opId: row.opId,
          );
        },
      ),
      _MappingCase(
        name: 'group update -> PATCH /v1/groups/{id}',
        setup: () async {
          final req = _updateGroupReq();
          await writer.updateGroup('g1', req);
          final row = await onlyRow();
          fakeApi.enqueueResult('updateGroup', testGroupDto(version: 3));
          return _MappingExpectation(
            operation: 'updateGroup',
            method: 'PATCH',
            path: '/v1/groups/g1',
            body: req,
            opId: row.opId,
          );
        },
      ),
      _MappingCase(
        name: 'group delete -> DELETE /v1/groups/{id}?base_version=',
        setup: () async {
          await writer.deleteGroup('g1', 2);
          final row = await onlyRow();
          fakeApi.enqueueResult(
            'deleteGroup',
            testDeletedDto(id: 'g1', version: 3),
          );
          return _MappingExpectation(
            operation: 'deleteGroup',
            method: 'DELETE',
            path: '/v1/groups/g1',
            query: {'base_version': 2},
            opId: row.opId,
          );
        },
      ),
      _MappingCase(
        name: 'group_member_add -> POST /v1/groups/{gid}/members',
        setup: () async {
          await writer.addMember('g1', 'u3');
          final row = await onlyRow();
          fakeApi.enqueueResult(
            'addGroupMember',
            testMemberDto(userId: 'u3', role: 'member'),
          );
          return _MappingExpectation(
            operation: 'addGroupMember',
            method: 'POST',
            path: '/v1/groups/g1/members',
            body: {'user_id': 'u3'},
            opId: row.opId,
          );
        },
      ),
      _MappingCase(
        name: 'group_member_mute -> PATCH /v1/groups/{gid}/members/me',
        setup: () async {
          await writer.setMuted('g1', true);
          final row = await onlyRow();
          fakeApi.enqueueResult(
            'setMyMuted',
            testMemberDto(muted: true, version: 3),
          );
          return _MappingExpectation(
            operation: 'setMyMuted',
            method: 'PATCH',
            path: '/v1/groups/g1/members/me',
            body: {'muted': true},
            opId: row.opId,
          );
        },
      ),
      _MappingCase(
        name: 'group_member_remove -> DELETE /v1/groups/{gid}/members/{uid}',
        setup: () async {
          await writer.removeMember('g1', 'u2');
          final row = await onlyRow();
          fakeApi.enqueueResult('removeGroupMember', testDeletedDto(id: 'u2'));
          return _MappingExpectation(
            operation: 'removeGroupMember',
            method: 'DELETE',
            path: '/v1/groups/g1/members/u2',
            opId: row.opId,
          );
        },
      ),
      _MappingCase(
        name: 'leaveGroup -> DELETE own member id',
        setup: () async {
          await writer.leaveGroup('g1');
          final row = await onlyRow();
          fakeApi.enqueueResult(
            'removeGroupMember',
            testDeletedDto(id: 'u1', version: 3),
          );
          return _MappingExpectation(
            operation: 'removeGroupMember',
            method: 'DELETE',
            path: '/v1/groups/g1/members/u1',
            opId: row.opId,
          );
        },
      ),
      _MappingCase(
        name: 'expense create -> POST /v1/expenses',
        setup: () async {
          final req = _createExpenseReq();
          await writer.createExpense(req);
          final row = await onlyRow();
          fakeApi.enqueueResult('createExpense', testExpenseDto(id: 'e2'));
          return _MappingExpectation(
            operation: 'createExpense',
            method: 'POST',
            path: '/v1/expenses',
            body: req,
            opId: row.opId,
          );
        },
      ),
      _MappingCase(
        name: 'expense update -> PATCH /v1/expenses/{id}',
        setup: () async {
          final req = _updateExpenseReq();
          await writer.updateExpense('e1', req);
          final row = await onlyRow();
          fakeApi.enqueueResult('updateExpense', testExpenseDto(version: 3));
          return _MappingExpectation(
            operation: 'updateExpense',
            method: 'PATCH',
            path: '/v1/expenses/e1',
            body: req,
            opId: row.opId,
          );
        },
      ),
      _MappingCase(
        name: 'expense delete -> DELETE /v1/expenses/{id}?base_version=',
        setup: () async {
          await writer.deleteExpense('e1', 2);
          final row = await onlyRow();
          fakeApi.enqueueResult('deleteExpense', testDeletedDto(version: 3));
          return _MappingExpectation(
            operation: 'deleteExpense',
            method: 'DELETE',
            path: '/v1/expenses/e1',
            query: {'base_version': 2},
            opId: row.opId,
          );
        },
      ),
      _MappingCase(
        name: 'settlement create -> POST /v1/settlements',
        setup: () async {
          final req = _createSettlementReq();
          await writer.createSettlement(req);
          final row = await onlyRow();
          fakeApi.enqueueResult(
            'createSettlement',
            testSettlementDto(id: 's2'),
          );
          return _MappingExpectation(
            operation: 'createSettlement',
            method: 'POST',
            path: '/v1/settlements',
            body: req,
            opId: row.opId,
          );
        },
      ),
      _MappingCase(
        name: 'settlement update -> PATCH /v1/settlements/{id}',
        setup: () async {
          final req = _updateSettlementReq();
          await writer.updateSettlement('s1', req);
          final row = await onlyRow();
          fakeApi.enqueueResult(
            'updateSettlement',
            testSettlementDto(version: 3),
          );
          return _MappingExpectation(
            operation: 'updateSettlement',
            method: 'PATCH',
            path: '/v1/settlements/s1',
            body: req,
            opId: row.opId,
          );
        },
      ),
      _MappingCase(
        name: 'settlement delete -> DELETE /v1/settlements/{id}?base_version=',
        setup: () async {
          await writer.deleteSettlement('s1', 2);
          final row = await onlyRow();
          fakeApi.enqueueResult(
            'deleteSettlement',
            testDeletedDto(id: 's1', version: 3),
          );
          return _MappingExpectation(
            operation: 'deleteSettlement',
            method: 'DELETE',
            path: '/v1/settlements/s1',
            query: {'base_version': 2},
            opId: row.opId,
          );
        },
      ),
      _MappingCase(
        name: 'comment create -> POST /v1/expenses/{expenseId}/comments',
        setup: () async {
          final req = _createCommentReq();
          await writer.createComment('e1', req);
          final row = await onlyRow();
          fakeApi.enqueueResult('createComment', testCommentDto(id: 'c2'));
          return _MappingExpectation(
            operation: 'createComment',
            method: 'POST',
            path: '/v1/expenses/e1/comments',
            body: req,
            opId: row.opId,
          );
        },
      ),
      _MappingCase(
        name: 'comment update -> PATCH /v1/comments/{id}',
        setup: () async {
          final req = _updateCommentReq();
          await writer.updateComment('c1', req);
          final row = await onlyRow();
          fakeApi.enqueueResult('updateComment', testCommentDto(version: 3));
          return _MappingExpectation(
            operation: 'updateComment',
            method: 'PATCH',
            path: '/v1/comments/c1',
            body: req,
            opId: row.opId,
          );
        },
      ),
      _MappingCase(
        name: 'comment delete -> DELETE /v1/comments/{id}?base_version=',
        setup: () async {
          await writer.deleteComment('c1', 2);
          final row = await onlyRow();
          fakeApi.enqueueResult(
            'deleteComment',
            testDeletedDto(id: 'c1', version: 3),
          );
          return _MappingExpectation(
            operation: 'deleteComment',
            method: 'DELETE',
            path: '/v1/comments/c1',
            query: {'base_version': 2},
            opId: row.opId,
          );
        },
      ),
    ];

    for (final testCase in cases) {
      test(testCase.name, () async {
        final expectation = await testCase.setup();
        final engine = makeEngine();
        await engine.drain();

        expect(fakeApi.calls, hasLength(1));
        final call = fakeApi.calls.single;
        expect(call.operation, expectation.operation);
        expect(call.method, expectation.method);
        expect(call.path, expectation.path);
        expect(call.query, expectation.query);
        expect(call.body, expectation.body);
        expect(call.idempotencyKey, expectation.opId);
        expect(call.context?.idempotencyKey, expectation.opId);
        expect(await db.outboxDao.getAll(), isEmpty);
      });
    }
  });

  group('success and idempotency', () {
    test('applies returned server entity version and clears outbox', () async {
      await writer.updateGroup('g1', _updateGroupReq());
      fakeApi.enqueueResult(
        'updateGroup',
        testGroupDto(version: 5, name: 'Server Name'),
      );

      await makeEngine().drain();

      final group = await db.groupsDao.getGroup('g1');
      expect(group!.name, 'Server Name');
      expect(group.currency, 'EUR');
      expect(group.serverVersion, 5);
      expect(group.updatedAt.toUtc(), DateTime.utc(2026, 1, 3, 3, 4, 5));
      expect(await db.outboxDao.getAll(), isEmpty);
    });

    test(
      'retry reuses the exact attempt snapshot key and clears on success',
      () async {
        final req = _updateExpenseReq();
        await writer.updateExpense('e1', req);
        final initial = await onlyRow();
        final initialKey = initial.opId;

        fakeApi.enqueueError('updateExpense', const api.NetworkFailure());
        await makeEngine().drain();

        final failed = await onlyRow();
        expect(failed.attempts, 1);
        expect(
          failed.nextAttemptAt!.toUtc(),
          testNow.add(const Duration(seconds: 2)),
        );
        expect(failed.inFlight, isFalse);
        expect(failed.inFlightOpId, initialKey);
        expect(fakeApi.calls, hasLength(1));
        expect(fakeApi.calls.single.idempotencyKey, initialKey);

        clock.advance(const Duration(seconds: 1));
        await makeEngine().drain();
        expect(fakeApi.calls, hasLength(1));

        clock.advance(const Duration(seconds: 1));
        fakeApi.enqueueResult(
          'updateExpense',
          testExpenseDto(version: 3, description: 'Server'),
        );
        await makeEngine().drain();

        expect(fakeApi.calls, hasLength(2));
        expect(fakeApi.calls[1].idempotencyKey, initialKey);
        expect(fakeApi.calls[1].body, req);
        expect(await db.outboxDao.getAll(), isEmpty);
        final expense = await (db.select(
          db.expenses,
        )..where((table) => table.id.equals('e1'))).getSingle();
        expect(expense.description, 'Server');
        expect(expense.serverVersion, 3);
      },
    );

    test(
      'timed-out create replays attempt key then sends newer edit',
      () async {
        await writer.createExpense(_createExpenseReq());
        final created = await onlyRow('expense:g1:e2');
        final firstKey = created.opId;

        fakeApi.enqueueError('createExpense', const api.TimeoutFailure());
        await makeEngine().drain();
        final failed = await onlyRow('expense:g1:e2');
        expect(failed.inFlightOpId, firstKey);
        expect(failed.attempts, 1);

        const editReq = api.UpdateExpenseRequest(
          groupId: 'g1',
          description: 'Lunch edited',
          amountMinor: 1500,
          category: 'food_drink',
          expenseDate: '2026-06-01',
          splitMode: 'equal',
          payers: [api.ExpensePayerInput(userId: 'u1', amountMinor: 1500)],
          splits: [api.ExpenseSplitInput(userId: 'u1', amountMinor: 1500)],
          baseVersion: 1,
        );
        await writer.updateExpense('e2', editReq);
        final pending = await onlyRow('expense:g1:e2');
        final secondKey = pending.opId;
        expect(pending.localSeq, 2);
        expect(secondKey, isNot(firstKey));
        expect(pending.inFlightOpId, firstKey);
        expect(pending.op, 'create');
        expect(pending.baseVersion, isNull);

        clock.advance(const Duration(seconds: 2));
        fakeApi
          ..enqueueResult(
            'createExpense',
            testExpenseDto(id: 'e2', description: 'Lunch'),
          )
          ..enqueueResult(
            'updateExpense',
            testExpenseDto(id: 'e2', version: 2, description: 'Lunch edited'),
          );
        await makeEngine().drain();

        expect(fakeApi.calls.map((call) => call.operation), [
          'createExpense',
          'createExpense',
          'updateExpense',
        ]);
        expect(fakeApi.calls[1].idempotencyKey, firstKey);
        expect(fakeApi.calls[1].body, _createExpenseReq());
        expect(fakeApi.calls[2].idempotencyKey, secondKey);
        final updateBody = fakeApi.calls[2].body! as api.UpdateExpenseRequest;
        expect(updateBody.description, 'Lunch edited');
        expect(updateBody.baseVersion, 1);
        expect(await db.outboxDao.getAll(), isEmpty);
        final expense = await (db.select(
          db.expenses,
        )..where((table) => table.id.equals('e2'))).getSingle();
        expect(expense.serverVersion, 2);
        expect(expense.description, 'Lunch edited');
      },
    );

    test(
      'in-flight edit retains attempt snapshot and advances pending',
      () async {
        await writer.updateExpense('e1', _updateExpenseReq());
        final initial = await onlyRow('expense:g1:e1');
        final firstKey = initial.opId;

        fakeApi.enqueueError('updateExpense', const api.TimeoutFailure());
        await makeEngine().drain();

        const newerReq = api.UpdateExpenseRequest(
          groupId: 'g1',
          description: 'Newer',
          amountMinor: 3100,
          category: 'food_drink',
          expenseDate: '2026-06-03',
          splitMode: 'equal',
          payers: [api.ExpensePayerInput(userId: 'u1', amountMinor: 3100)],
          splits: [api.ExpenseSplitInput(userId: 'u1', amountMinor: 3100)],
          baseVersion: 2,
        );
        await writer.updateExpense('e1', newerReq);
        final afterEdit = await onlyRow('expense:g1:e1');
        expect(afterEdit.inFlightPayload, contains('Dinner edited'));
        expect(afterEdit.inFlightOpId, firstKey);
        expect(afterEdit.payload, contains('Newer'));
        expect(afterEdit.opId, isNot(firstKey));
        final secondKey = afterEdit.opId;
        expect(afterEdit.localSeq, 2);
        expect(afterEdit.attempts, 1);

        clock.advance(const Duration(seconds: 2));
        fakeApi
          ..enqueueResult(
            'updateExpense',
            testExpenseDto(version: 3, description: 'Dinner edited'),
          )
          ..enqueueResult(
            'updateExpense',
            testExpenseDto(version: 4, description: 'Newer'),
          );
        await makeEngine().drain();

        expect(fakeApi.calls.map((call) => call.operation), [
          'updateExpense',
          'updateExpense',
          'updateExpense',
        ]);
        expect(fakeApi.calls[1].idempotencyKey, firstKey);
        expect(fakeApi.calls[2].idempotencyKey, secondKey);
        final secondBody = fakeApi.calls[2].body! as api.UpdateExpenseRequest;
        expect(secondBody.description, 'Newer');
        expect(secondBody.baseVersion, 3);
        expect(await db.outboxDao.getAll(), isEmpty);
      },
    );

    test(
      'coalesced edit during in-flight request keeps newer payload, advances '
      'baseVersion and pushes with fresh key',
      () async {
        final delayed = _TwoPhaseUpdateGroupApi();
        final engine = PushEngine(
          db: db,
          api: delayed,
          userId: 'u1',
          clock: clock,
          refresher: refresher,
          onNotice: notices.add,
        );
        await writer.updateGroup('g1', _updateGroupReq());
        final initial = await onlyRow('group:g1');
        final firstKey = initial.opId;

        delayed.enqueueResult(
          'updateGroup',
          testGroupDto(
            name: 'Updated Trip',
            currency: 'GBP',
            icon: 'star',
            color: 4,
            simplifyDebts: false,
            version: 3,
          ),
        );
        final drain = engine.drain();
        await delayed.firstEntered.future;

        const newerReq = api.UpdateGroupRequest(
          name: 'Newer Edit',
          currency: 'JPY',
          icon: 'home',
          color: 2,
          simplifyDebts: true,
          baseVersion: 2,
        );
        await writer.updateGroup('g1', newerReq);
        final pending = await onlyRow('group:g1');
        final newerKey = pending.opId;
        expect(newerKey, isNot(firstKey));
        expect(pending.payload, contains('Newer Edit'));
        expect(pending.localSeq, 2);
        expect(pending.inFlightOpId, firstKey);
        expect((await db.groupsDao.getGroup('g1'))!.name, 'Newer Edit');
        expect((await db.groupsDao.getGroup('g1'))!.currency, 'JPY');

        delayed
          ..enqueueResult(
            'updateGroup',
            testGroupDto(
              name: 'Newer Edit',
              currency: 'JPY',
              icon: 'home',
              version: 4,
            ),
          )
          ..firstRelease.complete();
        await delayed.secondEntered.future;

        final retained = await onlyRow('group:g1');
        expect(retained.opId, newerKey);
        expect(retained.payload, contains('Newer Edit'));
        expect(retained.localSeq, 2);
        expect(retained.baseVersion, 3);
        expect(retained.inFlightOpId, newerKey);
        expect(retained.inFlightPayload, contains('Newer Edit'));
        expect(retained.inFlightBaseVersion, 3);
        final preserved = await db.groupsDao.getGroup('g1');
        expect(preserved!.name, 'Newer Edit');
        expect(preserved.currency, 'JPY');
        expect(preserved.serverVersion, 3);

        delayed.secondRelease.complete();
        await drain;

        expect(delayed.calls.map((call) => call.operation), [
          'updateGroup',
          'updateGroup',
        ]);
        expect(delayed.calls[0].idempotencyKey, firstKey);
        expect(delayed.calls[1].idempotencyKey, newerKey);
        final secondBody = delayed.calls[1].body! as api.UpdateGroupRequest;
        expect(secondBody.name, 'Newer Edit');
        expect(secondBody.currency, 'JPY');
        expect(secondBody.baseVersion, 3);
        expect(await db.outboxDao.getAll(), isEmpty);
        final finalGroup = await db.groupsDao.getGroup('g1');
        expect(finalGroup!.name, 'Newer Edit');
        expect(finalGroup.currency, 'JPY');
        expect(finalGroup.serverVersion, 4);
      },
    );

    test(
      'local edit arriving between success read and write is not lost',
      () async {
        final racingDb = _RacingDatabase(NativeDatabase.memory());
        addTearDown(racingDb.close);
        await seedProfile(racingDb);
        await seedGroup(racingDb, version: 2);
        await seedMember(racingDb, version: 2);
        final racingApi = _RacingUpdateGroupApi();
        final racingWriter = MutationWriter(
          db: racingDb,
          userId: 'u1',
          clock: clock,
          kickSync: () {},
        );
        final engine = PushEngine(
          db: racingDb,
          api: racingApi,
          userId: 'u1',
          clock: clock,
          refresher: refresher,
          onNotice: notices.add,
        );
        await racingWriter.updateGroup('g1', _updateGroupReq());
        final initial = (await racingDb.outboxDao.get('group:g1'))!;
        final firstKey = initial.opId;
        const newerReq = api.UpdateGroupRequest(
          name: 'Newer Edit',
          currency: 'JPY',
          icon: 'home',
          color: 2,
          simplifyDebts: true,
          baseVersion: 2,
        );
        racingApi
          ..enqueueResult(
            'updateGroup',
            testGroupDto(
              name: 'Updated Trip',
              currency: 'GBP',
              icon: 'star',
              color: 4,
              simplifyDebts: false,
              version: 3,
            ),
          )
          ..enqueueResult(
            'updateGroup',
            testGroupDto(
              name: 'Newer Edit',
              currency: 'JPY',
              icon: 'home',
              version: 4,
            ),
          )
          ..onBeforeReturn = () {
            racingDb.beforeNextTransaction = () async {
              await racingWriter.updateGroup('g1', newerReq);
            };
          };

        final drain = engine.drain();
        await racingApi.entered.future;
        racingApi.release.complete();
        await drain;

        expect(racingApi.calls, hasLength(2));
        expect(racingApi.calls[0].idempotencyKey, firstKey);
        expect(racingApi.calls[1].idempotencyKey, isNot(firstKey));
        final secondBody = racingApi.calls[1].body! as api.UpdateGroupRequest;
        expect(secondBody.name, 'Newer Edit');
        expect(secondBody.baseVersion, 3);
        expect(await racingDb.outboxDao.getAll(), isEmpty);
        final finalGroup = await racingDb.groupsDao.getGroup('g1');
        expect(finalGroup!.name, 'Newer Edit');
        expect(finalGroup.currency, 'JPY');
        expect(finalGroup.serverVersion, 4);
      },
    );

    test('restart recovery preserves snapshots and resends first', () async {
      await writer.updateExpense('e1', _updateExpenseReq());
      final initial = await onlyRow('expense:g1:e1');
      final firstKey = initial.opId;
      await db.outboxDao.markAttemptStarted('expense:g1:e1');
      await writer.updateExpense(
        'e1',
        const api.UpdateExpenseRequest(
          groupId: 'g1',
          description: 'After Crash',
          amountMinor: 3200,
          category: 'food_drink',
          expenseDate: '2026-06-04',
          splitMode: 'equal',
          payers: [api.ExpensePayerInput(userId: 'u1', amountMinor: 3200)],
          splits: [api.ExpenseSplitInput(userId: 'u1', amountMinor: 3200)],
          baseVersion: 2,
        ),
      );
      final beforeRestart = await onlyRow('expense:g1:e1');
      expect(beforeRestart.inFlight, isTrue);
      expect(beforeRestart.inFlightOpId, firstKey);
      expect(beforeRestart.inFlightPayload, contains('Dinner edited'));
      final newerKey = beforeRestart.opId;
      expect(newerKey, isNot(firstKey));

      await makeEngine().recoverFromRestart();
      final recovered = await onlyRow('expense:g1:e1');
      expect(recovered.inFlight, isFalse);
      expect(recovered.inFlightOpId, firstKey);
      expect(recovered.inFlightLocalSeq, 1);
      expect(recovered.payload, contains('After Crash'));
      expect(recovered.attempts, 0);

      fakeApi
        ..enqueueResult(
          'updateExpense',
          testExpenseDto(version: 3, description: 'Dinner edited'),
        )
        ..enqueueResult(
          'updateExpense',
          testExpenseDto(version: 4, description: 'After Crash'),
        );
      await makeEngine().drain();

      expect(fakeApi.calls.map((call) => call.idempotencyKey), [
        firstKey,
        newerKey,
      ]);
      final secondBody = fakeApi.calls[1].body! as api.UpdateExpenseRequest;
      expect(secondBody.baseVersion, 3);
      expect(await db.outboxDao.getAll(), isEmpty);
    });
  });

  group('ordering and coalescing', () {
    test(
      'stops drain on transient failure instead of skipping blocked head',
      () async {
        await writer.updateGroup('g1', _updateGroupReq());
        await writer.updateExpense('e1', _updateExpenseReq());
        fakeApi
          ..enqueueError(
            'updateGroup',
            const api.ServerFailure(statusCode: 500),
          )
          ..enqueueResult('updateExpense', testExpenseDto(version: 3));

        await makeEngine().drain();

        expect(fakeApi.calls.map((call) => call.operation), ['updateGroup']);
        final blocked = await db.outboxDao.get('group:g1');
        expect(blocked!.attempts, 1);
        expect(blocked.nextAttemptAt, isNotNull);

        clock.advance(const Duration(seconds: 1));
        await makeEngine().drain();
        expect(fakeApi.calls.map((call) => call.operation), ['updateGroup']);

        clock.advance(const Duration(seconds: 1));
        fakeApi.enqueueResult('updateGroup', testGroupDto(version: 3));
        await makeEngine().drain();

        expect(fakeApi.calls.map((call) => call.operation), [
          'updateGroup',
          'updateGroup',
          'updateExpense',
        ]);
        expect(await db.outboxDao.getAll(), isEmpty);
      },
    );

    test(
      'stops drain on rate limit instead of skipping blocked head',
      () async {
        await writer.updateGroup('g1', _updateGroupReq());
        await writer.updateExpense('e1', _updateExpenseReq());
        fakeApi
          ..enqueueError(
            'updateGroup',
            const api.RateLimitedFailure(retryAfter: Duration(seconds: 30)),
          )
          ..enqueueResult('updateExpense', testExpenseDto(version: 3));

        await makeEngine().drain();

        expect(fakeApi.calls.map((call) => call.operation), ['updateGroup']);

        clock.advance(const Duration(seconds: 30));
        fakeApi.enqueueResult('updateGroup', testGroupDto(version: 3));
        await makeEngine().drain();

        expect(fakeApi.calls.map((call) => call.operation), [
          'updateGroup',
          'updateGroup',
          'updateExpense',
        ]);
        expect(await db.outboxDao.getAll(), isEmpty);
      },
    );

    test('transient group create failure does not send dependent rows before '
        '404 membership rejection', () async {
      await writer.createGroup(_createGroupReq());
      await writer.createExpense(
        const api.CreateExpenseRequest(
          id: 'e9',
          groupId: 'g2',
          description: 'Snack',
          amountMinor: 100,
          category: 'food_drink',
          expenseDate: '2026-06-01',
          splitMode: 'equal',
          payers: [api.ExpensePayerInput(userId: 'u1', amountMinor: 100)],
          splits: [api.ExpenseSplitInput(userId: 'u1', amountMinor: 100)],
        ),
      );

      fakeApi.enqueueError(
        'createGroup',
        const api.ServerFailure(statusCode: 500),
      );
      await makeEngine().drain();
      expect(fakeApi.calls.map((call) => call.operation), ['createGroup']);
      expect(await db.outboxDao.getAll(), hasLength(2));

      clock.advance(const Duration(seconds: 2));
      fakeApi.enqueueError('createGroup', const api.MemberFailure());
      await makeEngine().drain();

      expect(fakeApi.calls.map((call) => call.operation), [
        'createGroup',
        'createGroup',
      ]);
      expect(await db.outboxDao.getAll(), isEmpty);
      final own = await db.groupMembersDao.getMember('g2', 'u1');
      expect(own!.leftAt, isNotNull);
      expect(notices.whereType<LeftGroupNotice>(), hasLength(1));
    });

    test(
      'drains in global localSeq order across entities and commands',
      () async {
        await writer.updateGroup('g1', _updateGroupReq());
        await writer.addMember('g1', 'u3');
        await writer.setMuted('g1', true);
        await writer.removeMember('g1', 'u3');
        await writer.updateExpense('e1', _updateExpenseReq());

        final rows = await db.outboxDao.getAll();
        expect(rows.map((row) => row.scopeKey), [
          'group:g1',
          'group_member_add:g1:u3',
          'group_member_mute:g1:u1',
          'group_member_remove:g1:u3',
          'expense:g1:e1',
        ]);
        expect(rows.map((row) => row.localSeq), [1, 2, 3, 4, 5]);

        fakeApi
          ..enqueueResult('updateGroup', testGroupDto(version: 3))
          ..enqueueResult(
            'addGroupMember',
            testMemberDto(userId: 'u3', role: 'member'),
          )
          ..enqueueResult('setMyMuted', testMemberDto(muted: true, version: 3))
          ..enqueueResult('removeGroupMember', testDeletedDto(id: 'u3'))
          ..enqueueResult('updateExpense', testExpenseDto(version: 3));

        await makeEngine().drain();

        expect(fakeApi.calls.map((call) => call.operation), [
          'updateGroup',
          'addGroupMember',
          'setMyMuted',
          'removeGroupMember',
          'updateExpense',
        ]);
        expect(fakeApi.calls.map((call) => call.idempotencyKey), [
          for (final row in rows) row.opId,
        ]);
      },
    );
  });

  group('backoff, rate limits and auth', () {
    test('transient failures follow 2, 5, 15, 30, 60 second backoff', () async {
      await writer.updateGroup('g1', _updateGroupReq());
      const delays = <int>[2, 5, 15, 30, 60, 60];
      for (var index = 0; index < delays.length; index++) {
        fakeApi.enqueueError('updateGroup', const api.NetworkFailure());
        await makeEngine().drain();
        final row = await onlyRow('group:g1');
        expect(row.attempts, index + 1);
        expect(
          row.nextAttemptAt!.toUtc(),
          clock.now().add(Duration(seconds: delays[index])),
        );
        final callsBefore = fakeApi.calls.length;
        clock.advance(Duration(seconds: delays[index] - 1));
        await makeEngine().drain();
        expect(fakeApi.calls.length, callsBefore);
        clock.advance(const Duration(seconds: 1));
      }
      fakeApi.enqueueResult('updateGroup', testGroupDto(version: 3));
      await makeEngine().drain();
      expect(await db.outboxDao.getAll(), isEmpty);
      expect(fakeApi.calls, hasLength(delays.length + 1));
    });

    test('429 keeps the row and honors Retry-After', () async {
      await writer.updateGroup('g1', _updateGroupReq());
      final row = await onlyRow('group:g1');
      fakeApi.enqueueError(
        'updateGroup',
        const api.RateLimitedFailure(retryAfter: Duration(seconds: 45)),
      );

      await makeEngine().drain();
      final after = await onlyRow('group:g1');
      expect(after.attempts, 1);
      expect(
        after.nextAttemptAt!.toUtc(),
        testNow.add(const Duration(seconds: 45)),
      );
      expect(after.inFlightOpId, row.opId);

      clock.advance(const Duration(seconds: 44));
      await makeEngine().drain();
      expect(fakeApi.calls, hasLength(1));

      clock.advance(const Duration(seconds: 1));
      fakeApi.enqueueResult('updateGroup', testGroupDto(version: 3));
      await makeEngine().drain();
      expect(fakeApi.calls, hasLength(2));
      expect(fakeApi.calls[1].idempotencyKey, row.opId);
      expect(await db.outboxDao.getAll(), isEmpty);
    });

    test('401 triggers auth recovery without dropping the row', () async {
      await writer.updateExpense('e1', _updateExpenseReq());
      final row = await onlyRow('expense:g1:e1');
      fakeApi.enqueueError('updateExpense', const api.AuthFailure());

      await makeEngine().drain();

      expect(authCalls, 1);
      final retained = await onlyRow('expense:g1:e1');
      expect(retained.opId, row.opId);
      expect(retained.payload, row.payload);
      expect(retained.inFlight, isFalse);
      expect(retained.inFlightOpId, row.opId);
      expect(retained.inFlightPayload, row.payload);
      expect(retained.attempts, 0);
      expect(fakeApi.calls, hasLength(1));

      fakeApi.enqueueResult('updateExpense', testExpenseDto(version: 3));
      await makeEngine().drain();
      expect(fakeApi.calls, hasLength(2));
      expect(fakeApi.calls[1].idempotencyKey, row.opId);
      expect(await db.outboxDao.getAll(), isEmpty);
    });
  });

  group('rejections and restore', () {
    test(
      '403 drops the row, emits a typed notice and refreshes group snapshot',
      () async {
        await writer.updateExpense('e1', _updateExpenseReq());
        fakeApi.enqueueError('updateExpense', const api.ForbiddenFailure());

        await makeEngine().drain();

        expect(await db.outboxDao.getAll(), isEmpty);
        expect(refresher.calls, ['g1']);
        final notice = notices.single as ForbiddenNotice;
        expect(notice.entityType, 'expense');
        expect(notice.groupId, 'g1');
        expect(notice.entityId, 'e1');
        expect(fakeApi.calls, hasLength(1));
      },
    );

    test(
      '403 on profile drops row and emits notice without snapshot refresh',
      () async {
        await writer.upsertProfile(_updateMeReq());
        fakeApi.enqueueError('updateMe', const api.ForbiddenFailure());

        await makeEngine().drain();

        expect(await db.outboxDao.getAll(), isEmpty);
        expect(refresher.calls, isEmpty);
        final notice = notices.single as ForbiddenNotice;
        expect(notice.entityType, 'profile');
        expect(notice.groupId, isNull);
      },
    );

    test(
      '409 drops row, refreshes snapshot without cursor, emits actor notice',
      () async {
        await db.localMetaDao.set(LocalMetaKeys.cursor, '100');
        await writer.updateExpense('e1', _updateExpenseReq());
        fakeApi.enqueueError(
          'updateExpense',
          _problemFailure(
            status: 409,
            code: 'conflict_version',
            actorId: 'u2',
            currentVersion: 5,
            currentDeleted: false,
          ),
        );

        await makeEngine().drain();

        expect(await db.outboxDao.getAll(), isEmpty);
        expect(refresher.calls, ['g1']);
        expect(await db.localMetaDao.get(LocalMetaKeys.cursor), '100');
        expect(await readResyncGroupIdsForTest(db), isEmpty);
        expect(fakeApi.calls.map((call) => call.operation), ['updateExpense']);
        final notice = notices.single as ConflictNotice;
        expect(notice.entityType, 'expense');
        expect(notice.actorUserId, 'u2');
        expect(notice.currentVersion, 5);
        expect(notice.currentDeleted, isFalse);
        expect(notice.groupId, 'g1');
        expect(notice.entityId, 'e1');
        expect(notice.toString(), isNot(contains('Ava')));
      },
    );

    test('422 restores group snapshot and emits validation notice', () async {
      await writer.updateSettlement('s1', _updateSettlementReq());
      fakeApi.enqueueError(
        'updateSettlement',
        _problemFailure(status: 422, code: 'validation_error'),
      );

      await makeEngine().drain();

      expect(await db.outboxDao.getAll(), isEmpty);
      expect(refresher.calls, ['g1']);
      final notice = notices.single as ValidationRejectedNotice;
      expect(notice.entityType, 'settlement');
      expect(notice.groupId, 'g1');
      expect(notice.entityId, 's1');
      expect(notice.problemCode, 'validation_error');
    });

    test(
      'real outbox 422 group_currency_locked preserves code for notice copy',
      () async {
        await writer.updateGroup('g1', _updateGroupReq());
        fakeApi.enqueueError(
          'updateGroup',
          _problemFailure(status: 422, code: 'group_currency_locked'),
        );

        await makeEngine().drain();

        expect(await db.outboxDao.getAll(), isEmpty);
        expect(refresher.calls, ['g1']);
        final notice = notices.single;
        expect(notice, isA<ValidationRejectedNotice>());
        final validation = notice as ValidationRejectedNotice;
        expect(validation.problemCode, 'group_currency_locked');
        expect(validation.entityType, 'group');
        expect(validation.groupId, 'g1');
        expect(validation.entityId, 'g1');
        final l10n = lookupAppLocalizations(const Locale('en'));
        expect(
          problemNoticeCopyForEvent(l10n, notice),
          "Currency can't change because expenses or payments exist.",
        );
        expect(notice.toString(), isNot(contains('Failure')));
      },
    );

    test('real outbox 409 balance_not_zero and group_not_empty keep codes on '
        'conflict notices', () async {
      final l10n = lookupAppLocalizations(const Locale('en'));
      await writer.removeMember('g1', 'u2');
      fakeApi.enqueueError(
        'removeGroupMember',
        _problemFailure(status: 409, code: 'balance_not_zero'),
      );

      await makeEngine().drain();

      expect(await db.outboxDao.getAll(), isEmpty);
      final balanceNotice = notices.single;
      expect(balanceNotice, isA<ConflictNotice>());
      final balanceConflict = balanceNotice as ConflictNotice;
      expect(balanceConflict.problemCode, 'balance_not_zero');
      expect(balanceConflict.entityType, 'group_member');
      expect(balanceConflict.groupId, 'g1');
      expect(balanceConflict.entityId, 'u2');
      expect(
        problemNoticeCopyForEvent(l10n, balanceNotice),
        'Settle this balance in this group first.',
      );

      notices.clear();
      await writer.deleteGroup('g1', 2);
      fakeApi.enqueueError(
        'deleteGroup',
        _problemFailure(status: 409, code: 'group_not_empty'),
      );

      await makeEngine().drain();

      expect(await db.outboxDao.getAll(), isEmpty);
      final deleteNotice = notices.single;
      expect(deleteNotice, isA<ConflictNotice>());
      final deleteConflict = deleteNotice as ConflictNotice;
      expect(deleteConflict.problemCode, 'group_not_empty');
      expect(deleteConflict.entityType, 'group');
      expect(deleteConflict.entityId, 'g1');
      expect(
        problemNoticeCopyForEvent(l10n, deleteNotice),
        "This group still has expenses or payments. It can't be deleted.",
      );
    });

    test(
      '422 on profile restores via getMe and applies server profile',
      () async {
        await writer.upsertProfile(_updateMeReq());
        fakeApi
          ..enqueueError(
            'updateMe',
            _problemFailure(status: 422, code: 'validation_error'),
          )
          ..enqueueResult(
            'getMe',
            testProfile(version: 5).copyWith(displayName: 'Server Name'),
          );

        await makeEngine().drain();

        expect(await db.outboxDao.getAll(), isEmpty);
        expect(refresher.calls, isEmpty);
        expect(fakeApi.calls.map((call) => call.operation), [
          'updateMe',
          'getMe',
        ]);
        final notice = notices.single as ValidationRejectedNotice;
        expect(notice.entityType, 'profile');
        final profile = await db.profilesDao.getProfile('u1');
        expect(profile!.displayName, 'Server Name');
        expect(profile.serverVersion, 5);
        expect(profile.updatedAt.toUtc(), DateTime.utc(2026, 1, 3, 3, 4, 5));
      },
    );

    test('409 on profile restores via getMe', () async {
      await writer.upsertProfile(_updateMeReq());
      fakeApi
        ..enqueueError(
          'updateMe',
          _problemFailure(
            status: 409,
            code: 'conflict_version',
            actorId: 'u2',
            currentVersion: 6,
            currentDeleted: false,
          ),
        )
        ..enqueueResult(
          'getMe',
          testProfile(version: 6).copyWith(displayName: 'Restored'),
        );

      await makeEngine().drain();

      final profile = await db.profilesDao.getProfile('u1');
      expect(profile!.displayName, 'Restored');
      expect(profile.serverVersion, 6);
      final notice = notices.single as ConflictNotice;
      expect(notice.entityType, 'profile');
      expect(notice.actorUserId, 'u2');
      expect(notice.currentVersion, 6);
      expect(await db.outboxDao.getAll(), isEmpty);
    });

    test(
      '404 not_member marks group left, drops all group rows, and emits notice',
      () async {
        await seedGroup(db, id: 'g2', version: 2);
        await seedMember(db, groupId: 'g2', version: 2);
        await addResyncGroupId(db, 'g1');
        await writer.updateGroup('g1', _updateGroupReq());
        await writer.setMuted('g1', true);
        await writer.updateGroup('g2', _updateGroupReq());

        fakeApi
          ..enqueueError('updateGroup', const api.MemberFailure())
          ..enqueueResult('updateGroup', testGroupDto(id: 'g2', version: 3));

        await makeEngine().drain();

        expect(await db.outboxDao.getAll(), isEmpty);
        expect(refresher.calls, ['g1']);
        final g1Own = await db.groupMembersDao.getMember('g1', 'u1');
        expect(g1Own!.leftAt!.toUtc(), testNow);
        final g1Other = await db.groupMembersDao.getMember('g1', 'u2');
        expect(g1Other!.leftAt, isNull);
        final g2Own = await db.groupMembersDao.getMember('g2', 'u1');
        expect(g2Own!.leftAt, isNull);
        final notice = notices.single as LeftGroupNotice;
        expect(notice.groupId, 'g1');
        expect(notice.entityType, 'group');
        expect(notice.entityId, 'g1');
        expect(await readResyncGroupIdsForTest(db), isEmpty);
        expect(fakeApi.calls.map((call) => call.operation), [
          'updateGroup',
          'updateGroup',
        ]);
      },
    );

    test(
      'local leaveGroup clears queued resync id and keeps history',
      () async {
        await addResyncGroupId(db, 'g1');

        await writer.leaveGroup('g1');

        expect(await readResyncGroupIdsForTest(db), isEmpty);
        final own = await db.groupMembersDao.getMember('g1', 'u1');
        expect(own!.leftAt, isNotNull);
        expect(await db.groupsDao.getGroup('g1'), isNotNull);
        expect(await db.expensesDao.getExpense('e1'), isNotNull);
      },
    );

    test(
      'drainResyncGroups skips locally left group and clears queue',
      () async {
        await db.groupMembersDao.markLeft(
          'g1',
          'u1',
          leftAt: testNow,
          updatedAt: testNow,
        );
        await addResyncGroupId(db, 'g1');

        await makeEngine().drainResyncGroups();

        expect(refresher.calls, isEmpty);
        expect(await readResyncGroupIdsForTest(db), isEmpty);
        final own = await db.groupMembersDao.getMember('g1', 'u1');
        expect(own!.leftAt, isNotNull);
        expect(await db.groupsDao.getGroup('g1'), isNotNull);
        expect(await db.expensesDao.getExpense('e1'), isNotNull);
      },
    );

    test(
      'delete already deleted succeeds quietly without notice or refresh',
      () async {
        await writer.deleteExpense('e1', 2);
        fakeApi.enqueueResult('deleteExpense', testDeletedDto(version: 3));

        await makeEngine().drain();

        expect(await db.outboxDao.getAll(), isEmpty);
        expect(notices, isEmpty);
        expect(refresher.calls, isEmpty);
        final expense = await (db.select(
          db.expenses,
        )..where((table) => table.id.equals('e1'))).getSingle();
        expect(expense.deleted, isTrue);
        expect(expense.serverVersion, 3);
      },
    );

    test(
      'terminal snapshot failure in rejection flow does not queue resync',
      () async {
        await writer.updateExpense('e1', _updateExpenseReq());
        refresher.failures.add(const api.MemberFailure());
        fakeApi.enqueueError(
          'updateExpense',
          _problemFailure(
            status: 409,
            code: 'conflict_version',
            actorId: 'u2',
            currentVersion: 5,
            currentDeleted: false,
          ),
        );

        await makeEngine().drain();

        expect(await db.outboxDao.getAll(), isEmpty);
        expect(refresher.calls, ['g1']);
        expect(await readResyncGroupIdsForTest(db), isEmpty);
        final own = await db.groupMembersDao.getMember('g1', 'u1');
        expect(own!.leftAt, isNotNull);
      },
    );

    test(
      'rejected local group create terminal snapshot leaves no ghost or resync',
      () async {
        final productionRefresher = ApiGroupSnapshotRefresher(
          db: db,
          loader: ApiSnapshotLoader(fakeApi),
          userId: 'u1',
        );
        final engine = PushEngine(
          db: db,
          api: fakeApi,
          userId: 'u1',
          clock: clock,
          refresher: productionRefresher,
          onNotice: notices.add,
        );
        await writer.createGroup(_createGroupReq());
        await writer.createExpense(
          const api.CreateExpenseRequest(
            id: 'e9',
            groupId: 'g2',
            description: 'Snack',
            amountMinor: 100,
            category: 'food_drink',
            expenseDate: '2026-06-01',
            splitMode: 'equal',
            payers: [api.ExpensePayerInput(userId: 'u1', amountMinor: 100)],
            splits: [api.ExpenseSplitInput(userId: 'u1', amountMinor: 100)],
          ),
        );
        fakeApi
          ..enqueueError(
            'createGroup',
            _problemFailure(status: 422, code: 'validation_error'),
          )
          ..enqueueError('groupSnapshot', const api.MemberFailure());

        await engine.drain();

        expect(fakeApi.calls.map((call) => call.operation), [
          'createGroup',
          'groupSnapshot',
        ]);
        expect(notices.single, isA<ValidationRejectedNotice>());
        expect(await db.outboxDao.getAll(), isEmpty);
        expect(await readResyncGroupIdsForTest(db), isEmpty);
        expect(await db.groupsDao.getGroup('g2'), isNull);
        expect(await db.groupMembersDao.getMember('g2', 'u1'), isNull);
        expect(
          await (db.select(
            db.expenses,
          )..where((row) => row.id.equals('e9'))).getSingleOrNull(),
          isNull,
        );

        await engine.drain();
        expect(fakeApi.calls.map((call) => call.operation), [
          'createGroup',
          'groupSnapshot',
        ]);
        expect(await readResyncGroupIdsForTest(db), isEmpty);
      },
    );

    test(
      'refresh failure queues resync_group_ids consumed on next sync',
      () async {
        await writer.updateExpense('e1', _updateExpenseReq());
        refresher.failures.add(const api.NetworkFailure());
        fakeApi.enqueueError(
          'updateExpense',
          _problemFailure(
            status: 409,
            code: 'conflict_version',
            actorId: 'u2',
            currentVersion: 5,
            currentDeleted: false,
          ),
        );

        await makeEngine().drain();

        expect(await db.outboxDao.getAll(), isEmpty);
        expect(refresher.calls, ['g1']);
        expect(await readResyncGroupIdsForTest(db), ['g1']);

        await makeEngine().drain();

        expect(refresher.calls, ['g1', 'g1']);
        expect(await readResyncGroupIdsForTest(db), isEmpty);
        expect(fakeApi.calls, hasLength(1));
      },
    );
  });

  group('fix round regressions', () {
    test('non-membership NotFound drops row and refreshes snapshot', () async {
      await writer.addMember('g1', 'u3');
      await writer.updateGroup('g1', _updateGroupReq());
      fakeApi
        ..enqueueError(
          'addGroupMember',
          const api.NotFoundFailure(code: 'not_found'),
        )
        ..enqueueResult('updateGroup', testGroupDto(version: 3));

      await makeEngine().drain();

      expect(await db.outboxDao.getAll(), isEmpty);
      expect(refresher.calls, ['g1']);
      final own = await db.groupMembersDao.getMember('g1', 'u1');
      expect(own!.leftAt, isNull);
      final notice = notices.single as NotFoundNotice;
      expect(notice.entityType, 'group_member');
      expect(notice.entityId, 'u3');
      expect(notice.groupId, 'g1');
      expect(notice.code, 'not_found');
      expect(notices.whereType<LeftGroupNotice>(), isEmpty);
      expect(fakeApi.calls.map((call) => call.operation), [
        'addGroupMember',
        'updateGroup',
      ]);
    });

    test('profile update sends preserved outbox baseVersion', () async {
      await writer.upsertProfile(_updateMeReq());
      await writer.upsertProfile(
        const api.UpdateMeRequest(
          displayName: 'Second',
          avatarColor: 5,
          locale: 'fr',
          notificationPrefs: testPrefs,
          baseVersion: 9,
        ),
      );
      final row = await onlyRow('profile:u1');
      expect(row.baseVersion, 3);
      final payload = jsonDecode(row.payload!) as Map<String, dynamic>;
      expect(payload['base_version'], 9);

      fakeApi.enqueueResult('updateMe', testProfile(version: 4));
      await makeEngine().drain();

      expect(fakeApi.calls, hasLength(1));
      final sent = fakeApi.calls.single.body! as api.UpdateMeRequest;
      expect(sent.baseVersion, 3);
      expect(sent.displayName, 'Second');
      expect(sent.locale, 'fr');
      expect(await db.outboxDao.getAll(), isEmpty);
    });

    test(
      'concurrent drain calls coalesce single-flight without duplicate sends',
      () async {
        final delayed = _DelayedUpdateGroupApi();
        final engine = PushEngine(
          db: db,
          api: delayed,
          userId: 'u1',
          clock: clock,
          refresher: refresher,
          onNotice: notices.add,
          onAuthRequired: () async {
            authCalls++;
          },
        );
        await writer.updateGroup('g1', _updateGroupReq());
        delayed.enqueueResult('updateGroup', testGroupDto(version: 3));

        final first = engine.drain();
        await delayed.entered.future;
        final active = await db.outboxDao.get('group:g1');
        expect(active!.inFlight, isTrue);

        await writer.updateExpense('e1', _updateExpenseReq());
        final second = engine.drain();
        expect(identical(first, second), isTrue);
        await pumpEventQueue(times: 100);
        expect(delayed.updateGroupCalls, 1);
        expect((await db.outboxDao.get('group:g1'))!.inFlight, isTrue);

        await engine.recoverFromRestart();
        expect((await db.outboxDao.get('group:g1'))!.inFlight, isTrue);

        delayed.enqueueResult('updateExpense', testExpenseDto(version: 3));
        delayed.release.complete();
        await Future.wait([first, second]);

        expect(delayed.calls.map((call) => call.operation), [
          'updateGroup',
          'updateExpense',
        ]);
        expect(await db.outboxDao.getAll(), isEmpty);
      },
    );

    test('create group + expense then deleteGroup leaves no rows', () async {
      await writer.createGroup(_createGroupReq());
      await writer.createExpense(
        const api.CreateExpenseRequest(
          id: 'e9',
          groupId: 'g2',
          description: 'Snack',
          amountMinor: 100,
          category: 'food_drink',
          expenseDate: '2026-06-01',
          splitMode: 'equal',
          payers: [api.ExpensePayerInput(userId: 'u1', amountMinor: 100)],
          splits: [api.ExpenseSplitInput(userId: 'u1', amountMinor: 100)],
        ),
      );
      await writer.deleteGroup('g2', 1);

      expect(await db.outboxDao.getAll(), isEmpty);
      expect(await db.groupsDao.getGroup('g2'), isNull);
      expect(await db.groupMembersDao.getMember('g2', 'u1'), isNull);
      expect(
        await (db.select(
          db.expenses,
        )..where((table) => table.id.equals('e9'))).getSingleOrNull(),
        isNull,
      );
      expect(await db.expensesDao.getPayers('e9'), isEmpty);
      expect(await db.expensesDao.getSplits('e9'), isEmpty);

      await makeEngine().drain();
      expect(fakeApi.calls, isEmpty);
    });

    test(
      'create expense + comment then deleteExpense leaves no rows',
      () async {
        await writer.createExpense(_createExpenseReq());
        await writer.createComment('e2', _createCommentReq());
        await writer.deleteExpense('e2', 1);

        expect(await db.outboxDao.getAll(), isEmpty);
        expect(
          await (db.select(
            db.expenses,
          )..where((table) => table.id.equals('e2'))).getSingleOrNull(),
          isNull,
        );
        expect(await db.expensesDao.getPayers('e2'), isEmpty);
        expect(await db.expensesDao.getSplits('e2'), isEmpty);
        expect(
          await (db.select(
            db.comments,
          )..where((table) => table.id.equals('c2'))).getSingleOrNull(),
          isNull,
        );

        await makeEngine().drain();
        expect(fakeApi.calls, isEmpty);
      },
    );
  });
}

Future<List<String>> readResyncGroupIdsForTest(AppDatabase db) async {
  final raw = await db.localMetaDao.get(LocalMetaKeys.resyncGroupIds);
  if (raw == null || raw.isEmpty) {
    return <String>[];
  }
  final decoded = jsonDecode(raw);
  if (decoded is! List) {
    return <String>[];
  }
  return decoded.whereType<String>().toList();
}
