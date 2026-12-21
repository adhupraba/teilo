import 'dart:convert';

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/api/api.dart' as api;
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/ledger/debt_simplifier.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/sync/push_engine.dart';
import 'package:teilo/core/sync/sync_controller.dart';
import 'package:teilo/core/sync/sync_state.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/groups/data/groups_repository.dart';
import 'package:teilo/features/groups/presentation/group_detail_screen.dart';
import 'package:teilo/features/settle/data/settle_repository.dart';
import 'package:teilo/features/settle/presentation/record_payment_sheet.dart';
import 'package:teilo/features/settle/presentation/settle_up_screen.dart';
import 'package:teilo/features/settle/presentation/widgets/payment_lane.dart';
import 'package:teilo/features/settle/presentation/widgets/settlement_row.dart';
import 'package:teilo/features/settle/presentation/widgets/stand_where_card.dart';

import '../../core/sync/sync_test_helpers.dart'
    show FakeGroupSnapshotRefresher, testGroupDto, testSettlementDto;
import '../../support/fake_api.dart';
import '../../support/fake_clock.dart';
import '../../support/golden.dart';
import 'settle_test_helpers.dart';

Future<void> _waitUntil(bool Function() predicate) async {
  for (var attempt = 0; attempt < 400; attempt++) {
    if (predicate()) {
      return;
    }
    await Future<void>.delayed(const Duration(milliseconds: 2));
  }
  fail('Timed out waiting for provider state');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CurrencyCatalog catalog;
  setUpAll(() async {
    catalog = await CurrencyCatalog.fromAsset();
  });

  group('SettleRepository and plan', () {
    test(
      'recordAll creates N pending rows in one transaction and zeroes balances',
      () async {
        final db = openGroupsTestDb();
        await seedGroupDetailFixture(db);
        final sync = TestSyncController(const SyncState());
        final container = createGroupDetailContainer(
          db: db,
          catalog: catalog,
          clock: testGroupsClock(),
          syncController: sync,
        );
        addTearDown(container.dispose);
        final balancesSub = container.listen(
          balancesProvider('g-eur'),
          (_, _) {},
        );
        addTearDown(balancesSub.close);
        final paymentsSub = container.listen(
          paymentsProvider('g-eur'),
          (_, _) {},
        );
        addTearDown(paymentsSub.close);
        final initial = (await container.read(
          balancesProvider('g-eur').future,
        ))!;
        final plan = initial.plan;
        expect(plan, hasLength(2));

        final ids = await container
            .read(settleRepositoryProvider)
            .recordAll('g-eur', plan);
        expect(ids, hasLength(2));
        expect(ids.toSet(), hasLength(2));

        final rows = await db.settlementsDao.getSettlements('g-eur');
        expect(rows, hasLength(2));
        expect(rows.map((row) => row.id).toSet(), ids.toSet());
        expect(rows.map((row) => row.settlementDate).toSet(), <String>{
          '2026-12-19',
        });
        expect(rows.map((row) => row.amountMinor).toSet(), <int>{2070, 1860});
        expect(rows.every((row) => row.currency == 'EUR'), isTrue);
        expect(rows.every((row) => row.createdBy == 'user-1'), isTrue);

        final outbox = await db.outboxDao.getAll();
        expect(outbox, hasLength(2));
        expect(outbox.every((row) => row.entityType == 'settlement'), isTrue);
        expect(outbox.every((row) => row.op == 'create'), isTrue);
        expect(outbox.every((row) => row.groupId == 'g-eur'), isTrue);
        final payload =
            jsonDecode(outbox.first.payload!) as Map<String, dynamic>;
        expect(payload['settlement_date'], '2026-12-19');
        expect(payload['group_id'], 'g-eur');

        final payments = container.read(paymentsProvider('g-eur')).value!;
        expect(payments, hasLength(2));
        expect(payments.every((row) => row.pending), isTrue);
        expect(sync.calls, contains('kick'));

        await _waitUntil(
          () =>
              container.read(balancesProvider('g-eur')).value?.plan.isEmpty ??
              false,
        );
        final updated = container.read(balancesProvider('g-eur')).value!;
        expect(updated.plan, isEmpty);
        expect(updated.netRows.every((row) => row.netMinor == 0), isTrue);
        expect(updated.expenseCount, 4);

        final listSub = container.listen(groupsListProvider, (_, _) {});
        addTearDown(listSub.close);
        final list = await container.read(groupsListProvider.future);
        expect(list.settledGroups.map((row) => row.id), contains('g-eur'));
        expect(list.openGroups.any((row) => row.id == 'g-eur'), isFalse);
      },
    );

    test('recordAll rolls back rows and outbox on failure', () async {
      final db = openGroupsTestDb();
      await seedGroupDetailFixture(db);
      final sync = TestSyncController(const SyncState());
      final container = createGroupDetailContainer(
        db: db,
        catalog: catalog,
        clock: testGroupsClock(),
        syncController: sync,
      );
      addTearDown(container.dispose);
      await db.customStatement(
        'CREATE TRIGGER fail_second_settlement BEFORE INSERT ON settlements '
        "WHEN NEW.to_user_id = 'meera' BEGIN SELECT RAISE(ABORT, 'boom'); END;",
      );
      final plan = <Transfer>[
        const Transfer(from: 'user-1', to: 'bob', amountMinor: 100),
        const Transfer(from: 'user-1', to: 'meera', amountMinor: 100),
      ];
      await expectLater(
        container.read(settleRepositoryProvider).recordAll('g-eur', plan),
        throwsA(isA<Exception>()),
      );
      expect(await db.settlementsDao.getSettlements('g-eur'), isEmpty);
      expect(await db.outboxDao.getAll(), isEmpty);
      expect(sync.calls, isEmpty);
    });

    test(
      'recordOne creates a pending settlement for today and updates ledger',
      () async {
        final db = openGroupsTestDb();
        await seedGroupDetailFixture(db);
        final container = createGroupDetailContainer(
          db: db,
          catalog: catalog,
          clock: testGroupsClock(),
        );
        addTearDown(container.dispose);
        final balancesSub = container.listen(
          balancesProvider('g-eur'),
          (_, _) {},
        );
        addTearDown(balancesSub.close);
        final paymentsSub = container.listen(
          paymentsProvider('g-eur'),
          (_, _) {},
        );
        addTearDown(paymentsSub.close);
        await container.read(balancesProvider('g-eur').future);

        final id = await container
            .read(settleRepositoryProvider)
            .recordOne(
              'g-eur',
              const Transfer(from: 'meera', to: 'user-1', amountMinor: 1000),
            );
        final rows = await db.settlementsDao.getSettlements('g-eur');
        final row = rows.single;
        expect(row.id, id);
        expect(row.fromUserId, 'meera');
        expect(row.toUserId, 'user-1');
        expect(row.amountMinor, 1000);
        expect(row.settlementDate, '2026-12-19');
        expect(row.note, isNull);
        expect(row.createdBy, 'user-1');

        await _waitUntil(() {
          final rows = container.read(paymentsProvider('g-eur')).value;
          return rows != null && rows.isNotEmpty && rows.single.pending;
        });
        expect(
          container.read(paymentsProvider('g-eur')).value!.single.pending,
          isTrue,
        );
        await _waitUntil(() {
          final data = container.read(balancesProvider('g-eur')).value;
          return data != null &&
              data.netRows.firstWhere((r) => r.userId == 'meera').netMinor ==
                  -2930;
        });
        final updated = container.read(balancesProvider('g-eur')).value!;
        expect(
          updated.netRows.firstWhere((row) => row.userId == 'user-1').netMinor,
          1070,
        );
        expect(
          updated.netRows.firstWhere((row) => row.userId == 'bob').netMinor,
          1860,
        );
        final outbox = await db.outboxDao.get(
          OutboxScopeKeys.settlement('g-eur', id),
        );
        expect(outbox!.op, 'create');
      },
    );
    test('editing a pending-create settlement drains as one create', () async {
      final db = openGroupsTestDb();
      await seedGroupDetailFixture(db);
      final fakeApi = FakeApi();
      final clock = FakeClock(initialTime: DateTime.utc(2026, 12, 19, 12));
      final refresher = FakeGroupSnapshotRefresher();
      final container = createGroupDetailContainer(
        db: db,
        catalog: catalog,
        clock: clock,
        apiClient: fakeApi,
      );
      addTearDown(container.dispose);
      final repository = container.read(settleRepositoryProvider);
      final id = await repository.recordOne(
        'g-eur',
        const Transfer(from: 'meera', to: 'user-1', amountMinor: 1000),
      );
      await repository.updateSettlement(
        id: id,
        groupId: 'g-eur',
        fromUserId: 'bob',
        toUserId: 'user-1',
        amountMinor: 2500,
        settlementDate: '2026-12-19',
        note: 'Updated',
        baseVersion: 1,
      );
      final queued = await db.outboxDao.get(
        OutboxScopeKeys.settlement('g-eur', id),
      );
      expect(queued!.op, 'create');
      expect(queued.baseVersion, isNull);
      final queuedPayload = jsonDecode(queued.payload!) as Map<String, dynamic>;
      expect(queuedPayload['id'], id);
      expect(queuedPayload.containsKey('base_version'), isFalse);

      fakeApi.enqueueResult(
        'createSettlement',
        testSettlementDto(
          id: id,
          groupId: 'g-eur',
          fromUserId: 'bob',
          toUserId: 'user-1',
          amountMinor: 2500,
          settlementDate: '2026-12-19',
          note: 'Updated',
        ),
      );
      final engine = PushEngine(
        db: db,
        api: fakeApi,
        userId: 'user-1',
        clock: clock,
        refresher: refresher,
      );
      await engine.drain();

      expect(await db.outboxDao.getAll(), isEmpty);
      final call = fakeApi.calls.single;
      expect(call.operation, 'createSettlement');
      final body = call.body! as api.CreateSettlementRequest;
      expect(body.id, id);
      expect(body.fromUserId, 'bob');
      expect(body.toUserId, 'user-1');
      expect(body.amountMinor, 2500);
      expect(body.note, 'Updated');
      final row = (await db.settlementsDao.getSettlements('g-eur')).single;
      expect(row.amountMinor, 2500);
      expect(row.fromUserId, 'bob');
    });

    test(
      'toggle simplify on a pending-create group drains as one create',
      () async {
        final db = openGroupsTestDb();
        await seedProfile(db, id: 'user-1', displayName: 'Alice');
        final fakeApi = FakeApi();
        final clock = FakeClock(initialTime: DateTime.utc(2026, 12, 19, 12));
        final refresher = FakeGroupSnapshotRefresher();
        final container = createGroupDetailContainer(
          db: db,
          catalog: catalog,
          clock: clock,
          apiClient: fakeApi,
        );
        addTearDown(container.dispose);
        final groups = container.read(groupsRepositoryProvider);
        await groups.createGroup(
          const api.CreateGroupRequest(
            id: 'g-new',
            name: 'New Trip',
            currency: 'EUR',
            icon: '',
            color: 1,
            simplifyDebts: true,
          ),
        );
        await groups.setSimplify('g-new', false);
        final queued = await db.outboxDao.get(OutboxScopeKeys.group('g-new'));
        expect(queued!.op, 'create');
        expect(queued.baseVersion, isNull);
        final queuedPayload =
            jsonDecode(queued.payload!) as Map<String, dynamic>;
        expect(queuedPayload['id'], 'g-new');
        expect(queuedPayload['simplify_debts'], isFalse);
        expect(queuedPayload.containsKey('base_version'), isFalse);

        fakeApi.enqueueResult(
          'createGroup',
          testGroupDto(
            id: 'g-new',
            name: 'New Trip',
            icon: '',
            color: 1,
            simplifyDebts: false,
            createdBy: 'user-1',
          ),
        );
        final engine = PushEngine(
          db: db,
          api: fakeApi,
          userId: 'user-1',
          clock: clock,
          refresher: refresher,
        );
        await engine.drain();

        expect(await db.outboxDao.getAll(), isEmpty);
        final call = fakeApi.calls.single;
        expect(call.operation, 'createGroup');
        final body = call.body! as api.CreateGroupRequest;
        expect(body.id, 'g-new');
        expect(body.simplifyDebts, isFalse);
      },
    );
  });

  group('SettleUpScreen', () {
    testWidgets('renders simplified plan, lanes, stand cards and dock CTA', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedGroupDetailFixture(db);
      await pumpAtLocation(tester, db: db);

      expect(find.byType(SettleUpScreen), findsOneWidget);
      expect(find.byKey(const Key('settle-up-screen')), findsOneWidget);
      expect(find.text('LISBON WEEKEND · EUR'), findsOneWidget);
      expect(find.text('Settle up'), findsOneWidget);
      expect(
        find.text(
          'Record payments people made outside Teilo. Tap one payment to '
          'record it alone, or record them all at once.',
        ),
        findsOneWidget,
      );
      expect(find.text('PAYMENT PLAN'), findsOneWidget);
      expect(find.text('SIMPLIFIED'), findsOneWidget);
      expect(find.text('DIRECT'), findsOneWidget);
      expect(find.text('2 PAYMENTS · SAVES 1'), findsOneWidget);

      final lanes = tester
          .widgetList<PaymentLane>(find.byType(PaymentLane))
          .toList();
      expect(lanes, hasLength(2));
      expect(lanes[0].transfer.from, 'meera');
      expect(lanes[0].transfer.to, 'user-1');
      expect(lanes[0].transfer.amountMinor, 2070);
      expect(lanes[1].transfer.to, 'bob');
      expect(lanes[1].transfer.amountMinor, 1860);
      expect(
        tester.getSize(find.byType(PaymentLane).first).height,
        greaterThanOrEqualTo(TeiloSizes.minTouchTarget),
      );
      expect(find.text('€20.70'), findsWidgets);
      expect(find.text('€18.60'), findsWidgets);
      expect(find.text('Record a payment…'), findsOneWidget);

      expect(find.text('WHO STANDS WHERE'), findsOneWidget);
      final cards = tester
          .widgetList<StandWhereCard>(find.byType(StandWhereCard))
          .toList();
      expect(cards, hasLength(3));
      expect(cards.map((card) => card.userId).toList(), <String>[
        'user-1',
        'bob',
        'meera',
      ]);
      expect(cards.map((card) => card.head).toList(), <String>[
        'You get back',
        'Bob gets back',
        'Meera pays',
      ]);
      expect(find.text('YOU GET BACK'), findsOneWidget);
      expect(find.text('BOB GETS BACK'), findsOneWidget);
      expect(find.text('MEERA PAYS'), findsOneWidget);
      expect(find.text('+€20.70'), findsOneWidget);
      expect(find.text('+€18.60'), findsOneWidget);
      expect(find.text('−€39.30'), findsOneWidget);
      expect(find.text('from Meera'), findsNWidgets(2));
      expect(find.text('to you'), findsOneWidget);
      expect(find.text('to Bob'), findsOneWidget);
      expect(find.text('RECORD ALL 2 PAYMENTS'), findsOneWidget);
    });

    testWidgets(
      'Simplified/Direct toggle persists flag and outbox and updates copy',
      (tester) async {
        final db = openGroupsTestDb();
        await seedGroupDetailFixture(db);
        final harness = await pumpAtLocation(tester, db: db);

        await tester.tap(find.text('DIRECT'));
        await tester.pumpAndSettle();

        expect(find.text('3 DIRECT IOUS · PAID AS THEY STAND'), findsOneWidget);
        expect(find.byType(PaymentLane), findsNWidgets(3));
        expect((await db.groupsDao.getGroup('g-eur'))!.simplifyDebts, isFalse);
        final outbox = await db.outboxDao.get(OutboxScopeKeys.group('g-eur'));
        expect(outbox, isNotNull);
        expect(outbox!.op, 'update');
        final payload = jsonDecode(outbox.payload!) as Map<String, dynamic>;
        expect(payload['simplify_debts'], isFalse);
        expect(harness.path, '/groups/g-eur/settle');

        await tester.tap(find.text('SIMPLIFIED'));
        await tester.pumpAndSettle();
        expect(find.text('2 PAYMENTS · SAVES 1'), findsOneWidget);
        expect((await db.groupsDao.getGroup('g-eur'))!.simplifyDebts, isTrue);
        final coalesced = await db.outboxDao.get(
          OutboxScopeKeys.group('g-eur'),
        );
        expect(
          (jsonDecode(coalesced!.payload!)
              as Map<String, dynamic>)['simplify_debts'],
          isTrue,
        );
      },
    );

    testWidgets('already-minimal simplified and direct plan notes', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedPairGroupFixture(db);
      await pumpAtLocation(tester, db: db, location: '/groups/g-pair/settle');

      expect(find.text('1 PAYMENT · ALREADY MINIMAL'), findsOneWidget);
      expect(find.byType(PaymentLane), findsOneWidget);
      expect(find.text('RECORD 1 PAYMENT'), findsOneWidget);
      expect(find.text('RECORD ALL 1 PAYMENT'), findsNothing);
      await tester.tap(find.text('DIRECT'));
      await tester.pumpAndSettle();
      expect(find.text('1 DIRECT IOU · PAID AS THEY STAND'), findsOneWidget);
    });

    testWidgets('all-square group shows empty note and disabled CTA', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedSquareGroupFixture(db);
      await pumpAtLocation(tester, db: db, location: '/groups/g-square/settle');

      expect(find.byKey(const Key('settle-all-square-note')), findsOneWidget);
      expect(find.text('ALL SQUARE · NOTHING LEFT TO SETTLE'), findsOneWidget);
      expect(find.byType(PaymentLane), findsNothing);
      expect(find.text('WHO STANDS WHERE'), findsNothing);
      expect(find.byType(StandWhereCard), findsNothing);
      expect(find.text('Record a payment…'), findsOneWidget);
      final cta = find.byKey(const Key('settle-record-all'));
      expect(tester.widget<TeiloCta>(cta).label, 'Nothing to record');
      expect(tester.widget<TeiloCta>(cta).state, TeiloCtaState.disabled);
    });

    testWidgets(
      'record all shows overlay, records rows and returns to Payments flashed',
      (tester) async {
        final db = openGroupsTestDb();
        await seedGroupDetailFixture(db);
        final harness = await pumpAtLocation(tester, db: db);

        await tester.tap(find.byKey(const Key('settle-record-all')));
        await tester.pump();
        expect(find.byKey(const Key('record-all-overlay')), findsOneWidget);
        expect(find.byKey(const Key('record-all-check')), findsOneWidget);
        expect(find.text('Recorded'), findsOneWidget);
        expect(find.text('2 payments · Lisbon Weekend'), findsOneWidget);

        await tester.pump(const Duration(milliseconds: 1400));
        expect(await pumpUntilWidgetFlash(tester), isTrue);
        await tester.pumpAndSettle();

        expect(await db.settlementsDao.getSettlements('g-eur'), hasLength(2));
        expect(harness.uri.queryParameters['tab'], 'payments');
        expect(find.byType(GroupDetailScreen), findsOneWidget);
        expect(find.byKey(const Key('group-tab-payments')), findsOneWidget);
        expect(find.byType(SettlementRow), findsNWidgets(2));
        expect(find.text('Syncing · '), findsNWidgets(2));
        expect(find.byKey(const Key('group-fab')), findsNothing);
      },
    );

    testWidgets(
      'record one lane sheet records and returns to Payments flashed',
      (tester) async {
        final db = openGroupsTestDb();
        await seedGroupDetailFixture(db);
        final harness = await pumpAtLocation(tester, db: db);

        await tester.tap(find.byType(PaymentLane).first);
        await tester.pumpAndSettle();
        expect(find.byType(RecordOnePaymentSheet), findsOneWidget);
        expect(find.text('Record a payment'), findsOneWidget);
        expect(find.byKey(const Key('record-one-amount')), findsOneWidget);
        expect(
          tester.widget<Text>(find.byKey(const Key('record-one-amount'))).data,
          '€20.70',
        );
        expect(find.text('SUGGESTED BY SIMPLIFY DEBTS'), findsOneWidget);
        expect(find.text('RECORD €20.70'), findsOneWidget);

        await tester.tap(find.byKey(const Key('record-one-submit')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('record-one-done')), findsOneWidget);
        expect(find.text('Recorded'), findsOneWidget);
        expect(find.text('Meera → you · €20.70'), findsOneWidget);

        await tester.pump(const Duration(milliseconds: 1300));
        expect(await pumpUntilWidgetFlash(tester), isTrue);
        await tester.pumpAndSettle();

        expect(find.byType(RecordOnePaymentSheet), findsNothing);
        expect(find.byType(SettleUpScreen), findsNothing);
        expect(harness.uri.queryParameters['tab'], 'payments');
        expect(find.byType(GroupDetailScreen), findsOneWidget);
        expect(find.byType(SettlementRow), findsOneWidget);
        expect(find.text('Syncing · '), findsOneWidget);
        final rows = await db.settlementsDao.getSettlements('g-eur');
        expect(rows, hasLength(1));
        expect(rows.single.fromUserId, 'meera');
        expect(rows.single.toUserId, 'user-1');
        expect(rows.single.amountMinor, 2070);
        expect(rows.single.settlementDate, '2026-12-19');
        expect(find.byKey(const Key('group-fab')), findsNothing);
      },
    );

    testWidgets('custom payment link records and returns to Payments', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedGroupDetailFixture(db);
      final harness = await pumpAtLocation(tester, db: db);

      await tester.tap(find.byKey(const Key('settle-record-custom')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('custom-payment-sheet')), findsOneWidget);
      final amountField = find.descendant(
        of: find.byKey(const Key('custom-payment-amount')),
        matching: find.byType(TextField),
      );
      expect(tester.widget<TextField>(amountField).controller!.text, '20.70');
      await tester.enterText(amountField, '10.00');
      await tester.pump();
      await tester.tap(find.byKey(const Key('custom-payment-submit')));
      expect(await pumpUntilWidgetFlash(tester), isTrue);
      await tester.pumpAndSettle();

      final rows = await db.settlementsDao.getSettlements('g-eur');
      expect(rows, hasLength(1));
      expect(rows.single.amountMinor, 1000);
      expect(rows.single.fromUserId, 'meera');
      expect(rows.single.toUserId, 'user-1');
      expect(harness.uri.queryParameters['tab'], 'payments');
      expect(find.byType(GroupDetailScreen), findsOneWidget);
      expect(find.byType(SettlementRow), findsOneWidget);
    });

    testWidgets('left group redirects to read-only group detail', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedLeftGroupFixture(db);
      final harness = await pumpAtLocation(
        tester,
        db: db,
        location: '/groups/g-left/settle',
      );

      expect(find.byType(SettleUpScreen), findsNothing);
      expect(find.byType(GroupDetailScreen), findsOneWidget);
      expect(harness.path, '/groups/g-left');
      expect(harness.uri.queryParameters['tab'], 'balances');
      expect(find.byKey(const Key('group-tab-balances')), findsOneWidget);
      expect(find.byKey(const Key('group-fab')), findsNothing);
    });

    testWidgets('missing group shows error and Retry recovers', (tester) async {
      final db = openGroupsTestDb();
      final refresher = TestSnapshotRefresher();
      await pumpAtLocation(
        tester,
        db: db,
        location: '/groups/g-missing/settle',
        extraOverrides: <Override>[
          groupSnapshotRefresherProvider.overrideWithValue(refresher),
        ],
      );

      expect(find.byType(SettleUpScreen), findsOneWidget);
      expect(find.byKey(const Key('settle-error')), findsOneWidget);
      expect(find.byKey(const Key('settle-retry')), findsOneWidget);
      expect(refresher.calls, <String>['g-missing']);

      refresher.handler = (groupId) async {
        await seedProfile(db, id: 'user-1', displayName: 'Alice');
        await seedGroup(db, id: groupId, name: 'Recovered Group');
        await seedMember(db, groupId: groupId, userId: 'user-1', role: 'owner');
      };
      await tester.tap(find.byKey(const Key('settle-retry')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('settle-error')), findsNothing);
      expect(find.text('RECOVERED GROUP · EUR'), findsOneWidget);
      expect(find.byKey(const Key('settle-plan-card')), findsOneWidget);
      expect(refresher.calls, <String>['g-missing', 'g-missing']);
    });

    testWidgets('renders at 200% text scale without overflow', (tester) async {
      final db = openGroupsTestDb();
      await seedGroupDetailFixture(db);
      await pumpAtLocation(tester, db: db, textScale: 2);

      expect(find.byType(SettleUpScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Settle goldens', () {
    goldenTest(
      'settle_simplified',
      (context) => goldenSettleHost(
        catalog: catalog,
        detail: goldenLisbonDetail(catalog),
        balances: goldenLisbonBalances(catalog),
        child: const SettleUpScreen(groupId: 'g-eur'),
      ),
      platforms: const <TargetPlatform>[
        TargetPlatform.iOS,
        TargetPlatform.android,
      ],
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) async {
        await tester.pumpAndSettle();
      },
    );

    goldenTest(
      'settle_simplified_scale200',
      (context) => goldenSettleHost(
        catalog: catalog,
        detail: goldenLisbonDetail(catalog),
        balances: goldenLisbonBalances(catalog),
        child: const SettleUpScreen(groupId: 'g-eur'),
      ),
      platforms: const <TargetPlatform>[
        TargetPlatform.iOS,
        TargetPlatform.android,
      ],
      textScale: 2,
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) async {
        await tester.pumpAndSettle();
      },
    );

    goldenTest(
      'settle_direct',
      (context) => goldenSettleHost(
        catalog: catalog,
        detail: goldenLisbonDetail(catalog),
        balances: goldenLisbonBalances(catalog, simplify: false),
        child: const SettleUpScreen(groupId: 'g-eur'),
      ),
      platforms: const <TargetPlatform>[
        TargetPlatform.iOS,
        TargetPlatform.android,
      ],
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) async {
        await tester.pumpAndSettle();
      },
    );

    goldenTest(
      'settle_all_square',
      (context) => goldenSettleHost(
        catalog: catalog,
        detail: goldenLisbonDetail(catalog),
        balances: goldenLisbonBalances(catalog, allSquare: true),
        child: const SettleUpScreen(groupId: 'g-eur'),
      ),
      platforms: const <TargetPlatform>[
        TargetPlatform.iOS,
        TargetPlatform.android,
      ],
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) async {
        await tester.pumpAndSettle();
      },
    );

    goldenTest(
      'settle_record_all_overlay',
      (context) => goldenSettleHost(
        catalog: catalog,
        detail: goldenLisbonDetail(catalog),
        balances: goldenLisbonBalances(catalog),
        child: const Stack(
          children: <Widget>[
            SettleUpScreen(groupId: 'g-eur'),
            Positioned.fill(
              child: RecordAllOverlay(count: 2, groupName: 'Lisbon Weekend'),
            ),
          ],
        ),
      ),
      platforms: const <TargetPlatform>[
        TargetPlatform.iOS,
        TargetPlatform.android,
      ],
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) async {
        await tester.pumpAndSettle();
      },
    );
  });
}
