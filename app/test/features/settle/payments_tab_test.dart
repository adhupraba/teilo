import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/api/api.dart' as api;
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/sync/notice_controller.dart';
import 'package:teilo/core/sync/push_engine.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/motion/flash.dart';
import 'package:teilo/features/common/presentation/confirm_sheet.dart';
import 'package:teilo/features/groups/presentation/group_detail_screen.dart';
import 'package:teilo/features/settle/data/settle_repository.dart';
import 'package:teilo/features/settle/presentation/widgets/settlement_row.dart';

import '../../core/sync/sync_test_helpers.dart' show FakeGroupSnapshotRefresher;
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

Future<void> _seedPaymentFixture(AppDatabase db) async {
  await seedProfile(db, id: 'user-1', displayName: 'Alice');
  await seedProfile(db, id: 'bob', displayName: 'Bob');
  await seedProfile(db, id: 'meera', displayName: 'Meera');
  await seedGroup(db, id: 'g-eur', name: 'Lisbon Weekend');
  await seedMember(db, groupId: 'g-eur', userId: 'user-1', role: 'owner');
  await seedMember(db, groupId: 'g-eur', userId: 'bob');
  await seedMember(db, groupId: 'g-eur', userId: 'meera');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CurrencyCatalog catalog;
  setUpAll(() async {
    catalog = await CurrencyCatalog.fromAsset();
  });

  group('paymentsProvider', () {
    test('sorts newest first and marks pending outbox rows', () async {
      final db = openGroupsTestDb();
      await _seedPaymentFixture(db);
      await seedSettlement(
        db,
        id: 's-old',
        groupId: 'g-eur',
        fromUserId: 'bob',
        toUserId: 'user-1',
        amountMinor: 1000,
        settlementDate: '2026-12-17',
        updatedAt: DateTime.utc(2026, 12, 17, 9),
      );
      await seedSettlement(
        db,
        id: 's-mid',
        groupId: 'g-eur',
        fromUserId: 'user-1',
        toUserId: 'meera',
        amountMinor: 2000,
        settlementDate: '2026-12-18',
        updatedAt: DateTime.utc(2026, 12, 18, 9),
      );
      await seedSettlement(
        db,
        id: 's-new',
        groupId: 'g-eur',
        fromUserId: 'meera',
        toUserId: 'user-1',
        amountMinor: 3000,
        updatedAt: DateTime.utc(2026, 12, 19, 9),
      );
      await seedSettlement(
        db,
        id: 's-deleted',
        groupId: 'g-eur',
        fromUserId: 'bob',
        toUserId: 'user-1',
        amountMinor: 500,
        updatedAt: DateTime.utc(2026, 12, 19, 10),
      );
      await db.settlementsDao.softDeleteSettlement(
        's-deleted',
        serverVersion: 2,
        updatedAt: DateTime.utc(2026, 12, 19, 11),
      );
      await seedPendingSettlementRow(
        db,
        groupId: 'g-eur',
        settlementId: 's-new',
      );

      final container = createGroupDetailContainer(
        db: db,
        catalog: catalog,
        clock: testGroupsClock(),
      );
      addTearDown(container.dispose);
      final sub = container.listen(paymentsProvider('g-eur'), (_, _) {});
      addTearDown(sub.close);

      final rows = await container.read(paymentsProvider('g-eur').future);
      expect(rows.map((row) => row.settlement.id).toList(), <String>[
        's-new',
        's-mid',
        's-old',
      ]);
      expect(rows.map((row) => row.pending).toList(), <bool>[
        true,
        false,
        false,
      ]);
    });
  });

  group('PaymentsTab', () {
    testWidgets(
      'renders rows newest first with pending marker and hidden FAB',
      (tester) async {
        final db = openGroupsTestDb();
        await _seedPaymentFixture(db);
        await seedSettlement(
          db,
          id: 's-nav',
          groupId: 'g-eur',
          fromUserId: 'bob',
          toUserId: 'user-1',
          amountMinor: 1500,
          updatedAt: DateTime.utc(2026, 12, 19, 10),
        );
        await seedSettlement(
          db,
          id: 's-older',
          groupId: 'g-eur',
          fromUserId: 'user-1',
          toUserId: 'meera',
          amountMinor: 2570,
          settlementDate: '2026-12-18',
          updatedAt: DateTime.utc(2026, 12, 18, 10),
        );
        await seedPendingSettlementRow(
          db,
          groupId: 'g-eur',
          settlementId: 's-nav',
        );

        await pumpGroupDetailScreen(
          tester,
          db: db,
          catalog: catalog,
          groupId: 'g-eur',
          initialTab: 'payments',
          reducedMotion: true,
        );

        expect(find.byKey(const Key('group-tab-payments')), findsOneWidget);
        expect(find.byType(SettlementRow), findsNWidgets(2));
        expect(find.text('Bob paid you'), findsOneWidget);
        expect(find.text('You paid Meera'), findsOneWidget);
        expect(find.text('TODAY · RECORDED'), findsOneWidget);
        expect(find.text('YESTERDAY · RECORDED'), findsOneWidget);
        expect(find.text('€15.00'), findsOneWidget);
        expect(find.text('€25.70'), findsOneWidget);
        expect(find.text('PAYMENT'), findsNWidgets(2));
        expect(find.text('ST'), findsNWidgets(2));
        expect(find.text('Syncing · '), findsOneWidget);
        expect(find.byKey(const Key('group-fab')), findsNothing);
      },
    );

    testWidgets('empty payments state shows copy and no FAB', (tester) async {
      final db = openGroupsTestDb();
      await _seedPaymentFixture(db);
      await pumpGroupDetailScreen(
        tester,
        db: db,
        catalog: catalog,
        groupId: 'g-eur',
        initialTab: 'payments',
        reducedMotion: true,
      );

      expect(find.byKey(const Key('payments-empty')), findsOneWidget);
      expect(find.text('NO PAYMENTS YET'), findsOneWidget);
      expect(
        find.text(
          'When someone pays back, record it from Balances → Settle up. '
          'Teilo records payments; it never moves money.',
        ),
        findsOneWidget,
      );
      expect(find.byType(SettlementRow), findsNothing);
      expect(find.byKey(const Key('group-fab')), findsNothing);
    });

    testWidgets('tapping a payment opens prefilled edit sheet and saves', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await _seedPaymentFixture(db);
      await seedSettlement(
        db,
        id: 's-edit',
        groupId: 'g-eur',
        fromUserId: 'bob',
        toUserId: 'user-1',
        amountMinor: 1500,
      );
      // Seed a note via companion update.
      await db.settlementsDao.upsertSettlement(
        SettlementsCompanion.insert(
          id: 's-edit',
          groupId: 'g-eur',
          fromUserId: 'bob',
          toUserId: 'user-1',
          amountMinor: 1500,
          currency: 'EUR',
          settlementDate: '2026-12-19',
          note: const Value('Cash'),
          createdBy: 'user-1',
          serverVersion: 1,
          updatedAt: DateTime.utc(2026, 12, 19, 9),
          deleted: const Value(false),
        ),
      );
      await pumpGroupDetailScreen(
        tester,
        db: db,
        catalog: catalog,
        groupId: 'g-eur',
        initialTab: 'payments',
        reducedMotion: true,
      );

      await tester.tap(
        find.byKey(const ValueKey<String>('settlement-row-s-edit')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('settlement-edit-sheet')), findsOneWidget);
      expect(find.text('Edit payment'), findsOneWidget);
      expect(find.text('BOB PAYS'), findsOneWidget);
      expect(find.text('YOU'), findsOneWidget);
      expect(find.text('Today'), findsOneWidget);
      final amountField = find.descendant(
        of: find.byKey(const Key('edit-payment-amount')),
        matching: find.byType(TextField),
      );
      final noteField = find.descendant(
        of: find.byKey(const Key('edit-payment-note')),
        matching: find.byType(TextField),
      );
      expect(tester.widget<TextField>(amountField).controller!.text, '15.00');
      expect(tester.widget<TextField>(noteField).controller!.text, 'Cash');
      expect(
        tester
            .widget<TeiloCta>(find.byKey(const Key('edit-payment-submit')))
            .state,
        TeiloCtaState.idle,
      );

      await tester.enterText(amountField, '25.00');
      await tester.pump();
      await tester.tap(find.byKey(const Key('edit-payment-submit')));
      expect(await pumpUntilWidgetFlash(tester), isTrue);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('settlement-edit-sheet')), findsNothing);
      expect(
        find.descendant(
          of: find.byType(SettlementRow),
          matching: find.text('€25.00'),
        ),
        findsOneWidget,
      );
      final stored = await (db.select(
        db.settlements,
      )..where((row) => row.id.equals('s-edit'))).getSingle();
      expect(stored.amountMinor, 2500);
      expect(stored.note, 'Cash');
      expect(stored.serverVersion, 1);
      final outbox = await db.outboxDao.get(
        OutboxScopeKeys.settlement('g-eur', 's-edit'),
      );
      expect(outbox, isNotNull);
      expect(outbox!.op, 'update');
      expect(outbox.baseVersion, 1);
      final payload = outbox.payload!;
      expect(payload, contains('"base_version":1'));
      expect(payload, contains('"amount_minor":2500'));
      expect(payload, contains('"note":"Cash"'));
      expect(find.text('Syncing · '), findsOneWidget);
    });

    testWidgets('edit sheet validates same from/to and uses JPY exponent', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedProfile(db, id: 'user-1', displayName: 'Alice');
      await seedProfile(db, id: 'bob', displayName: 'Bob');
      await seedGroup(db, id: 'g-jpy', name: 'Tokyo 2027', currency: 'JPY');
      await seedMember(db, groupId: 'g-jpy', userId: 'user-1', role: 'owner');
      await seedMember(db, groupId: 'g-jpy', userId: 'bob');
      await seedSettlement(
        db,
        id: 's-jpy',
        groupId: 'g-jpy',
        fromUserId: 'bob',
        toUserId: 'user-1',
        amountMinor: 500,
        currency: 'JPY',
      );
      await pumpGroupDetailScreen(
        tester,
        db: db,
        catalog: catalog,
        groupId: 'g-jpy',
        initialTab: 'payments',
        reducedMotion: true,
      );
      await tester.tap(
        find.byKey(const ValueKey<String>('settlement-row-s-jpy')),
      );
      await tester.pumpAndSettle();
      final amountField = find.descendant(
        of: find.byKey(const Key('edit-payment-amount')),
        matching: find.byType(TextField),
      );
      expect(tester.widget<TextField>(amountField).controller!.text, '500');
      await tester.enterText(amountField, '10.5');
      await tester.pump();
      expect(find.text('Enter an amount greater than zero'), findsOneWidget);
      expect(
        tester
            .widget<TeiloCta>(find.byKey(const Key('edit-payment-submit')))
            .state,
        TeiloCtaState.disabled,
      );

      await tester.enterText(amountField, '700');
      await tester.pump();
      await tester.tap(find.byKey(const Key('payment-flow-to')));
      await tester.pump();
      expect(find.text('Pick two different people'), findsOneWidget);
      expect(
        tester
            .widget<TeiloCta>(find.byKey(const Key('edit-payment-submit')))
            .state,
        TeiloCtaState.disabled,
      );
    });

    testWidgets('delete payment asks confirm then soft deletes and closes', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await _seedPaymentFixture(db);
      await seedSettlement(
        db,
        id: 's-del',
        groupId: 'g-eur',
        fromUserId: 'bob',
        toUserId: 'user-1',
        amountMinor: 1500,
      );
      await pumpGroupDetailScreen(
        tester,
        db: db,
        catalog: catalog,
        groupId: 'g-eur',
        initialTab: 'payments',
        reducedMotion: true,
      );
      await tester.tap(
        find.byKey(const ValueKey<String>('settlement-row-s-del')),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('edit-payment-delete')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('edit-payment-delete')));
      await tester.pumpAndSettle();

      expect(find.byType(ConfirmSheet), findsOneWidget);
      expect(find.text('Delete this payment?'), findsOneWidget);
      expect(
        find.text(
          'The payment disappears from lists and balances for everyone. '
          'Its history entry stays as deleted.',
        ),
        findsOneWidget,
      );
      expect(find.text('DELETE PAYMENT'), findsOneWidget);

      await tester.tap(find.byKey(const Key('confirm-cancel')));
      await tester.pumpAndSettle();
      expect(find.byType(ConfirmSheet), findsNothing);
      expect(find.byKey(const Key('settlement-edit-sheet')), findsOneWidget);

      await tester.ensureVisible(find.byKey(const Key('edit-payment-delete')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('edit-payment-delete')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm-cta')));
      await tester.pumpAndSettle();

      expect(find.byType(ConfirmSheet), findsNothing);
      expect(find.byKey(const Key('settlement-edit-sheet')), findsNothing);
      expect(find.byKey(const Key('payments-empty')), findsOneWidget);
      final stored = await (db.select(
        db.settlements,
      )..where((row) => row.id.equals('s-del'))).getSingle();
      expect(stored.deleted, isTrue);
      final outbox = await db.outboxDao.get(
        OutboxScopeKeys.settlement('g-eur', 's-del'),
      );
      expect(outbox, isNotNull);
      expect(outbox!.op, 'delete');
      expect(outbox.baseVersion, 1);
    });

    testWidgets('pending payment row opens edit sheet with pending marker', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await _seedPaymentFixture(db);
      await seedSettlement(
        db,
        id: 's-pending',
        groupId: 'g-eur',
        fromUserId: 'bob',
        toUserId: 'user-1',
        amountMinor: 1500,
      );
      await seedPendingSettlementRow(
        db,
        groupId: 'g-eur',
        settlementId: 's-pending',
      );
      await pumpGroupDetailScreen(
        tester,
        db: db,
        catalog: catalog,
        groupId: 'g-eur',
        initialTab: 'payments',
        reducedMotion: true,
      );
      expect(find.text('Syncing · '), findsOneWidget);
      final rowFlash = find.descendant(
        of: find.byType(SettlementRow),
        matching: find.byType(FlashOnChange),
      );
      final beforeFlash = tester.widget<FlashOnChange>(rowFlash);
      expect(beforeFlash.highlight, isFalse);
      await tester.tap(
        find.byKey(const ValueKey<String>('settlement-row-s-pending')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('settlement-edit-pending')), findsOneWidget);
      expect(find.text('Syncing · saved on this device'), findsOneWidget);

      await db.outboxDao.deleteByScopeKey(
        OutboxScopeKeys.settlement('g-eur', 's-pending'),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('settlement-edit-pending')), findsNothing);
      expect(
        find.descendant(
          of: find.byType(SettlementRow),
          matching: find.text('Syncing · '),
        ),
        findsNothing,
      );
      final afterFlash = tester.widget<FlashOnChange>(rowFlash);
      expect(afterFlash.highlight, isFalse);
      expect(afterFlash.trigger, beforeFlash.trigger);
    });

    testWidgets('left group payments are read-only and do not open edit', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedLeftGroupFixture(db);
      await pumpGroupDetailScreen(
        tester,
        db: db,
        catalog: catalog,
        groupId: 'g-left',
        initialTab: 'payments',
        reducedMotion: true,
      );

      expect(find.byType(SettlementRow), findsOneWidget);
      final row = tester.widget<SettlementRow>(find.byType(SettlementRow));
      expect(row.readOnly, isTrue);
      expect(row.highlight, isFalse);
      await tester.tap(find.byType(SettlementRow));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('settlement-edit-sheet')), findsNothing);
      expect(find.byKey(const Key('group-fab')), findsNothing);
    });

    testWidgets('renders at 200% text scale without overflow', (tester) async {
      final db = openGroupsTestDb();
      await _seedPaymentFixture(db);
      await seedSettlement(
        db,
        id: 's-scale',
        groupId: 'g-eur',
        fromUserId: 'bob',
        toUserId: 'user-1',
        amountMinor: 1500,
      );
      await pumpGroupDetailScreen(
        tester,
        db: db,
        catalog: catalog,
        groupId: 'g-eur',
        initialTab: 'payments',
        reducedMotion: true,
        textScale: 2,
      );

      expect(find.byType(SettlementRow), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    test(
      'edited settlement conflict drops outbox and emits ConflictNotice',
      () async {
        final db = openGroupsTestDb();
        await _seedPaymentFixture(db);
        await seedSettlement(
          db,
          id: 's-conflict',
          groupId: 'g-eur',
          fromUserId: 'bob',
          toUserId: 'user-1',
          amountMinor: 1500,
        );
        final apiClient = FakeApi();
        final clock = FakeClock(initialTime: DateTime.utc(2026, 12, 19, 12));
        final refresher = FakeGroupSnapshotRefresher();
        final container = createGroupDetailContainer(
          db: db,
          catalog: catalog,
          clock: clock,
          apiClient: apiClient,
        );
        addTearDown(container.dispose);
        final sub = container.listen(paymentsProvider('g-eur'), (_, _) {});
        addTearDown(sub.close);
        await container.read(paymentsProvider('g-eur').future);

        await container
            .read(settleRepositoryProvider)
            .updateSettlement(
              id: 's-conflict',
              groupId: 'g-eur',
              fromUserId: 'bob',
              toUserId: 'user-1',
              amountMinor: 2500,
              settlementDate: '2026-12-19',
              note: 'Updated',
              baseVersion: 1,
            );
        await _waitUntil(() {
          final rows = container.read(paymentsProvider('g-eur')).value;
          return rows != null &&
              rows.any(
                (row) => row.settlement.id == 's-conflict' && row.pending,
              );
        });
        final pendingRow = container
            .read(paymentsProvider('g-eur'))
            .value!
            .firstWhere((row) => row.settlement.id == 's-conflict');
        expect(pendingRow.pending, isTrue);
        final outbox = await db.outboxDao.get(
          OutboxScopeKeys.settlement('g-eur', 's-conflict'),
        );
        expect(outbox!.op, 'update');
        expect(outbox.baseVersion, 1);

        apiClient.enqueueError(
          'updateSettlement',
          const api.ConflictFailure(
            problem: api.Problem(
              type: 'https://teilo.app/problems/conflict_version',
              title: 'Conflict',
              status: 409,
              code: 'conflict_version',
              actorId: 'bob',
              currentVersion: 2,
              currentDeleted: false,
            ),
            actorId: 'bob',
            currentVersion: 2,
            currentDeleted: false,
          ),
        );
        final engine = PushEngine(
          db: db,
          api: apiClient,
          userId: 'user-1',
          clock: clock,
          refresher: refresher,
          onNotice: container.read(noticeControllerProvider.notifier).enqueue,
        );
        await engine.drain();

        expect(await db.outboxDao.getAll(), isEmpty);
        expect(refresher.calls, <String>['g-eur']);
        final notice = container.read(noticeControllerProvider).current;
        expect(notice, isA<ConflictNotice>());
        final conflict = notice! as ConflictNotice;
        expect(conflict.entityType, 'settlement');
        expect(conflict.actorUserId, 'bob');
        expect(conflict.currentVersion, 2);
        expect(conflict.groupId, 'g-eur');
        expect(conflict.entityId, 's-conflict');
        await _waitUntil(() {
          final rows = container.read(paymentsProvider('g-eur')).value;
          return rows != null &&
              rows.isNotEmpty &&
              rows.every((row) => !row.pending);
        });
      },
    );
  });

  group('Payments goldens', () {
    goldenTest(
      'payments_content',
      (context) => goldenSettleHost(
        catalog: catalog,
        detail: goldenLisbonDetail(catalog),
        payments: goldenLisbonPayments(),
        child: const GroupDetailScreen(
          groupId: 'g-eur',
          initialTab: 'payments',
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

    goldenTest(
      'payments_empty',
      (context) => goldenSettleHost(
        catalog: catalog,
        detail: goldenLisbonDetail(catalog),
        payments: const <PaymentRowData>[],
        child: const GroupDetailScreen(
          groupId: 'g-eur',
          initialTab: 'payments',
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

    goldenTest(
      'payments_pending',
      (context) => goldenSettleHost(
        catalog: catalog,
        detail: goldenLisbonDetail(catalog),
        payments: goldenLisbonPayments(pending: true),
        child: const GroupDetailScreen(
          groupId: 'g-eur',
          initialTab: 'payments',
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

    goldenTest(
      'payments_content_scale200',
      (context) => goldenSettleHost(
        catalog: catalog,
        detail: goldenLisbonDetail(catalog),
        payments: goldenLisbonPayments(),
        child: const GroupDetailScreen(
          groupId: 'g-eur',
          initialTab: 'payments',
        ),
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
  });
}
