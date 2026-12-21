import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teilo/core/api/api.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/sync/group_snapshot_refresher.dart';
import 'package:teilo/core/sync/notice_controller.dart';
import 'package:teilo/core/sync/outbox.dart';
import 'package:teilo/core/sync/sync_policy.dart';

import '../database/database_test_utils.dart';
import 'sync_test_helpers.dart';

OutboxEntry _entry({
  String scopeKey = 'expense:g1:e1',
  String entityType = 'expense',
  String entityId = 'e1',
  String? groupId = 'g1',
  OutboxOp op = OutboxOp.update,
}) {
  return OutboxEntry(
    scopeKey: scopeKey,
    entityType: entityType,
    entityId: entityId,
    groupId: groupId,
    op: op,
    payload: '{"description":"old"}',
    baseVersion: 1,
    opId: 'op-1',
    localSeq: 1,
  );
}

void main() {
  group('typed notices', () {
    test('equality compares every typed parameter', () {
      const first = ConflictNotice(
        entityType: 'expense',
        actorUserId: 'actor-2',
        currentVersion: 4,
        currentDeleted: false,
        groupId: 'g1',
        entityId: 'e1',
        problemCode: 'group_not_empty',
      );
      const second = ConflictNotice(
        entityType: 'expense',
        actorUserId: 'actor-2',
        currentVersion: 4,
        currentDeleted: false,
        groupId: 'g1',
        entityId: 'e1',
        problemCode: 'group_not_empty',
      );
      expect(first, second);
      expect(first.hashCode, second.hashCode);
      expect(
        first ==
            const ConflictNotice(entityType: 'expense', actorUserId: 'actor-3'),
        isFalse,
      );
      expect(
        first == const ConflictNotice(entityType: 'expense', currentVersion: 5),
        isFalse,
      );
      expect(
        first ==
            const ConflictNotice(entityType: 'expense', currentDeleted: true),
        isFalse,
      );
      expect(first == const ConflictNotice(entityType: 'settlement'), isFalse);
      expect(
        first ==
            const ConflictNotice(
              entityType: 'expense',
              actorUserId: 'actor-2',
              currentVersion: 4,
              currentDeleted: false,
              groupId: 'g1',
              entityId: 'e1',
              problemCode: 'conflict_version',
            ),
        isFalse,
      );

      const validation = ValidationRejectedNotice(
        entityType: 'expense',
        groupId: 'g1',
        entityId: 'e1',
        problemCode: 'group_currency_locked',
      );
      expect(
        validation,
        const ValidationRejectedNotice(
          entityType: 'expense',
          groupId: 'g1',
          entityId: 'e1',
          problemCode: 'group_currency_locked',
        ),
      );
      expect(
        validation == const ValidationRejectedNotice(entityType: 'expense'),
        isFalse,
      );
      expect(
        validation ==
            const ValidationRejectedNotice(
              entityType: 'expense',
              groupId: 'g1',
              entityId: 'e1',
              problemCode: 'validation_error',
            ),
        isFalse,
      );
      expect(validation.hashCode, isA<int>());
    });

    test('all notice kinds expose only typed fields', () {
      const events = <NoticeEvent>[
        ConflictNotice(entityType: 'group', groupId: 'g1', entityId: 'g1'),
        ValidationRejectedNotice(entityType: 'profile', entityId: 'u1'),
        ForbiddenNotice(entityType: 'comment', groupId: 'g1', entityId: 'c1'),
        AlreadyExistsNotice(entityType: 'group', groupId: 'g1'),
        LeftGroupNotice(groupId: 'g1', entityType: 'group', entityId: 'g1'),
        GroupLeftNotice(groupId: 'g1', groupName: 'Lisbon Weekend'),
        GroupDeletedNotice(groupId: 'g1', groupName: 'Porto Spring'),
        RefreshFromServerNotice(),
      ];
      expect(events.map((event) => event.runtimeType).toSet(), hasLength(8));
      const leftGroup = GroupLeftNotice(groupId: 'g1', groupName: 'Lisbon');
      expect(
        leftGroup == const GroupLeftNotice(groupId: 'g1', groupName: 'Lisbon'),
        isTrue,
      );
      expect(
        leftGroup == const GroupLeftNotice(groupId: 'g2', groupName: 'Lisbon'),
        isFalse,
      );
      expect(leftGroup.hashCode, isA<int>());
      const deletedGroup = GroupDeletedNotice(
        groupId: 'g1',
        groupName: 'Porto',
      );
      expect(
        deletedGroup ==
            const GroupDeletedNotice(groupId: 'g1', groupName: 'Porto'),
        isTrue,
      );
      expect(
        deletedGroup ==
            const GroupDeletedNotice(groupId: 'g1', groupName: 'Other'),
        isFalse,
      );
      expect(deletedGroup.hashCode, isA<int>());
      const forbidden = ForbiddenNotice(entityType: 'comment');
      expect(forbidden, const ForbiddenNotice(entityType: 'comment'));
      expect(
        forbidden == const ForbiddenNotice(entityType: 'expense'),
        isFalse,
      );
      expect(forbidden.hashCode, isA<int>());
      const already = AlreadyExistsNotice(entityType: 'group');
      expect(already == const AlreadyExistsNotice(entityType: 'group'), isTrue);
      expect(
        already == const AlreadyExistsNotice(entityType: 'comment'),
        isFalse,
      );
      expect(already.hashCode, isA<int>());
      const left = LeftGroupNotice(groupId: 'g1');
      expect(left == const LeftGroupNotice(groupId: 'g1'), isTrue);
      expect(left == const LeftGroupNotice(groupId: 'g2'), isFalse);
      expect(
        left == const LeftGroupNotice(groupId: 'g1', entityType: 'expense'),
        isFalse,
      );
      expect(left.hashCode, isA<int>());
      expect(const RefreshFromServerNotice(), const RefreshFromServerNotice());
    });

    test('NoticeState queues one current event and advances on dismiss', () {
      const state = NoticeState();
      expect(state.isEmpty, isTrue);
      expect(state.current, isNull);
      expect(state.queue, isEmpty);

      const conflict = ConflictNotice(entityType: 'expense');
      const validation = ValidationRejectedNotice(entityType: 'profile');

      final withCurrent = state.enqueue(conflict);
      expect(withCurrent.current, conflict);
      expect(withCurrent.queue, isEmpty);
      expect(withCurrent.isEmpty, isFalse);

      final queued = withCurrent.enqueue(validation);
      expect(queued.current, conflict);
      expect(queued.queue, [validation]);

      final dismissed = queued.dismiss();
      expect(dismissed.current, validation);
      expect(dismissed.queue, isEmpty);

      final emptied = dismissed.dismiss();
      expect(emptied.current, isNull);
      expect(emptied.isEmpty, isTrue);
      expect(emptied.dismiss().isEmpty, isTrue);
    });
  });

  group('NoticeController', () {
    late ProviderContainer container;

    setUp(() {
      container = ProviderContainer();
    });

    tearDown(() {
      container.dispose();
    });

    test('enqueue, dismiss and clear drive the queue state', () {
      final notifier = container.read(noticeControllerProvider.notifier);
      expect(container.read(noticeControllerProvider).current, isNull);

      const first = ConflictNotice(entityType: 'expense', actorUserId: 'bob');
      const second = LeftGroupNotice(groupId: 'g1');
      notifier.enqueue(first);
      expect(container.read(noticeControllerProvider).current, first);

      notifier.enqueue(second);
      var state = container.read(noticeControllerProvider);
      expect(state.current, first);
      expect(state.queue, [second]);

      notifier.dismiss();
      state = container.read(noticeControllerProvider);
      expect(state.current, second);
      expect(state.queue, isEmpty);

      notifier.dismiss();
      expect(container.read(noticeControllerProvider).current, isNull);

      notifier
        ..enqueue(first)
        ..enqueue(second)
        ..clear();
      state = container.read(noticeControllerProvider);
      expect(state.current, isNull);
      expect(state.queue, isEmpty);
    });

    test('removeWhere drops matching current and queued notices', () {
      final notifier = container.read(noticeControllerProvider.notifier);
      const failed = AccountDeleteFailedNotice(offline: true);
      const second = LeftGroupNotice(groupId: 'g1');
      const failedAgain = AccountDeleteFailedNotice();

      notifier
        ..enqueue(failed)
        ..enqueue(second)
        ..enqueue(failedAgain)
        ..removeWhere((event) => event is AccountDeleteFailedNotice);
      var state = container.read(noticeControllerProvider);
      expect(state.current, second);
      expect(state.queue, isEmpty);

      notifier
        ..clear()
        ..enqueue(failed)
        ..removeWhere((event) => event is AccountDeleteFailedNotice);
      state = container.read(noticeControllerProvider);
      expect(state.current, isNull);
      expect(state.queue, isEmpty);

      notifier
        ..enqueue(second)
        ..enqueue(failed)
        ..removeWhere((event) => event is AccountDeleteFailedNotice);
      state = container.read(noticeControllerProvider);
      expect(state.current, second);
      expect(state.queue, isEmpty);
    });
  });

  group('rejection routing details', () {
    test('conflict problem detail is never copied to the notice', () {
      final decision = onRejection(
        row: _entry(),
        failure: const ConflictFailure(
          problem: Problem(
            type: 'https://teilo.app/problems/conflict_version',
            title: 'Conflict',
            status: 409,
            code: 'conflict_version',
            detail: 'Sensitive detail',
            actorId: 'actor-9',
            currentVersion: 7,
            currentDeleted: true,
          ),
          actorId: 'actor-9',
          currentVersion: 7,
          currentDeleted: true,
        ),
      );
      final notice = decision.notice as ConflictNotice;
      expect(notice.actorUserId, 'actor-9');
      expect(notice.currentVersion, 7);
      expect(notice.currentDeleted, isTrue);
      expect(notice.toString(), isNot(contains('Sensitive detail')));
    });

    test('membership rejection uses left-group notice and group drop', () {
      final decision = onRejection(
        row: _entry(
          scopeKey: 'group_member_add:g1:u2',
          entityType: 'group_member',
          entityId: 'u2',
        ),
        failure: const MemberFailure(),
      );
      expect(decision.notice, isA<LeftGroupNotice>());
      expect((decision.notice as LeftGroupNotice).groupId, 'g1');
      expect(decision.dropGroupRows, isTrue);
      expect(decision.restore, RestoreTarget.markGroupLeft);
    });

    test('non-membership NotFoundFailure keeps membership intact', () {
      final decision = onRejection(
        row: _entry(
          scopeKey: 'group_member_add:g1:u3',
          entityType: 'group_member',
          entityId: 'u3',
        ),
        failure: const NotFoundFailure(code: 'not_found'),
      );
      expect(decision.kind, RejectionKind.notFound);
      expect(decision.dropGroupRows, isFalse);
      expect(decision.restore, RestoreTarget.groupSnapshot);
      final notice = decision.notice as NotFoundNotice;
      expect(notice.entityType, 'group_member');
      expect(notice.groupId, 'g1');
      expect(notice.entityId, 'u3');
      expect(notice.code, 'not_found');
    });

    test('validation profile route uses profile restore', () {
      final decision = onRejection(
        row: _entry(
          scopeKey: 'profile:u1',
          entityType: 'profile',
          entityId: 'u1',
          groupId: null,
        ),
        failure: const ValidationFailure(
          problem: Problem(
            type: 'about:blank',
            title: 'Validation',
            status: 422,
            code: 'validation_error',
          ),
        ),
      );
      expect(decision.restore, RestoreTarget.profile);
      expect(decision.kind, RejectionKind.validationRejected);
    });
  });

  group('resync group queue helpers', () {
    late AppDatabase db;

    setUp(() {
      db = openTestDatabase();
    });

    tearDown(() async {
      await db.close();
    });

    test('add, read, remove and drain queued group ids', () async {
      expect(await readResyncGroupIds(db), isEmpty);

      await addResyncGroupId(db, 'g1');
      await addResyncGroupId(db, 'g1');
      await addResyncGroupId(db, 'g2');
      expect(await readResyncGroupIds(db), ['g1', 'g2']);

      final refresher = FakeGroupSnapshotRefresher()
        ..failures.add(const NetworkFailure());
      await drainResyncGroupIds(db: db, refresher: refresher);
      expect(refresher.calls, ['g1', 'g2']);
      expect(await readResyncGroupIds(db), ['g1']);

      await drainResyncGroupIds(db: db, refresher: refresher);
      expect(refresher.calls, ['g1', 'g2', 'g1']);
      expect(await readResyncGroupIds(db), isEmpty);

      await addResyncGroupId(db, 'g3');
      await removeResyncGroupId(db, 'g3');
      expect(await readResyncGroupIds(db), isEmpty);
    });

    test('drain skips locally left groups and keeps history intact', () async {
      await seedGroup(db);
      await seedMember(db, leftAt: testNow);
      await seedExpense(db);
      await addResyncGroupId(db, 'g1');
      final refresher = FakeGroupSnapshotRefresher();

      await drainResyncGroupIds(db: db, refresher: refresher, userId: 'u1');

      expect(refresher.calls, isEmpty);
      expect(await readResyncGroupIds(db), isEmpty);
      final own = await db.groupMembersDao.getMember('g1', 'u1');
      expect(own!.leftAt, isNotNull);
      expect(await db.groupsDao.getGroup('g1'), isNotNull);
      expect(await db.expensesDao.getExpense('e1'), isNotNull);
    });

    test(
      'drain clears terminal failures and keeps transient ones queued',
      () async {
        await addResyncGroupId(db, 'g1');
        await addResyncGroupId(db, 'g2');
        final refresher = FakeGroupSnapshotRefresher()
          ..failures.addAll(<Exception>[
            const MemberFailure(),
            const NetworkFailure(),
          ]);
        await drainResyncGroupIds(db: db, refresher: refresher);
        expect(refresher.calls, ['g1', 'g2']);
        expect(await readResyncGroupIds(db), ['g2']);
      },
    );

    test('malformed resync group metadata falls back to empty', () async {
      await db.localMetaDao.set(LocalMetaKeys.resyncGroupIds, 'not-json');
      expect(await readResyncGroupIds(db), isEmpty);

      await db.localMetaDao.set(LocalMetaKeys.resyncGroupIds, '{"a":1}');
      expect(await readResyncGroupIds(db), isEmpty);

      await db.localMetaDao.set(
        LocalMetaKeys.resyncGroupIds,
        jsonEncode(<Object>[1, 'g1']),
      );
      expect(await readResyncGroupIds(db), ['g1']);
    });
  });
}
