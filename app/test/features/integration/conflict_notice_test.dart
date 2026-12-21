import 'dart:async';
import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:teilo/core/api/api.dart' as api;
import 'package:teilo/core/auth/auth_gateway.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/core/sync/group_snapshot_refresher.dart';
import 'package:teilo/core/sync/notice_controller.dart';
import 'package:teilo/core/sync/sync_controller.dart';
import 'package:teilo/core/sync/sync_state.dart';
import 'package:teilo/features/common/presentation/notice_copy.dart';
import 'package:teilo/features/expenses/data/expenses_repository.dart';
import 'package:teilo/features/expenses/domain/expense_draft.dart';
import 'package:teilo/features/groups/data/groups_repository.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

import '../../support/fake_backend.dart';
import '../../support/scripted_api_server.dart';
import '../../support/seed.dart';

const AuthSession _session = AuthSession(
  userId: seedSelfId,
  accessToken: 'access-token-1',
  refreshToken: 'refresh-token-1',
  email: 'alice@example.com',
);

api.SyncPullResponse _emptyPull({int cursor = 11}) {
  return api.SyncPullResponse(
    cursor: cursor,
    hasMore: false,
    changes: const <api.SyncChange>[],
  );
}

Future<ExpenseDraft> _localDraft(
  FakeBackend backend, {
  required String title,
}) async {
  final expense = (await backend.db.expensesDao.getExpense(seedGroceriesId))!;
  final payers = <String, int>{
    for (final payer in await backend.db.expensesDao.getPayers(seedGroceriesId))
      payer.userId: payer.amountMinor,
  };
  final splits = <String, int>{
    for (final split in await backend.db.expensesDao.getSplits(seedGroceriesId))
      split.userId: split.amountMinor,
  };
  return ExpenseDraft.fromExpense(
    expense: expense,
    payers: payers,
    splits: splits,
    memberIds: const <String>[seedSelfId, seedBobId, seedCaraId],
    currentUserId: seedSelfId,
  ).withTitle(title);
}

void main() {
  test(
    '409 conflict drops local edit, restores server snapshot and names actor',
    () async {
      await runWithFakeBackend(restoredSession: _session, (backend) async {
        final fixture = seedGroupWithPlan();
        const local = 'Local rejected edit';
        final server = backend.server
          ..onRequest(
            'GET',
            '/v1/sync/bootstrap',
            (_) => ScriptedHttpResponse.json(fixture.bootstrap().toJson()),
          )
          ..onRequest('PATCH', '/v1/expenses/$seedGroceriesId', (
            request,
          ) async {
            expect(
              (request.decodedBody! as Map<String, dynamic>)['description'],
              local,
            );
            return ScriptedHttpResponse.problem(<String, dynamic>{
              'type': 'https://teilo.example.com/problems/conflict',
              'title': 'Conflict',
              'status': 409,
              'code': 'conflict_version',
              'detail': 'Sensitive rejected server detail',
              'actor_id': seedBobId,
              'current_version': 4,
              'current_deleted': false,
            }, statusCode: 409);
          })
          ..onRequest(
            'GET',
            '/v1/groups/$seedGroupId/snapshot',
            (_) => ScriptedHttpResponse.json(
              fixture
                  .snapshot(
                    expenseList: fixture.expenses(
                      versionOverride: 4,
                      groceriesDescription: 'Server groceries',
                    ),
                  )
                  .toJson(),
            ),
          )
          ..onRequest(
            'GET',
            '/v1/sync',
            (_) => ScriptedHttpResponse.json(_emptyPull().toJson()),
          );

        await backend.boot();
        await waitFor(
          () => backend.bootState is BootReadyAuthenticated,
          description: 'signed-in boot ready',
        );
        backend
          ..keepAlive(expensesRepositoryProvider)
          ..keepAlive(syncControllerProvider);
        final expenses = backend.container.read(expensesRepositoryProvider);
        final draft = await _localDraft(backend, title: local);
        await expenses.update(seedGroceriesId, draft, 1);

        const expectedNotice = ConflictNotice(
          entityType: 'expense',
          actorUserId: seedBobId,
          currentVersion: 4,
          currentDeleted: false,
          groupId: seedGroupId,
          entityId: seedGroceriesId,
          problemCode: 'conflict_version',
        );
        await waitFor(() async {
          final notice = backend.container
              .read(noticeControllerProvider)
              .current;
          final rows = await backend.db.outboxDao.getAll();
          return rows.isEmpty &&
              notice == expectedNotice &&
              backend.syncState.status == const SyncStatus.idle() &&
              backend.syncState.lastSyncedAt != null;
        }, description: 'conflict notice and snapshot restore');

        final notice = backend.container
            .read(noticeControllerProvider)
            .current!;
        expect(notice, expectedNotice);
        expect(notice.toString(), isNot(contains('Sensitive')));
        expect(notice.toString(), isNot(contains(local)));
        expect(await backend.db.outboxDao.getAll(), isEmpty);
        final row = await (backend.db.select(
          backend.db.expenses,
        )..where((table) => table.id.equals(seedGroceriesId))).getSingle();
        expect(row.description, 'Server groceries');
        expect(row.serverVersion, 4);
        expect(row.description, isNot(contains(local)));
        expect(await readResyncGroupIds(backend.db), isEmpty);

        final patch = server.recordedRequests
            .where(
              (request) =>
                  request.method == 'PATCH' &&
                  request.path == '/v1/expenses/$seedGroceriesId',
            )
            .single;
        final snapshot = server.recordedRequests
            .where(
              (request) =>
                  request.method == 'GET' &&
                  request.path == '/v1/groups/$seedGroupId/snapshot',
            )
            .single;
        expect(
          server.recordedRequests.indexOf(patch),
          lessThan(server.recordedRequests.indexOf(snapshot)),
        );

        final l10n = lookupAppLocalizations(const Locale('en'));
        final names = await resolveNoticeNames(
          db: backend.db,
          event: notice,
          l10n: l10n,
        );
        expect(names.actorName, 'Bob');
        expect(
          noticeCopyForEvent(l10n, notice, names: names),
          'Server groceries was changed by Bob; your edit was not applied.',
        );
        expect(server.handlerErrors, isEmpty);
      });
    },
  );

  test('409 conflict holds notice until snapshot restores and resolves names '
      'at publication', () async {
    await runWithFakeBackend(restoredSession: _session, (backend) async {
      final fixture = seedGroupWithPlan();
      const local = 'Rejected local title';
      final snapshotStarted = Completer<void>();
      final releaseSnapshot = Completer<void>();
      addTearDown(() {
        if (!releaseSnapshot.isCompleted) {
          releaseSnapshot.complete();
        }
      });
      final server = backend.server
        ..onRequest(
          'GET',
          '/v1/sync/bootstrap',
          (_) => ScriptedHttpResponse.json(fixture.bootstrap().toJson()),
        )
        ..onRequest('PATCH', '/v1/expenses/$seedGroceriesId', (_) async {
          return ScriptedHttpResponse.problem(<String, dynamic>{
            'type': 'https://teilo.example.com/problems/conflict',
            'title': 'Conflict',
            'status': 409,
            'code': 'conflict_version',
            'actor_id': seedBobId,
            'current_version': 4,
            'current_deleted': false,
          }, statusCode: 409);
        })
        ..onRequest('GET', '/v1/groups/$seedGroupId/snapshot', (_) async {
          if (!snapshotStarted.isCompleted) {
            snapshotStarted.complete();
          }
          await releaseSnapshot.future;
          return ScriptedHttpResponse.json(
            fixture
                .snapshot(
                  expenseList: fixture.expenses(
                    versionOverride: 4,
                    groceriesDescription: 'Server groceries',
                  ),
                )
                .toJson(),
          );
        })
        ..onRequest(
          'GET',
          '/v1/sync',
          (_) => ScriptedHttpResponse.json(_emptyPull().toJson()),
        );

      await backend.boot();
      await waitFor(
        () => backend.bootState is BootReadyAuthenticated,
        description: 'signed-in boot ready',
      );
      backend
        ..keepAlive(expensesRepositoryProvider)
        ..keepAlive(syncControllerProvider)
        ..keepAlive(noticeControllerProvider);
      final l10n = lookupAppLocalizations(const Locale('en'));
      final published = <({NoticeEvent event, NoticeNames names})>[];
      final captureFutures = <Future<void>>[];
      final subscription = backend.container.listen(noticeControllerProvider, (
        previous,
        next,
      ) {
        final current = next.current;
        if (current == null || current == previous?.current) {
          return;
        }
        captureFutures.add(
          resolveNoticeNames(db: backend.db, event: current, l10n: l10n).then((
            names,
          ) {
            published.add((event: current, names: names));
          }),
        );
      });
      addTearDown(subscription.close);

      final draft = await _localDraft(backend, title: local);
      await backend.container
          .read(expensesRepositoryProvider)
          .update(seedGroceriesId, draft, 1);
      await snapshotStarted.future.timeout(const Duration(seconds: 5));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(
        backend.container.read(noticeControllerProvider).current,
        isNull,
        reason: 'notice must wait for snapshot restoration',
      );
      expect(published, isEmpty);

      releaseSnapshot.complete();
      const expectedNotice = ConflictNotice(
        entityType: 'expense',
        actorUserId: seedBobId,
        currentVersion: 4,
        currentDeleted: false,
        groupId: seedGroupId,
        entityId: seedGroceriesId,
        problemCode: 'conflict_version',
      );
      await waitFor(() async {
        final notice = backend.container.read(noticeControllerProvider).current;
        final rows = await backend.db.outboxDao.getAll();
        return rows.isEmpty &&
            notice == expectedNotice &&
            backend.syncState.status == const SyncStatus.idle() &&
            backend.syncState.lastSyncedAt != null;
      }, description: 'conflict notice published after restore');
      await waitFor(
        () => published.isNotEmpty,
        description: 'notice names resolved at publication',
      );
      await Future.wait(captureFutures);

      final captured = published.single;
      expect(captured.event, expectedNotice);
      expect(captured.names.actorName, 'Bob');
      expect(captured.names.itemName, 'Server groceries');
      final copy = noticeCopyForEvent(
        l10n,
        captured.event,
        names: captured.names,
      );
      expect(
        copy,
        'Server groceries was changed by Bob; your edit was not applied.',
      );
      expect(copy, isNot(contains(local)));
      expect(server.handlerErrors, isEmpty);
    });
  });

  test('409 conflict with unknown actor falls back to Someone', () async {
    await runWithFakeBackend(restoredSession: _session, (backend) async {
      final fixture = seedGroupWithPlan();
      final server = backend.server
        ..onRequest(
          'GET',
          '/v1/sync/bootstrap',
          (_) => ScriptedHttpResponse.json(fixture.bootstrap().toJson()),
        )
        ..onRequest('PATCH', '/v1/expenses/$seedGroceriesId', (_) async {
          return ScriptedHttpResponse.problem(<String, dynamic>{
            'type': 'https://teilo.example.com/problems/conflict',
            'title': 'Conflict',
            'status': 409,
            'code': 'conflict_version',
            'actor_id': 'unknown-actor-9',
            'current_version': 5,
            'current_deleted': false,
          }, statusCode: 409);
        })
        ..onRequest(
          'GET',
          '/v1/groups/$seedGroupId/snapshot',
          (_) => ScriptedHttpResponse.json(
            fixture
                .snapshot(
                  cursor: 12,
                  expenseList: fixture.expenses(
                    versionOverride: 5,
                    groceriesDescription: 'Server groceries v5',
                  ),
                )
                .toJson(),
          ),
        )
        ..onRequest(
          'GET',
          '/v1/sync',
          (_) => ScriptedHttpResponse.json(_emptyPull(cursor: 12).toJson()),
        );

      await backend.boot();
      await waitFor(
        () => backend.bootState is BootReadyAuthenticated,
        description: 'signed-in boot ready',
      );
      backend.keepAlive(expensesRepositoryProvider);
      final draft = await _localDraft(backend, title: 'Unknown actor edit');
      await backend.container
          .read(expensesRepositoryProvider)
          .update(seedGroceriesId, draft, 1);

      const expectedNotice = ConflictNotice(
        entityType: 'expense',
        actorUserId: 'unknown-actor-9',
        currentVersion: 5,
        currentDeleted: false,
        groupId: seedGroupId,
        entityId: seedGroceriesId,
        problemCode: 'conflict_version',
      );
      await waitFor(() async {
        final notice = backend.container.read(noticeControllerProvider).current;
        final rows = await backend.db.outboxDao.getAll();
        return rows.isEmpty && notice == expectedNotice;
      }, description: 'unknown actor conflict notice');

      final notice = backend.container.read(noticeControllerProvider).current!;
      final l10n = lookupAppLocalizations(const Locale('en'));
      final names = await resolveNoticeNames(
        db: backend.db,
        event: notice,
        l10n: l10n,
      );
      expect(names.actorName, isNull);
      expect(
        noticeCopyForEvent(l10n, notice, names: names),
        'Server groceries v5 was changed by Someone; your edit was not '
        'applied.',
      );
      final row = await (backend.db.select(
        backend.db.expenses,
      )..where((table) => table.id.equals(seedGroceriesId))).getSingle();
      expect(row.description, 'Server groceries v5');
      expect(row.serverVersion, 5);
      expect(server.handlerErrors, isEmpty);
    });
  });

  test(
    '422 validation rejection restores snapshot with actorless notice',
    () async {
      await runWithFakeBackend(restoredSession: _session, (backend) async {
        final fixture = seedGroupWithPlan();
        final server = backend.server
          ..onRequest(
            'GET',
            '/v1/sync/bootstrap',
            (_) => ScriptedHttpResponse.json(fixture.bootstrap().toJson()),
          )
          ..onRequest('PATCH', '/v1/expenses/$seedGroceriesId', (_) async {
            return ScriptedHttpResponse.problem(<String, dynamic>{
              'type': 'https://teilo.example.com/problems/validation',
              'title': 'Validation failed',
              'status': 422,
              'code': 'validation_error',
              'detail': 'Sensitive validation detail',
            }, statusCode: 422);
          })
          ..onRequest(
            'GET',
            '/v1/groups/$seedGroupId/snapshot',
            (_) => ScriptedHttpResponse.json(fixture.snapshot().toJson()),
          )
          ..onRequest(
            'GET',
            '/v1/sync',
            (_) => ScriptedHttpResponse.json(_emptyPull().toJson()),
          );

        await backend.boot();
        await waitFor(
          () => backend.bootState is BootReadyAuthenticated,
          description: 'signed-in boot ready',
        );
        backend.keepAlive(expensesRepositoryProvider);
        final draft = await _localDraft(
          backend,
          title: 'Rejected invalid edit',
        );
        await backend.container
            .read(expensesRepositoryProvider)
            .update(seedGroceriesId, draft, 1);

        const expectedNotice = ValidationRejectedNotice(
          entityType: 'expense',
          groupId: seedGroupId,
          entityId: seedGroceriesId,
          problemCode: 'validation_error',
        );
        await waitFor(() async {
          final notice = backend.container
              .read(noticeControllerProvider)
              .current;
          final rows = await backend.db.outboxDao.getAll();
          return rows.isEmpty && notice == expectedNotice;
        }, description: 'validation rejection notice and restore');

        final notice = backend.container
            .read(noticeControllerProvider)
            .current!;
        expect(notice, expectedNotice);
        expect(notice, isNot(isA<ConflictNotice>()));
        expect(notice.toString(), isNot(contains('Sensitive')));
        final row = await (backend.db.select(
          backend.db.expenses,
        )..where((table) => table.id.equals(seedGroceriesId))).getSingle();
        expect(row.description, 'Cabin groceries');
        expect(row.serverVersion, 1);
        expect(await backend.db.outboxDao.getAll(), isEmpty);
        final l10n = lookupAppLocalizations(const Locale('en'));
        final names = await resolveNoticeNames(
          db: backend.db,
          event: notice,
          l10n: l10n,
        );
        expect(names.actorName, isNull);
        expect(
          noticeCopyForEvent(l10n, notice, names: names),
          l10n.errorUnknown,
        );
        expect(
          server.recordedRequests
              .where(
                (request) => request.path == '/v1/groups/$seedGroupId/snapshot',
              )
              .length,
          1,
        );
        expect(server.handlerErrors, isEmpty);
      });
    },
  );

  test(
    'membership rejection marks group left and drops all pending group rows',
    () async {
      await runWithFakeBackend(restoredSession: _session, (backend) async {
        final fixture = seedGroupWithPlan();
        final server = backend.server
          ..onRequest(
            'GET',
            '/v1/sync/bootstrap',
            (_) => ScriptedHttpResponse.json(fixture.bootstrap().toJson()),
          )
          ..onRequest('PATCH', '/v1/expenses/$seedGroceriesId', (_) async {
            return ScriptedHttpResponse.problem(<String, dynamic>{
              'type': 'about:blank',
              'title': 'Not found',
              'status': 404,
              'code': 'not_member',
            }, statusCode: 404);
          })
          ..onRequest(
            'GET',
            '/v1/sync',
            (_) => ScriptedHttpResponse.json(_emptyPull(cursor: 10).toJson()),
          );

        await backend.boot();
        await waitFor(
          () => backend.bootState is BootReadyAuthenticated,
          description: 'signed-in boot ready',
        );
        backend.connectivity.emitOffline();
        await waitFor(
          () => backend.syncState.status == const SyncStatus.offline(),
          description: 'offline status',
        );
        backend
          ..keepAlive(expensesRepositoryProvider)
          ..keepAlive(groupsRepositoryProvider);
        final draft = await _localDraft(
          backend,
          title: 'Pending edit after removal',
        );
        await backend.container
            .read(expensesRepositoryProvider)
            .update(seedGroceriesId, draft, 1);
        await backend.container
            .read(groupsRepositoryProvider)
            .setSimplify(seedGroupId, false);
        expect(await backend.db.outboxDao.getAll(), hasLength(2));

        backend.connectivity.emitOnline();
        const expectedNotice = LeftGroupNotice(
          groupId: seedGroupId,
          entityType: 'expense',
          entityId: seedGroceriesId,
        );
        await waitFor(() async {
          final notice = backend.container
              .read(noticeControllerProvider)
              .current;
          final rows = await backend.db.outboxDao.getAll();
          return rows.isEmpty &&
              notice == expectedNotice &&
              backend.syncState.status == const SyncStatus.idle();
        }, description: 'membership rejection notice and left marker');

        final membership = await backend.db.groupMembersDao.getMember(
          seedGroupId,
          seedSelfId,
        );
        expect(membership, isNotNull);
        expect(membership!.leftAt, isNotNull);
        expect(await backend.db.outboxDao.getAll(), isEmpty);
        expect(await backend.db.groupsDao.getGroup(seedGroupId), isNotNull);
        expect(
          await backend.db.expensesDao.getExpenses(seedGroupId),
          hasLength(2),
        );
        expect(
          server.recordedRequests.where(
            (request) =>
                request.method == 'GET' &&
                request.path == '/v1/groups/$seedGroupId/snapshot',
          ),
          isEmpty,
        );
        expect(
          server.recordedRequests.where(
            (request) =>
                request.method == 'PATCH' &&
                request.path == '/v1/groups/$seedGroupId',
          ),
          isEmpty,
        );
        expect(
          server.recordedRequests
              .where(
                (request) =>
                    request.method == 'PATCH' &&
                    request.path == '/v1/expenses/$seedGroceriesId',
              )
              .length,
          1,
        );
        final notice = backend.container
            .read(noticeControllerProvider)
            .current!;
        final l10n = lookupAppLocalizations(const Locale('en'));
        expect(noticeCopyForEvent(l10n, notice), l10n.noticeLeftGroupRejected);
        expect(server.handlerErrors, isEmpty);
      });
    },
  );
}
