import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/api/api.dart' as api;
import 'package:teilo/core/auth/auth_gateway.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/ledger/balance_calculator.dart'
    show ExpenseLedgerRow;
import 'package:teilo/core/ledger/debt_simplifier.dart';
import 'package:teilo/core/ledger/group_ledger.dart';
import 'package:teilo/core/sync/outbox.dart';
import 'package:teilo/core/sync/sync_state.dart';
import 'package:teilo/core/time/operational_timings.dart';
import 'package:teilo/features/groups/data/groups_repository.dart';
import 'package:teilo/features/settle/data/settle_repository.dart';
import 'package:teilo/features/settle/presentation/settle_up_screen.dart';
import 'package:teilo/features/settle/presentation/widgets/payment_lane.dart';
import 'package:teilo/features/settle/presentation/widgets/settlement_row.dart';

import '../../core/database/database_test_utils.dart';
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

final DateTime _stamp = DateTime.utc(2026, 12, 19, 12);

api.Settlement _settlementFromBody(Map<String, dynamic> body) {
  return api.Settlement(
    id: body['id'] as String,
    groupId: body['group_id'] as String,
    fromUserId: body['from_user_id'] as String,
    toUserId: body['to_user_id'] as String,
    amountMinor: body['amount_minor'] as int,
    currency: 'EUR',
    settlementDate: body['settlement_date'] as String,
    note: body['note'] as String?,
    createdBy: seedSelfId,
    version: 1,
    createdAt: _stamp,
    updatedAt: _stamp,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'toggle persists simplify, record all creates settlements and leaves the '
    'group settled after reconnect',
    (tester) async {
      final fixture = seedGroupWithPlan();
      final backend = await startWidgetBackend(
        tester,
        restoredSession: _session,
      );
      final server = backend.server
        ..onRequest(
          'GET',
          '/v1/sync/bootstrap',
          (_) => ScriptedHttpResponse.json(fixture.bootstrap().toJson()),
        )
        ..onRequest('PATCH', '/v1/groups/$seedGroupId', (request) async {
          final body = request.decodedBody! as Map<String, dynamic>;
          expect(body['base_version'], 1);
          return ScriptedHttpResponse.json(
            api.Group(
              id: seedGroupId,
              name: body['name'] as String,
              currency: body['currency'] as String,
              icon: body['icon'] as String,
              color: body['color'] as int,
              simplifyDebts: body['simplify_debts'] as bool,
              createdBy: seedSelfId,
              version: 2,
              createdAt: _stamp,
              updatedAt: _stamp,
            ).toJson(),
          );
        })
        ..onRequest('POST', '/v1/settlements', (request) async {
          final body = request.decodedBody! as Map<String, dynamic>;
          return ScriptedHttpResponse.json(
            _settlementFromBody(body).toJson(),
            statusCode: 201,
          );
        })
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

      await runBackendAction(tester, backend.boot);
      await pumpBackendUntil(
        tester,
        () => backend.bootState is BootReadyAuthenticated,
        description: 'signed-in boot ready',
      );
      await runBackendAction(tester, () async {
        backend.connectivity.emitOffline();
        await waitFor(
          () => backend.syncState.status == const SyncStatus.offline(),
          description: 'offline status',
        );
      });
      backend
        ..keepAlive(balancesProvider(seedGroupId))
        ..keepAlive(groupsListProvider);
      await pumpBackendApp(
        tester,
        backend,
        location: '/groups/$seedGroupId/settle',
      );
      await pumpBackendUntil(
        tester,
        () =>
            find.byType(SettleUpScreen).evaluate().isNotEmpty &&
            find.text('2 PAYMENTS · SAVES 1').evaluate().isNotEmpty,
        description: 'simplified settle plan renders',
      );
      await pumpFrames(tester);
      expect(find.byType(PaymentLane), findsNWidgets(2));
      expect(find.text('2 PAYMENTS · SAVES 1'), findsOneWidget);
      expect(find.text('RECORD ALL 2 PAYMENTS'), findsOneWidget);
      var lanes = tester
          .widgetList<PaymentLane>(find.byType(PaymentLane))
          .toList();
      expect(lanes[0].transfer.from, seedCaraId);
      expect(lanes[0].transfer.to, seedSelfId);
      expect(lanes[0].transfer.amountMinor, 1200);
      expect(lanes[1].transfer.to, seedBobId);
      expect(lanes[1].transfer.amountMinor, 600);

      await tester.tap(find.text('DIRECT'));
      await pumpFrames(tester);
      await pumpBackendUntil(
        tester,
        () =>
            find
                .text('3 DIRECT IOUS · PAID AS THEY STAND')
                .evaluate()
                .isNotEmpty &&
            backend.container.read(groupsListProvider).value != null,
        description: 'direct plan note renders',
      );
      expect(find.byType(PaymentLane), findsNWidgets(3));
      expect(find.text('3 DIRECT IOUS · PAID AS THEY STAND'), findsOneWidget);
      lanes = tester.widgetList<PaymentLane>(find.byType(PaymentLane)).toList();
      expect(
        lanes.map(
          (lane) =>
              '${lane.transfer.from}->${lane.transfer.to}:'
              '${lane.transfer.amountMinor}',
        ),
        <String>[
          '$seedCaraId->$seedBobId:800',
          '$seedBobId->$seedSelfId:200',
          '$seedCaraId->$seedSelfId:1000',
        ],
      );
      final localDirect = await backend.db.groupsDao.getGroup(seedGroupId);
      expect(localDirect!.simplifyDebts, isFalse);
      final directOutbox = await backend.db.outboxDao.get(
        OutboxScopeKeys.group(seedGroupId),
      );
      expect(directOutbox, isNotNull);
      expect(directOutbox!.op, OutboxOps.update);
      expect(directOutbox.baseVersion, 1);
      expect(
        (jsonDecode(directOutbox.payload!)
            as Map<String, dynamic>)['simplify_debts'],
        isFalse,
      );

      await tester.tap(find.text('SIMPLIFIED'));
      await pumpFrames(tester);
      await pumpBackendUntil(
        tester,
        () =>
            find.text('2 PAYMENTS · SAVES 1').evaluate().isNotEmpty &&
            backend.container.read(groupsListProvider).value != null,
        description: 'simplified plan note restored',
      );
      expect(find.byType(PaymentLane), findsNWidgets(2));
      final localSimplified = await backend.db.groupsDao.getGroup(seedGroupId);
      expect(localSimplified!.simplifyDebts, isTrue);
      final coalescedOutbox = await backend.db.outboxDao.get(
        OutboxScopeKeys.group(seedGroupId),
      );
      expect(coalescedOutbox, isNotNull);
      expect(coalescedOutbox!.localSeq, greaterThan(directOutbox.localSeq));
      expect(
        (jsonDecode(coalescedOutbox.payload!)
            as Map<String, dynamic>)['simplify_debts'],
        isTrue,
      );
      expect(await backend.db.outboxDao.getAll(), hasLength(1));

      await tester.tap(find.byKey(const Key('settle-record-all')));
      await tester.pump();
      expect(find.byKey(const Key('record-all-overlay')), findsOneWidget);
      expect(find.byKey(const Key('record-all-check')), findsOneWidget);
      expect(find.text('2 payments · Cabin Weekend'), findsOneWidget);
      await tester.pump(
        OperationalTimings.settleRecordedOverlayHold +
            const Duration(milliseconds: 1),
      );
      await pumpBackendUntil(
        tester,
        () =>
            backendRouterPath(backend) == '/groups/$seedGroupId' &&
            backendRouterUri(backend).queryParameters['tab'] == 'payments' &&
            find.byType(SettlementRow).evaluate().length == 2 &&
            find.text('Syncing · ').evaluate().length == 2,
        timeout: const Duration(seconds: 10),
        description: 'record all writes rows and returns to Payments',
      );
      final recordedSettlements = await tester.runAsync(
        () => backend.db.settlementsDao.getSettlements(seedGroupId),
      );
      expect(recordedSettlements, hasLength(2));
      final recordedOutbox = await tester.runAsync(
        () => backend.db.outboxDao.getAll(),
      );
      expect(recordedOutbox, hasLength(3));
      expect(find.byKey(const Key('group-fab')), findsNothing);

      final pendingBefore = (await tester.runAsync(
        () => backend.db.outboxDao.getAll(),
      ))!;
      expect(pendingBefore, hasLength(3));
      expect(pendingBefore.first.scopeKey, OutboxScopeKeys.group(seedGroupId));
      expect(pendingBefore.first.entityType, OutboxEntityTypes.group);
      for (final row in pendingBefore.skip(1)) {
        expect(row.entityType, OutboxEntityTypes.settlement);
        expect(row.op, OutboxOps.create);
        expect(
          row.scopeKey,
          OutboxScopeKeys.settlement(seedGroupId, row.entityId),
        );
      }
      final opIds = <String>[for (final row in pendingBefore) row.opId];
      final settlementIds = <String>[
        for (final row in pendingBefore.skip(1)) row.entityId,
      ];
      final settlementDate =
          (jsonDecode(pendingBefore[1].payload!)
                  as Map<String, dynamic>)['settlement_date']
              as String;

      final balances = backend.container.read(balancesProvider(seedGroupId));
      expect(balances.value, isNotNull);
      final balanceData = balances.value!;
      expect(balanceData.plan, isEmpty);
      expect(balanceData.netRows.every((row) => row.netMinor == 0), isTrue);
      final groups = backend.container.read(groupsListProvider).value!;
      expect(groups.settledGroups.map((row) => row.id), contains(seedGroupId));
      expect(groups.openGroups.any((row) => row.id == seedGroupId), isFalse);

      await runBackendAction(tester, () async {
        backend.connectivity.emitOnline();
      });
      await pumpBackendUntil(tester, () async {
        final rows = await backend.db.outboxDao.getAll();
        final group = await backend.db.groupsDao.getGroup(seedGroupId);
        return rows.isEmpty &&
            group?.serverVersion == 2 &&
            backend.syncState.pendingCount == 0 &&
            backend.syncState.status == const SyncStatus.idle() &&
            backend.syncState.lastSyncedAt != null;
      }, description: 'reconnect drains group update and settlements');
      await pumpFrames(tester, frames: 12);
      expect(find.text('Syncing · '), findsNothing);

      final mutations = server.recordedRequests
          .where((request) => request.method != 'GET')
          .toList();
      expect(
        mutations
            .map((request) => '${request.method} ${request.path}')
            .toList(),
        <String>[
          'PATCH /v1/groups/$seedGroupId',
          'POST /v1/settlements',
          'POST /v1/settlements',
        ],
      );
      expect(
        mutations.map((request) => request.idempotencyKey).toList(),
        opIds,
      );
      expect(mutations[0].decodedBody, <String, dynamic>{
        'name': seedGroupName,
        'currency': 'EUR',
        'icon': 'home',
        'color': 1,
        'simplify_debts': true,
        'base_version': 1,
      });
      expect(mutations[1].decodedBody, <String, dynamic>{
        'id': settlementIds[0],
        'group_id': seedGroupId,
        'from_user_id': seedCaraId,
        'to_user_id': seedSelfId,
        'amount_minor': 1200,
        'settlement_date': settlementDate,
        'note': null,
      });
      expect(mutations[2].decodedBody, <String, dynamic>{
        'id': settlementIds[1],
        'group_id': seedGroupId,
        'from_user_id': seedCaraId,
        'to_user_id': seedBobId,
        'amount_minor': 600,
        'settlement_date': settlementDate,
        'note': null,
      });
      expect(
        server.recordedRequests
            .where(
              (request) =>
                  request.method == 'GET' && request.path == '/v1/sync',
            )
            .single
            .query,
        <String, String>{'cursor': '10', 'limit': '500'},
      );
      expect(await backend.db.localMetaDao.get(LocalMetaKeys.cursor), '11');
      final rows = await backend.db.settlementsDao.getSettlements(seedGroupId);
      expect(rows, hasLength(2));
      expect(rows.every((row) => !row.deleted), isTrue);
      expect(rows.map((row) => row.id).toSet(), settlementIds.toSet());
      final finalBalances = backend.container
          .read(balancesProvider(seedGroupId))
          .value!;
      expect(finalBalances.plan, isEmpty);
      expect(finalBalances.netRows.every((row) => row.netMinor == 0), isTrue);
      expect(server.handlerErrors, isEmpty);
    },
  );

  test(
    'seedGroupWithPlan seeds a three-member simplified/direct fixture',
    () async {
      final db = openTestDatabase();
      addTearDown(db.close);
      final fixture = seedGroupWithPlan();
      await fixture.seed(db);

      final group = await db.groupsDao.getGroup(seedGroupId);
      expect(group, isNotNull);
      expect(group!.name, seedGroupName);
      expect(group.simplifyDebts, isTrue);
      expect(await db.profilesDao.getProfile(seedSelfId), isNotNull);
      expect(await db.profilesDao.getProfile(seedBobId), isNotNull);
      expect(await db.profilesDao.getProfile(seedCaraId), isNotNull);
      expect(await db.groupMembersDao.getMembers(seedGroupId), hasLength(3));
      expect(await db.activitiesDao.getActivities(seedGroupId), hasLength(1));
      final expenses = await db.expensesDao.getExpenses(seedGroupId);
      expect(expenses, hasLength(2));
      final ledgerRows = <ExpenseLedgerRow>[];
      for (final expense in expenses) {
        final payers = <String, int>{
          for (final payer in await db.expensesDao.getPayers(expense.id))
            payer.userId: payer.amountMinor,
        };
        final splits = <String, int>{
          for (final split in await db.expensesDao.getSplits(expense.id))
            split.userId: split.amountMinor,
        };
        ledgerRows.add(ExpenseLedgerRow(payers: payers, splits: splits));
      }
      final ledger = GroupLedger(
        members: const <String>[seedSelfId, seedBobId, seedCaraId],
        expenses: ledgerRows,
        currentUserId: seedSelfId,
      );
      expect(ledger.standWhere(seedSelfId), 1200);
      expect(ledger.standWhere(seedBobId), 600);
      expect(ledger.standWhere(seedCaraId), -1800);
      expect(ledger.plan(true), hasLength(2));
      expect(ledger.plan(false), hasLength(3));
    },
  );

  test(
    'record all rolls back settlement rows and outbox rows together',
    () async {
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
            'GET',
            '/v1/sync',
            (_) => ScriptedHttpResponse.json(
              const api.SyncPullResponse(
                cursor: 10,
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
        backend.connectivity.emitOffline();
        await waitFor(
          () => backend.syncState.status == const SyncStatus.offline(),
          description: 'offline status',
        );
        backend.keepAlive(settleRepositoryProvider);
        await backend.db.customStatement(
          'CREATE TRIGGER fail_second_settlement BEFORE INSERT ON settlements '
          "WHEN NEW.to_user_id = '$seedBobId' "
          "BEGIN SELECT RAISE(ABORT, 'boom'); END;",
        );
        final plan = <Transfer>[
          const Transfer(from: seedCaraId, to: seedSelfId, amountMinor: 1200),
          const Transfer(from: seedCaraId, to: seedBobId, amountMinor: 600),
        ];
        await expectLater(
          backend.container
              .read(settleRepositoryProvider)
              .recordAll(seedGroupId, plan),
          throwsA(isA<Exception>()),
        );
        expect(
          await backend.db.settlementsDao.getSettlements(seedGroupId),
          isEmpty,
        );
        expect(await backend.db.outboxDao.getAll(), isEmpty);
        expect(backend.syncState.pendingCount, 0);
        expect(server.handlerErrors, isEmpty);
      });
    },
  );
}
