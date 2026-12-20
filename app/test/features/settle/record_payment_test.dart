import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/ledger/debt_simplifier.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/sync/sync_state.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/common/presentation/confirm_sheet.dart';
import 'package:teilo/features/settle/data/settle_repository.dart';
import 'package:teilo/features/settle/presentation/custom_payment_sheet.dart';
import 'package:teilo/features/settle/presentation/record_payment_sheet.dart';
import 'package:teilo/features/settle/presentation/settlement_edit_sheet.dart';

import '../../support/golden.dart';
import 'settle_test_helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CurrencyCatalog catalog;
  setUpAll(() async {
    catalog = await CurrencyCatalog.fromAsset();
  });

  group('parsePaymentAmount', () {
    test('parses whole yen, two-decimal units and rejects invalid input', () {
      final jpy = catalog.lookup('JPY')!;
      final eur = catalog.lookup('EUR')!;
      expect(parsePaymentAmount('500', jpy), 500);
      expect(parsePaymentAmount('1.5', jpy), isNull);
      expect(parsePaymentAmount('0', jpy), isNull);
      expect(parsePaymentAmount('12.30', eur), 1230);
      expect(parsePaymentAmount('12.3', eur), 1230);
      expect(parsePaymentAmount('12.345', eur), isNull);
      expect(parsePaymentAmount('0', eur), isNull);
      expect(parsePaymentAmount('0.00', eur), isNull);
      expect(parsePaymentAmount('-5', eur), isNull);
      expect(parsePaymentAmount('abc', eur), isNull);
      expect(parsePaymentAmount('', eur), isNull);
    });
  });

  group('recordCustom and updateSettlement repository', () {
    test('records a custom payment with trimmed note and date', () async {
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
      final repo = container.read(settleRepositoryProvider);

      final id = await repo.recordCustom(
        groupId: 'g-eur',
        fromUserId: 'meera',
        toUserId: 'user-1',
        amountMinor: 1234,
        settlementDate: '2026-12-18',
        note: '  Cash  ',
      );
      final row = (await db.settlementsDao.getSettlements('g-eur')).single;
      expect(row.id, id);
      expect(row.fromUserId, 'meera');
      expect(row.toUserId, 'user-1');
      expect(row.amountMinor, 1234);
      expect(row.currency, 'EUR');
      expect(row.settlementDate, '2026-12-18');
      expect(row.note, 'Cash');
      expect(row.createdBy, 'user-1');
      final outbox = await db.outboxDao.get(
        OutboxScopeKeys.settlement('g-eur', id),
      );
      expect(outbox!.op, 'create');
      expect(outbox.entityId, id);
      expect(sync.calls, contains('kick'));

      final blankNote = await repo.recordCustom(
        groupId: 'g-eur',
        fromUserId: 'user-1',
        toUserId: 'bob',
        amountMinor: 500,
        settlementDate: '2026-12-19',
        note: '   ',
      );
      final rows = await db.settlementsDao.getSettlements('g-eur');
      expect(rows.firstWhere((row) => row.id == blankNote).note, isNull);
    });

    test('rejects same person and zero amount without writing', () async {
      final db = openGroupsTestDb();
      await seedGroupDetailFixture(db);
      final container = createGroupDetailContainer(
        db: db,
        catalog: catalog,
        clock: testGroupsClock(),
      );
      addTearDown(container.dispose);
      final repo = container.read(settleRepositoryProvider);
      await expectLater(
        repo.recordCustom(
          groupId: 'g-eur',
          fromUserId: 'bob',
          toUserId: 'bob',
          amountMinor: 100,
          settlementDate: '2026-12-19',
        ),
        throwsArgumentError,
      );
      await expectLater(
        repo.recordCustom(
          groupId: 'g-eur',
          fromUserId: 'bob',
          toUserId: 'user-1',
          amountMinor: 0,
          settlementDate: '2026-12-19',
        ),
        throwsArgumentError,
      );
      await expectLater(
        repo.updateSettlement(
          id: 'missing',
          groupId: 'g-eur',
          fromUserId: 'bob',
          toUserId: 'bob',
          amountMinor: 100,
          settlementDate: '2026-12-19',
          note: null,
          baseVersion: 1,
        ),
        throwsArgumentError,
      );
      expect(await db.settlementsDao.getSettlements('g-eur'), isEmpty);
      expect(await db.outboxDao.getAll(), isEmpty);
    });

    test('stores zero-decimal JPY custom amount exactly', () async {
      final db = openGroupsTestDb();
      await seedProfile(db, id: 'user-1', displayName: 'Alice');
      await seedProfile(db, id: 'bob', displayName: 'Bob');
      await seedGroup(db, id: 'g-jpy', name: 'Tokyo 2027', currency: 'JPY');
      await seedMember(db, groupId: 'g-jpy', userId: 'user-1', role: 'owner');
      await seedMember(db, groupId: 'g-jpy', userId: 'bob');
      final container = createGroupDetailContainer(
        db: db,
        catalog: catalog,
        clock: testGroupsClock(),
      );
      addTearDown(container.dispose);
      await container
          .read(settleRepositoryProvider)
          .recordCustom(
            groupId: 'g-jpy',
            fromUserId: 'bob',
            toUserId: 'user-1',
            amountMinor: 500,
            settlementDate: '2026-12-19',
          );
      final row = (await db.settlementsDao.getSettlements('g-jpy')).single;
      expect(row.amountMinor, 500);
      expect(row.currency, 'JPY');
    });
  });

  group('Record a payment sheets', () {
    testWidgets('custom sheet validates amount and from/to then records', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedGroupDetailFixture(db);
      final profiles = goldenLisbonDetail(catalog).profiles;
      await pumpDialogLauncher(
        tester,
        db: db,
        catalog: catalog,
        onOpen: (context) => showCustomPaymentSheet(
          context,
          groupId: 'g-eur',
          groupName: 'Lisbon Weekend',
          currency: catalog.lookup('EUR')!,
          memberIds: const <String>['user-1', 'bob', 'meera'],
          profiles: profiles,
          currentUserId: 'user-1',
        ),
      );

      expect(find.byKey(const Key('custom-payment-sheet')), findsOneWidget);
      expect(find.text('Record a payment'), findsOneWidget);
      expect(find.text('YOU PAY'), findsOneWidget);
      expect(find.text('BOB'), findsOneWidget);
      expect(find.text('€0.00 · exact minor units'), findsOneWidget);
      final cta = find.byKey(const Key('custom-payment-submit'));
      expect(tester.widget<TeiloCta>(cta).state, TeiloCtaState.disabled);

      final amountField = find.descendant(
        of: find.byKey(const Key('custom-payment-amount')),
        matching: find.byType(TextField),
      );
      await tester.enterText(amountField, '0');
      await tester.pump();
      expect(find.text('Enter an amount greater than zero'), findsOneWidget);
      expect(tester.widget<TeiloCta>(cta).state, TeiloCtaState.disabled);

      await tester.enterText(amountField, '12.345');
      await tester.pump();
      expect(find.text('Enter an amount greater than zero'), findsOneWidget);
      expect(tester.widget<TeiloCta>(cta).state, TeiloCtaState.disabled);

      await tester.enterText(amountField, '12.30');
      await tester.pump();
      expect(find.text('€12.30 · exact minor units'), findsOneWidget);
      expect(tester.widget<TeiloCta>(cta).state, TeiloCtaState.idle);

      await tester.tap(find.byKey(const Key('payment-flow-from')));
      await tester.pump();
      expect(find.text('Pick two different people'), findsOneWidget);
      expect(tester.widget<TeiloCta>(cta).state, TeiloCtaState.disabled);

      await tester.tap(find.byKey(const Key('payment-flow-from')));
      await tester.pump();
      expect(find.text('Pick two different people'), findsNothing);
      expect(tester.widget<TeiloCta>(cta).state, TeiloCtaState.idle);

      await tester.tap(cta);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('custom-payment-sheet')), findsNothing);
      final row = (await db.settlementsDao.getSettlements('g-eur')).single;
      expect(row.fromUserId, 'meera');
      expect(row.toUserId, 'bob');
      expect(row.amountMinor, 1230);
      expect(row.settlementDate, '2026-12-19');
      expect(row.note, isNull);
    });

    testWidgets('custom sheet enforces JPY whole yen parsing', (tester) async {
      final db = openGroupsTestDb();
      await seedPairGroupFixture(
        db,
        groupId: 'g-jpy',
        name: 'Tokyo 2027',
        currency: 'JPY',
      );
      final profiles = goldenLisbonDetail(catalog).profiles;
      await pumpDialogLauncher(
        tester,
        db: db,
        catalog: catalog,
        onOpen: (context) => showCustomPaymentSheet(
          context,
          groupId: 'g-jpy',
          groupName: 'Tokyo 2027',
          currency: catalog.lookup('JPY')!,
          memberIds: const <String>['user-1', 'bob'],
          profiles: profiles,
          currentUserId: 'user-1',
        ),
      );
      final cta = find.byKey(const Key('custom-payment-submit'));
      final amountField = find.descendant(
        of: find.byKey(const Key('custom-payment-amount')),
        matching: find.byType(TextField),
      );
      await tester.enterText(amountField, '1.5');
      await tester.pump();
      expect(find.text('Enter an amount greater than zero'), findsOneWidget);
      expect(tester.widget<TeiloCta>(cta).state, TeiloCtaState.disabled);

      await tester.enterText(amountField, '500');
      await tester.pump();
      expect(find.text('¥500 · exact minor units'), findsOneWidget);
      expect(tester.widget<TeiloCta>(cta).state, TeiloCtaState.idle);
      await tester.tap(cta);
      await tester.pumpAndSettle();
      final row = (await db.settlementsDao.getSettlements('g-jpy')).single;
      expect(row.amountMinor, 500);
      expect(row.currency, 'JPY');
    });

    testWidgets('custom sheet note is capped at 200 characters', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedGroupDetailFixture(db);
      final profiles = goldenLisbonDetail(catalog).profiles;
      await pumpDialogLauncher(
        tester,
        db: db,
        catalog: catalog,
        onOpen: (context) => showCustomPaymentSheet(
          context,
          groupId: 'g-eur',
          groupName: 'Lisbon Weekend',
          currency: catalog.lookup('EUR')!,
          memberIds: const <String>['user-1', 'bob'],
          profiles: profiles,
          currentUserId: 'user-1',
        ),
      );
      final noteField = find.descendant(
        of: find.byKey(const Key('custom-payment-note')),
        matching: find.byType(TextField),
      );
      await tester.enterText(noteField, 'a' * 220);
      await tester.pump();
      expect(tester.widget<TextField>(noteField).controller!.text.length, 200);
    });

    testWidgets('record-one sheet shows direct hint and records', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedGroupDetailFixture(db);
      final profiles = goldenLisbonDetail(catalog).profiles;
      await pumpDialogLauncher(
        tester,
        db: db,
        catalog: catalog,
        onOpen: (context) => showRecordOnePaymentSheet(
          context,
          groupId: 'g-eur',
          transfer: const Transfer(
            from: 'bob',
            to: 'user-1',
            amountMinor: 1500,
          ),
          simplify: false,
          currency: catalog.lookup('EUR')!,
          profiles: profiles,
          currentUserId: 'user-1',
        ),
      );
      expect(find.text('CLEARS THIS DIRECT IOU'), findsOneWidget);
      expect(find.text('RECORD €15.00'), findsOneWidget);
      await tester.tap(find.byKey(const Key('record-one-submit')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('record-one-done')), findsOneWidget);
      expect(find.text('Bob → you · €15.00'), findsOneWidget);
      expect(await db.settlementsDao.getSettlements('g-eur'), hasLength(1));
      await tester.pump(const Duration(milliseconds: 1300));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('record-one-sheet')), findsNothing);
    });
    testWidgets('custom sheet renders at 200% text scale without overflow', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedGroupDetailFixture(db);
      final profiles = goldenLisbonDetail(catalog).profiles;
      await pumpDialogLauncher(
        tester,
        db: db,
        catalog: catalog,
        textScale: 2,
        onOpen: (context) => showCustomPaymentSheet(
          context,
          groupId: 'g-eur',
          groupName: 'Lisbon Weekend',
          currency: catalog.lookup('EUR')!,
          memberIds: const <String>['user-1', 'bob', 'meera'],
          profiles: profiles,
          currentUserId: 'user-1',
        ),
      );

      expect(find.byKey(const Key('custom-payment-sheet')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('edit sheet renders at 200% text scale without overflow', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedGroupDetailFixture(db);
      await seedSettlement(
        db,
        id: 's-scale-edit',
        groupId: 'g-eur',
        fromUserId: 'bob',
        toUserId: 'user-1',
        amountMinor: 1500,
      );
      final row = (await db.settlementsDao.getSettlements('g-eur')).single;
      final profiles = goldenLisbonDetail(catalog).profiles;
      await pumpDialogLauncher(
        tester,
        db: db,
        catalog: catalog,
        textScale: 2,
        onOpen: (context) => showSettlementEditSheet(
          context,
          groupId: 'g-eur',
          groupName: 'Lisbon Weekend',
          currency: catalog.lookup('EUR')!,
          memberIds: const <String>['user-1', 'bob', 'meera'],
          profiles: profiles,
          currentUserId: 'user-1',
          settlement: row,
          pending: false,
        ),
      );

      expect(find.byKey(const Key('settlement-edit-sheet')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Payment sheet goldens', () {
    goldenTest(
      'custom_payment_sheet',
      (context) {
        final detail = goldenLisbonDetail(catalog);
        return goldenSettleHost(
          catalog: catalog,
          detail: detail,
          child: Scaffold(
            backgroundColor: TeiloColors.graphite,
            body: CustomPaymentSheet(
              groupId: 'g-eur',
              groupName: 'Lisbon Weekend',
              currency: catalog.lookup('EUR')!,
              memberIds: const <String>['user-1', 'bob', 'meera'],
              profiles: detail.profiles,
              currentUserId: 'user-1',
              initialTransfer: const Transfer(
                from: 'meera',
                to: 'user-1',
                amountMinor: 2070,
              ),
            ),
          ),
        );
      },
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
      'record_one_payment_sheet',
      (context) {
        final detail = goldenLisbonDetail(catalog);
        return goldenSettleHost(
          catalog: catalog,
          detail: detail,
          child: Scaffold(
            backgroundColor: TeiloColors.graphite,
            body: Stack(
              children: <Widget>[
                Positioned.fill(
                  child: RecordOnePaymentSheet(
                    groupId: 'g-eur',
                    transfer: const Transfer(
                      from: 'meera',
                      to: 'user-1',
                      amountMinor: 2070,
                    ),
                    simplify: true,
                    currency: catalog.lookup('EUR')!,
                    profiles: detail.profiles,
                    currentUserId: 'user-1',
                  ),
                ),
              ],
            ),
          ),
        );
      },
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
      'settlement_edit_sheet',
      (context) {
        final detail = goldenLisbonDetail(catalog);
        final settlement = Settlement(
          id: 's-edit',
          groupId: 'g-eur',
          fromUserId: 'bob',
          toUserId: 'user-1',
          amountMinor: 1500,
          currency: 'EUR',
          settlementDate: '2026-12-19',
          note: 'Cash',
          createdBy: 'user-1',
          serverVersion: 1,
          updatedAt: DateTime.utc(2026, 12, 19, 9),
          deleted: false,
        );
        return goldenSettleHost(
          catalog: catalog,
          detail: detail,
          payments: <PaymentRowData>[
            PaymentRowData(settlement: settlement, pending: true),
          ],
          child: Scaffold(
            backgroundColor: TeiloColors.graphite,
            body: SettlementEditSheet(
              groupId: 'g-eur',
              groupName: 'Lisbon Weekend',
              currency: catalog.lookup('EUR')!,
              memberIds: const <String>['user-1', 'bob', 'meera'],
              profiles: detail.profiles,
              currentUserId: 'user-1',
              pending: true,
              settlement: settlement,
            ),
          ),
        );
      },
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
      'confirm_delete_payment',
      (context) => goldenSettleHost(
        catalog: catalog,
        detail: goldenLisbonDetail(catalog),
        child: Scaffold(
          backgroundColor: TeiloColors.graphite,
          body: ConfirmSheet(
            kind: ConfirmKind.deleteSettlement,
            onCancel: () {},
            onConfirm: () {},
          ),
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
