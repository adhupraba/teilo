import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:teilo/core/database/app_database.dart';

import 'database_test_utils.dart';

void main() {
  late AppDatabase db;
  final now = DateTime.utc(2026, 6, 1, 12);

  setUp(() {
    db = openTestDatabase();
  });

  tearDown(() async {
    await db.close();
  });

  test(
    'inserts scope-keyed rows with fresh op ids and global localSeq',
    () async {
      final first = await db.outboxDao.upsert(
        scopeKey: 'group:g1',
        entityType: 'group',
        entityId: 'g1',
        op: 'create',
        payload: '{"name":"Trip"}',
      );
      expect(first.scopeKey, 'group:g1');
      expect(first.localSeq, 1);
      expect(first.opId, isNotEmpty);
      expect(first.attempts, 0);
      expect(first.inFlight, isFalse);
      expect(first.inFlightOpId, isNull);
      expect(first.inFlightPayload, isNull);
      expect(first.baseVersion, isNull);

      final second = await db.outboxDao.upsert(
        scopeKey: 'expense:g1:e1',
        entityType: 'expense',
        entityId: 'e1',
        groupId: 'g1',
        op: 'create',
        payload: '{"description":"Dinner"}',
      );
      expect(second.localSeq, 2);
      expect(second.groupId, 'g1');
      expect(second.opId, isNot(first.opId));

      expect(await db.localMetaDao.get(LocalMetaKeys.outboxLocalSeq), '2');
    },
  );

  test('global localSeq is never reused after deletes', () async {
    final first = await db.outboxDao.upsert(
      scopeKey: 'group:g1',
      entityType: 'group',
      entityId: 'g1',
      op: 'create',
    );
    expect(first.localSeq, 1);
    await db.outboxDao.deleteByScopeKey('group:g1');
    expect(await db.outboxDao.getAll(), isEmpty);

    final second = await db.outboxDao.upsert(
      scopeKey: 'group:g2',
      entityType: 'group',
      entityId: 'g2',
      op: 'create',
    );
    expect(second.localSeq, 2);

    await db.outboxDao.deleteByScopeKey('group:g2');
    final third = await db.outboxDao.upsert(
      scopeKey: 'profile:u1',
      entityType: 'profile',
      entityId: 'u1',
      op: 'create',
    );
    expect(third.localSeq, 3);
  });

  test(
    'scope keys keep group member commands separate across commands and groups',
    () async {
      final add = await db.outboxDao.upsert(
        scopeKey: 'group_member_add:g1:u1',
        entityType: 'group_member',
        entityId: 'u1',
        groupId: 'g1',
        op: 'create',
        payload: '{"user_id":"u1"}',
      );
      final mute = await db.outboxDao.upsert(
        scopeKey: 'group_member_mute:g1:u1',
        entityType: 'group_member',
        entityId: 'u1',
        groupId: 'g1',
        op: 'update',
        payload: '{"muted":true}',
      );
      final remove = await db.outboxDao.upsert(
        scopeKey: 'group_member_remove:g1:u1',
        entityType: 'group_member',
        entityId: 'u1',
        groupId: 'g1',
        op: 'delete',
      );
      final otherGroup = await db.outboxDao.upsert(
        scopeKey: 'group_member_add:g2:u1',
        entityType: 'group_member',
        entityId: 'u1',
        groupId: 'g2',
        op: 'create',
        payload: '{"user_id":"u1"}',
      );

      expect(
        (await db.outboxDao.getAll()).map((row) => row.scopeKey).toList(),
        <String>[
          'group_member_add:g1:u1',
          'group_member_mute:g1:u1',
          'group_member_remove:g1:u1',
          'group_member_add:g2:u1',
        ],
      );
      expect(add.localSeq, 1);
      expect(mute.localSeq, 2);
      expect(remove.localSeq, 3);
      expect(otherGroup.localSeq, 4);
    },
  );

  test('coalescing bumps localSeq and refreshes pending opId', () async {
    final first = await db.outboxDao.upsert(
      scopeKey: 'expense:g1:e1',
      entityType: 'expense',
      entityId: 'e1',
      groupId: 'g1',
      op: 'update',
      payload: '{"amount_minor":100}',
      baseVersion: 3,
    );
    final second = await db.outboxDao.upsert(
      scopeKey: 'expense:g1:e1',
      entityType: 'expense',
      entityId: 'e1',
      groupId: 'g1',
      op: 'update',
      payload: '{"amount_minor":200}',
      baseVersion: 7,
    );

    expect(second.scopeKey, first.scopeKey);
    expect(second.localSeq, greaterThan(first.localSeq));
    expect(second.localSeq, 2);
    expect(second.opId, isNot(first.opId));
    expect(second.payload, '{"amount_minor":200}');
    expect(second.op, 'update');
    expect(second.baseVersion, 3);
    expect(await db.outboxDao.getAll(), hasLength(1));
  });

  test('pending create edits stay create with null baseVersion', () async {
    final created = await db.outboxDao.upsert(
      scopeKey: 'settlement:g1:s1',
      entityType: 'settlement',
      entityId: 's1',
      groupId: 'g1',
      op: 'create',
      payload: '{"amount_minor":100}',
    );
    final edited = await db.outboxDao.upsert(
      scopeKey: 'settlement:g1:s1',
      entityType: 'settlement',
      entityId: 's1',
      groupId: 'g1',
      op: 'update',
      payload: '{"amount_minor":250}',
      baseVersion: 9,
    );

    expect(created.localSeq, 1);
    expect(edited.op, 'create');
    expect(edited.baseVersion, isNull);
    expect(edited.payload, '{"amount_minor":250}');
    expect(edited.localSeq, 2);
  });

  test(
    'delete replaces a pending upsert and keeps localSeq monotonic',
    () async {
      await db.outboxDao.upsert(
        scopeKey: 'comment:g1:c1',
        entityType: 'comment',
        entityId: 'c1',
        groupId: 'g1',
        op: 'update',
        payload: '{"body":"old"}',
        baseVersion: 4,
      );
      final deleted = await db.outboxDao.upsert(
        scopeKey: 'comment:g1:c1',
        entityType: 'comment',
        entityId: 'c1',
        groupId: 'g1',
        op: 'delete',
        baseVersion: 4,
      );

      expect(deleted.op, 'delete');
      expect(deleted.baseVersion, 4);
      expect(deleted.localSeq, 2);
      expect(await db.outboxDao.getAll(), hasLength(1));
    },
  );

  test(
    'local edit preserves the previous in-flight attempt snapshot',
    () async {
      final created = await db.outboxDao.upsert(
        scopeKey: 'expense:g1:e1',
        entityType: 'expense',
        entityId: 'e1',
        groupId: 'g1',
        op: 'create',
        payload: '{"description":"old"}',
      );
      final started = await db.outboxDao.markAttemptStarted('expense:g1:e1');
      expect(started!.inFlight, isTrue);
      expect(started.inFlightLocalSeq, created.localSeq);
      expect(started.inFlightOpId, created.opId);
      expect(started.inFlightPayload, '{"description":"old"}');
      expect(started.inFlightOp, 'create');
      expect(started.inFlightBaseVersion, isNull);

      final edited = await db.outboxDao.upsert(
        scopeKey: 'expense:g1:e1',
        entityType: 'expense',
        entityId: 'e1',
        groupId: 'g1',
        op: 'update',
        payload: '{"description":"new"}',
        baseVersion: 8,
      );
      expect(edited.localSeq, 2);
      expect(edited.op, 'create');
      expect(edited.opId, isNot(created.opId));
      expect(edited.payload, '{"description":"new"}');
      expect(edited.inFlight, isTrue);
      expect(edited.inFlightLocalSeq, created.localSeq);
      expect(edited.inFlightOpId, created.opId);
      expect(edited.inFlightPayload, '{"description":"old"}');
      expect(edited.inFlightOp, 'create');
      expect(edited.inFlightBaseVersion, isNull);

      await db.outboxDao.clearInFlight('expense:g1:e1');
      final afterFailure = await db.outboxDao.get('expense:g1:e1');
      expect(afterFailure!.inFlight, isFalse);
      expect(afterFailure.inFlightOpId, created.opId);
      expect(afterFailure.inFlightPayload, '{"description":"old"}');

      await db.outboxDao.clearAttemptSnapshot('expense:g1:e1');
      final cleared = await db.outboxDao.get('expense:g1:e1');
      expect(cleared!.inFlight, isFalse);
      expect(cleared.inFlightLocalSeq, isNull);
      expect(cleared.inFlightOpId, isNull);
      expect(cleared.inFlightPayload, isNull);
      expect(cleared.inFlightOp, isNull);
      expect(cleared.inFlightBaseVersion, isNull);
      expect(cleared.payload, '{"description":"new"}');
    },
  );

  test('markAttemptStarted keeps an existing snapshot when resuming', () async {
    final created = await db.outboxDao.upsert(
      scopeKey: 'group:g1',
      entityType: 'group',
      entityId: 'g1',
      op: 'update',
      payload: '{"name":"A"}',
      baseVersion: 2,
    );
    await db.outboxDao.markAttemptStarted('group:g1');
    await db.outboxDao.upsert(
      scopeKey: 'group:g1',
      entityType: 'group',
      entityId: 'g1',
      op: 'update',
      payload: '{"name":"B"}',
      baseVersion: 2,
    );
    final resumed = await db.outboxDao.markAttemptStarted('group:g1');

    expect(resumed!.inFlightLocalSeq, created.localSeq);
    expect(resumed.inFlightOpId, created.opId);
    expect(resumed.inFlightPayload, '{"name":"A"}');
    expect(resumed.inFlightBaseVersion, 2);
  });

  test('nextDue respects due times and orders by localSeq', () async {
    final first = await db.outboxDao.upsert(
      scopeKey: 'group:g1',
      entityType: 'group',
      entityId: 'g1',
      op: 'create',
    );
    final second = await db.outboxDao.upsert(
      scopeKey: 'group:g2',
      entityType: 'group',
      entityId: 'g2',
      op: 'create',
    );
    final third = await db.outboxDao.upsert(
      scopeKey: 'group:g3',
      entityType: 'group',
      entityId: 'g3',
      op: 'create',
    );

    expect((await db.outboxDao.nextDue(now))!.scopeKey, 'group:g1');

    await db.outboxDao.recordAttemptFailure(
      'group:g1',
      attempts: 1,
      nextAttemptAt: now.add(const Duration(seconds: 30)),
      lastError: 'offline',
    );
    expect((await db.outboxDao.nextDue(now))!.scopeKey, 'group:g2');
    expect((await db.outboxDao.listDue(now)).map((row) => row.localSeq), [
      second.localSeq,
      third.localSeq,
    ]);

    expect(
      (await db.outboxDao.nextDue(now.add(const Duration(seconds: 30))))!
          .scopeKey,
      'group:g1',
    );
    expect(
      (await db.outboxDao.nextDue(now.add(const Duration(seconds: 30))))!
          .localSeq,
      first.localSeq,
    );
    expect((await db.outboxDao.listDue(now)).length, 2);
  });

  test('failure metadata is separate from pending fields', () async {
    await db.outboxDao.upsert(
      scopeKey: 'expense:g1:e1',
      entityType: 'expense',
      entityId: 'e1',
      groupId: 'g1',
      op: 'update',
      payload: '{"amount_minor":10}',
      baseVersion: 1,
    );
    await db.outboxDao.markAttemptStarted('expense:g1:e1');
    await db.outboxDao.recordAttemptFailure(
      'expense:g1:e1',
      attempts: 2,
      nextAttemptAt: now,
      lastError: 'timeout',
    );

    final row = (await db.outboxDao.get('expense:g1:e1'))!;
    expect(row.inFlight, isFalse);
    expect(row.inFlightOpId, row.opId);
    expect(row.attempts, 2);
    expect(row.nextAttemptAt!.toUtc(), now);
    expect(row.lastError, 'timeout');
    expect(row.payload, '{"amount_minor":10}');

    await db.outboxDao.markAttemptStarted('expense:g1:e1');
    final resumed = (await db.outboxDao.get('expense:g1:e1'))!;
    expect(resumed.inFlight, isTrue);
    expect(resumed.inFlightOpId, row.opId);

    await db.outboxDao.resetInFlightFlags();
    final reset = (await db.outboxDao.get('expense:g1:e1'))!;
    expect(reset.inFlight, isFalse);
    expect(reset.inFlightOpId, row.opId);
    expect(reset.inFlightPayload, row.payload);
  });

  test('watchAll and pending count update on writes', () async {
    final countFuture = db.outboxDao.watchPendingCount().firstWhere(
      (count) => count == 1,
    );
    await db.outboxDao.upsert(
      scopeKey: 'group:g1',
      entityType: 'group',
      entityId: 'g1',
      groupId: 'g1',
      op: 'create',
    );
    expect(await countFuture, 1);

    final rows = await db.outboxDao.watchAll().firstWhere(
      (rows) => rows.isNotEmpty,
    );
    expect(rows.single.scopeKey, 'group:g1');

    final emptyFuture = db.outboxDao.watchPendingCount().firstWhere(
      (count) => count == 0,
    );
    await db.outboxDao.deleteByGroupId('g1');
    expect(await emptyFuture, 0);
  });

  test('setting nextAttemptAt clears due eligibility', () async {
    await db.outboxDao.upsert(
      scopeKey: 'group:g1',
      entityType: 'group',
      entityId: 'g1',
      op: 'create',
    );
    await (db.update(
      db.outbox,
    )..where((table) => table.scopeKey.equals('group:g1'))).write(
      OutboxCompanion(
        nextAttemptAt: Value(now.add(const Duration(seconds: 5))),
      ),
    );
    expect(await db.outboxDao.nextDue(now), isNull);
    expect(
      await db.outboxDao.nextDue(now.add(const Duration(seconds: 5))),
      isNotNull,
    );
  });
}
