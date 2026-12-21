import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/api/api.dart' as api;
import 'package:teilo/core/auth/auth_gateway.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/core/sync/group_snapshot_refresher.dart';
import 'package:teilo/core/sync/notice_controller.dart';
import 'package:teilo/core/sync/sync_state.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/features/expenses/data/expenses_repository.dart';
import 'package:teilo/features/expenses/domain/expense_draft.dart';
import 'package:teilo/features/groups/data/groups_repository.dart';
import 'package:teilo/features/groups/presentation/group_detail_screen.dart';
import 'package:teilo/features/groups/presentation/groups_screen.dart';

import '../../support/fake_backend.dart';
import '../../support/scripted_api_server.dart';
import '../../support/seed.dart';
import 'integration_helpers.dart';

const AuthSession _session = AuthSession(
  userId: seedSelfId,
  accessToken: 'access-token-1',
  refreshToken: 'refresh-token-1',
  email: 'alice@example.com',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'pulled own member delete switches live group detail to read-only and '
    'updates Groups, Friends, Activity and Left groups',
    (tester) async {
      final fixture = seedGroupWithPlan();
      final backend = await startWidgetBackend(
        tester,
        restoredSession: _session,
      );
      final server = backend.server;
      var pullIndex = 0;
      final hiddenExpense = fixture.expenses(
        versionOverride: 5,
        trainDescription: 'Post-leave hidden edit',
      )[1];
      server
        ..onRequest(
          'GET',
          '/v1/sync/bootstrap',
          (_) => ScriptedHttpResponse.json(fixture.bootstrap().toJson()),
        )
        ..onRequest('PATCH', '/v1/expenses/$seedGroceriesId', (_) async {
          return ScriptedHttpResponse.problem(<String, dynamic>{
            'type': 'about:blank',
            'title': 'Unavailable',
            'status': 503,
            'code': 'unavailable',
          }, statusCode: 503);
        })
        ..onRequest('GET', '/v1/sync', (_) async {
          pullIndex++;
          if (pullIndex == 1) {
            return ScriptedHttpResponse.json(
              const api.SyncPullResponse(
                cursor: 12,
                hasMore: false,
                changes: <api.SyncChange>[
                  api.SyncChange(
                    seq: 11,
                    type: 'group_member',
                    id: seedSelfId,
                    groupId: seedGroupId,
                    op: 'delete',
                    version: 2,
                    data: <String, dynamic>{'deleted': true, 'version': 2},
                  ),
                ],
              ).toJson(),
            );
          }
          if (pullIndex == 2) {
            return ScriptedHttpResponse.json(
              api.SyncPullResponse(
                cursor: 13,
                hasMore: false,
                changes: <api.SyncChange>[
                  api.SyncChange(
                    seq: 12,
                    type: 'expense',
                    id: hiddenExpense.id,
                    groupId: seedGroupId,
                    op: 'upsert',
                    version: hiddenExpense.version,
                    data: hiddenExpense.toJson(),
                  ),
                ],
              ).toJson(),
            );
          }
          return ScriptedHttpResponse.json(
            const api.SyncPullResponse(
              cursor: 13,
              hasMore: false,
              changes: <api.SyncChange>[],
            ).toJson(),
          );
        });

      await runBackendAction(tester, backend.boot);
      await pumpBackendUntil(
        tester,
        () => backend.bootState is BootReadyAuthenticated,
        description: 'signed-in boot ready',
      );
      await pumpBackendApp(tester, backend, location: '/groups/$seedGroupId');
      await pumpFrames(tester);

      expect(find.byType(GroupDetailScreen), findsOneWidget);
      expect(find.text('Cabin groceries'), findsOneWidget);
      expect(find.text('Group train tickets'), findsOneWidget);
      expect(find.byKey(const Key('group-settings')), findsOneWidget);
      expect(find.byKey(const Key('group-fab')), findsOneWidget);
      expect(
        find.text('You left this group. Its history stays on this device.'),
        findsNothing,
      );

      await runBackendAction(tester, () async {
        backend.connectivity.emitOffline();
        await waitFor(
          () => backend.syncState.status == const SyncStatus.offline(),
          description: 'offline status',
        );
        backend.keepAlive(expensesRepositoryProvider);
        final expense = (await backend.db.expensesDao.getExpense(
          seedGroceriesId,
        ))!;
        final payers = <String, int>{
          for (final payer in await backend.db.expensesDao.getPayers(
            seedGroceriesId,
          ))
            payer.userId: payer.amountMinor,
        };
        final splits = <String, int>{
          for (final split in await backend.db.expensesDao.getSplits(
            seedGroceriesId,
          ))
            split.userId: split.amountMinor,
        };
        final draft = ExpenseDraft.fromExpense(
          expense: expense,
          payers: payers,
          splits: splits,
          memberIds: const <String>[seedSelfId, seedBobId, seedCaraId],
          currentUserId: seedSelfId,
        ).withTitle('Offline edit before removal');
        await backend.container
            .read(expensesRepositoryProvider)
            .update(seedGroceriesId, draft, 1);
      });
      await pumpBackendUntil(
        tester,
        () => backend.syncState.pendingCount == 1,
        description: 'pending offline edit queued',
      );
      expect(await backend.db.outboxDao.getAll(), hasLength(1));

      await runBackendAction(tester, () async {
        backend.connectivity.emitOnline();
      });
      const expectedNotice = LeftGroupNotice(
        groupId: seedGroupId,
        entityType: 'expense',
        entityId: seedGroceriesId,
      );
      await pumpBackendUntil(tester, () async {
        final member = await backend.db.groupMembersDao.getMember(
          seedGroupId,
          seedSelfId,
        );
        final rows = await backend.db.outboxDao.getAll();
        final notice = backend.container.read(noticeControllerProvider).current;
        return member?.leftAt != null &&
            rows.isEmpty &&
            notice == expectedNotice;
      }, description: 'own delete pulled and pending edit rejected');
      await pumpFrames(tester);

      expect(find.text('LEFT · READ-ONLY'), findsOneWidget);
      expect(find.byKey(const Key('group-readonly-lock')), findsOneWidget);
      expect(find.byKey(const Key('group-settings')), findsNothing);
      expect(find.byKey(const Key('group-fab')), findsNothing);
      expect(
        find.text('You left this group. Its history stays on this device.'),
        findsOneWidget,
      );
      expect(find.text('Cabin groceries'), findsNothing);
      expect(find.text('Offline edit before removal'), findsOneWidget);
      expect(find.text('Group train tickets'), findsOneWidget);

      await tester.tap(find.text('BALANCES'));
      await pumpFrames(tester);
      final cta = tester.widget<TeiloCta>(
        find.byKey(const Key('balances-settle-cta')),
      );
      expect(cta.state, TeiloCtaState.disabled);
      expect(cta.label, 'Read-only');
      expect(find.byKey(const Key('balances-record-payment')), findsNothing);
      expect(find.byKey(const Key('balances-net-list')), findsOneWidget);

      await goBackend(
        tester,
        backend,
        '/groups/$seedGroupId/expenses/$seedGroceriesId',
      );
      await pumpBackendUntil(
        tester,
        () => find
            .byKey(const Key('expense-detail-screen'))
            .evaluate()
            .isNotEmpty,
        description: 'expense detail opens read-only',
      );
      expect(find.byKey(const Key('expense-detail-screen')), findsOneWidget);
      expect(
        find.byKey(const Key('expense-detail-readonly-lock')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('expense-detail-edit')), findsNothing);
      expect(find.byKey(const Key('expense-detail-delete')), findsNothing);
      expect(find.byKey(const Key('comments-readonly-note')), findsOneWidget);
      expect(find.byKey(const Key('comment-input')), findsNothing);

      await runBackendAction(tester, () async {
        unawaited(backend.syncNow());
      });
      await pumpBackendUntil(
        tester,
        () =>
            pullIndex >= 2 &&
            backend.syncState.status == const SyncStatus.idle(),
        description: 'post-leave pull settles',
      );
      final train = await (backend.db.select(
        backend.db.expenses,
      )..where((table) => table.id.equals(seedTrainId))).getSingle();
      expect(train.description, 'Group train tickets');
      expect(train.serverVersion, 1);
      expect(
        server.recordedRequests.where(
          (request) =>
              request.method == 'GET' &&
              request.path == '/v1/groups/$seedGroupId/snapshot',
        ),
        isEmpty,
      );

      await goBackend(tester, backend, '/groups');
      await pumpBackendUntil(
        tester,
        () => find.byKey(const Key('groups-empty-cta')).evaluate().isNotEmpty,
        description: 'left group removed from Groups',
      );
      expect(find.byType(GroupsScreen), findsOneWidget);
      expect(find.text(seedGroupName), findsNothing);

      await goBackend(tester, backend, '/friends');
      await pumpBackendUntil(
        tester,
        () => find.byKey(const Key('friends-empty')).evaluate().isNotEmpty,
        description: 'left group removed from Friends',
      );
      expect(find.text('Bob'), findsNothing);
      expect(find.text('Cara'), findsNothing);

      await goBackend(tester, backend, '/activity');
      await pumpBackendUntil(
        tester,
        () => find.byKey(const Key('activity-empty')).evaluate().isNotEmpty,
        description: 'left group removed from Activity',
      );
      expect(find.text('Group train tickets'), findsNothing);
      expect(find.text(seedGroupName), findsNothing);

      await goBackend(tester, backend, '/account/left-groups');
      await pumpBackendUntil(
        tester,
        () => find
            .byKey(const ValueKey<String>('left-group-row-$seedGroupId'))
            .evaluate()
            .isNotEmpty,
        description: 'left group listed in Left groups',
      );
      expect(find.text(seedGroupName), findsOneWidget);
      expect(find.text('Read-only'), findsOneWidget);
      expect(find.text('LEFT'), findsOneWidget);
      expect(server.handlerErrors, isEmpty);
    },
  );

  test('local leave clears resync queue and queued resync never snapshots left '
      'group history', () async {
    final previousOverrides = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() {
      HttpOverrides.global = previousOverrides;
    });
    await runWithFakeBackend(restoredSession: _session, (backend) async {
      final fixture = seedGroupWithPlan();
      final server = backend.server
        ..onRequest(
          'GET',
          '/v1/sync/bootstrap',
          (_) => ScriptedHttpResponse.json(fixture.bootstrap().toJson()),
        )
        ..onRequest(
          'DELETE',
          '/v1/groups/$seedGroupId/members/$seedSelfId',
          (_) => ScriptedHttpResponse.json(
            const api.DeletedEntity(
              id: seedSelfId,
              deleted: true,
              version: 2,
            ).toJson(),
          ),
        )
        ..onRequest(
          'GET',
          '/v1/groups/$seedGroupId/snapshot',
          (_) => ScriptedHttpResponse.json(fixture.snapshot().toJson()),
        )
        ..onRequest(
          'GET',
          '/v1/sync',
          (_) => ScriptedHttpResponse.json(
            const api.SyncPullResponse(
              cursor: 11,
              hasMore: false,
              changes: <api.SyncChange>[],
            ).toJson(),
          ),
        );

      await backend.boot();
      await waitFor(
        () => backend.bootState is BootReadyAuthenticated,
        description: 'signed-in boot ready',
      );
      backend.keepAlive(groupsRepositoryProvider);
      await addResyncGroupId(backend.db, seedGroupId);
      await backend.container
          .read(groupsRepositoryProvider)
          .leaveGroup(seedGroupId);
      expect(await readResyncGroupIds(backend.db), isEmpty);
      await waitFor(() async {
        final rows = await backend.db.outboxDao.getAll();
        return rows.isEmpty &&
            backend.syncState.status == const SyncStatus.idle();
      }, description: 'leave request drains');

      await addResyncGroupId(backend.db, seedGroupId);
      await backend.syncNow();
      expect(await readResyncGroupIds(backend.db), isEmpty);
      expect(
        server.recordedRequests.where(
          (request) =>
              request.method == 'GET' &&
              request.path == '/v1/groups/$seedGroupId/snapshot',
        ),
        isEmpty,
      );
      final membership = await backend.db.groupMembersDao.getMember(
        seedGroupId,
        seedSelfId,
      );
      expect(membership, isNotNull);
      expect(membership!.leftAt, isNotNull);
      expect(await backend.db.groupsDao.getGroup(seedGroupId), isNotNull);
      expect(
        await backend.db.expensesDao.getExpenses(seedGroupId),
        hasLength(2),
      );
      expect(await readResyncGroupIds(backend.db), isEmpty);
      expect(server.handlerErrors, isEmpty);
    });
  });
}
