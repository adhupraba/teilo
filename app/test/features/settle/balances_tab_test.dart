import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/sync/sync_state.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/features/groups/presentation/group_detail_screen.dart';
import 'package:teilo/features/settle/data/settle_repository.dart';
import 'package:teilo/features/settle/presentation/settle_up_screen.dart';

import '../../support/golden.dart';
import 'settle_test_helpers.dart';

Future<void> _waitUntil(bool Function() predicate) async {
  for (var attempt = 0; attempt < 300; attempt++) {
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

  group('balancesProvider and simplifyProvider', () {
    test('computes net rows, paid totals, bento totals and plans', () async {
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
      final simplifySub = container.listen(
        simplifyProvider('g-eur'),
        (_, _) {},
      );
      addTearDown(simplifySub.close);

      final data = (await container.read(balancesProvider('g-eur').future))!;
      expect(data.group.id, 'g-eur');
      expect(data.currency.code, 'EUR');
      expect(data.left, isFalse);
      expect(data.simplify, isTrue);
      expect(data.currentUserId, 'user-1');
      expect(data.memberIds, <String>['user-1', 'bob', 'meera']);
      expect(data.netRows.map((row) => row.userId).toList(), <String>[
        'user-1',
        'bob',
        'meera',
      ]);
      expect(data.netRows[0].netMinor, 2070);
      expect(data.netRows[0].paidMinor, 7500);
      expect(data.netRows[1].netMinor, 1860);
      expect(data.netRows[1].paidMinor, 7290);
      expect(data.netRows[2].netMinor, -3930);
      expect(data.netRows[2].paidMinor, 0);
      expect(data.spentByYouMinor, 7500);
      expect(data.totalSpentMinor, 14790);
      expect(data.expenseCount, 4);
      expect(data.simplifiedPlan, hasLength(2));
      expect(data.directPlan, hasLength(3));
      expect(data.plan, hasLength(2));
      expect(data.plan.first.from, 'meera');
      expect(data.plan.first.to, 'user-1');
      expect(data.plan.first.amountMinor, 2070);
      expect(container.read(simplifyProvider('g-eur')).value, isTrue);
    });

    test(
      'setSimplify persists flag and outbox update and swaps the plan',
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
        final simplifySub = container.listen(
          simplifyProvider('g-eur'),
          (_, _) {},
        );
        addTearDown(simplifySub.close);
        await container.read(balancesProvider('g-eur').future);

        final repository = container.read(settleRepositoryProvider);
        await repository.setSimplify('g-eur', false);
        await _waitUntil(
          () =>
              container.read(balancesProvider('g-eur')).value?.simplify ==
              false,
        );

        final direct = container.read(balancesProvider('g-eur')).value!;
        expect(direct.simplify, isFalse);
        expect(direct.plan, hasLength(3));
        expect(direct.plan.map((t) => '${t.from}->${t.to}').toList(), <String>[
          'meera->bob',
          'bob->user-1',
          'meera->user-1',
        ]);
        expect(container.read(simplifyProvider('g-eur')).value, isFalse);
        expect((await db.groupsDao.getGroup('g-eur'))!.simplifyDebts, isFalse);

        final outbox = await db.outboxDao.get(OutboxScopeKeys.group('g-eur'));
        expect(outbox, isNotNull);
        expect(outbox!.op, 'update');
        expect(outbox.baseVersion, 1);
        final payload = jsonDecode(outbox.payload!) as Map<String, dynamic>;
        expect(payload['simplify_debts'], isFalse);
        expect(sync.calls, contains('kick'));

        await repository.setSimplify('g-eur', true);
        await _waitUntil(
          () =>
              container.read(balancesProvider('g-eur')).value?.simplify == true,
        );
        final coalesced = await db.outboxDao.get(
          OutboxScopeKeys.group('g-eur'),
        );
        expect(coalesced!.op, 'update');
        expect(
          (jsonDecode(coalesced.payload!)
              as Map<String, dynamic>)['simplify_debts'],
          isTrue,
        );
        expect(
          container.read(balancesProvider('g-eur')).value!.plan,
          hasLength(2),
        );
        expect((await db.groupsDao.getGroup('g-eur'))!.simplifyDebts, isTrue);
      },
    );
  });

  group('BalancesTab', () {
    testWidgets('renders CTA, net rows, bento and note with active FAB', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedGroupDetailFixture(db);
      await pumpGroupDetailScreen(
        tester,
        db: db,
        catalog: catalog,
        groupId: 'g-eur',
        initialTab: 'balances',
        reducedMotion: true,
      );

      expect(find.byKey(const Key('group-tab-balances')), findsOneWidget);
      expect(find.text('SETTLE UP · 2 PAYMENTS'), findsOneWidget);
      expect(find.text('Record a payment'), findsOneWidget);
      expect(find.byKey(const Key('balances-net-list')), findsOneWidget);
      expect(find.text('Alice'), findsOneWidget);
      expect(find.byKey(const Key('balances-you-tag')), findsOneWidget);
      expect(find.text('YOU'), findsOneWidget);
      expect(find.text('Bob'), findsOneWidget);
      expect(find.text('Meera'), findsOneWidget);
      expect(find.text('PAID €75.00'), findsOneWidget);
      expect(find.text('PAID €72.90'), findsOneWidget);
      expect(find.text('PAID €0.00'), findsOneWidget);
      expect(find.text('+€20.70'), findsOneWidget);
      expect(find.text('+€18.60'), findsOneWidget);
      expect(find.text('−€39.30'), findsOneWidget);
      expect(find.text('GETS BACK'), findsNWidgets(2));
      expect(find.text('PAYS'), findsOneWidget);
      expect(find.text('SPENT BY YOU'), findsOneWidget);
      expect(find.text('PAID OUT OF POCKET'), findsOneWidget);
      expect(find.text('TOTAL SPENT'), findsOneWidget);
      expect(find.text('€75.00'), findsOneWidget);
      expect(find.text('€147.90'), findsOneWidget);
      expect(find.text('4 EXPENSES'), findsOneWidget);
      expect(
        find.text(
          'Net per person in EUR. Positive gets money back, negative pays. '
          'Each group settles on its own.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('group-fab')), findsOneWidget);
    });

    testWidgets(
      'all-square group disables settle CTA and keeps the record link',
      (tester) async {
        final db = openGroupsTestDb();
        await seedSquareGroupFixture(db);
        await pumpGroupDetailScreen(
          tester,
          db: db,
          catalog: catalog,
          groupId: 'g-square',
          initialTab: 'balances',
          reducedMotion: true,
        );

        final cta = find.byKey(const Key('balances-settle-cta'));
        expect(cta, findsOneWidget);
        expect(tester.widget<TeiloCta>(cta).label, 'All square');
        expect(tester.widget<TeiloCta>(cta).state, TeiloCtaState.disabled);
        expect(find.text('ALL SQUARE'), findsOneWidget);
        expect(
          find.byKey(const Key('balances-record-payment')),
          findsOneWidget,
        );
        expect(find.text('Record a payment'), findsOneWidget);
        expect(find.byKey(const Key('group-fab')), findsOneWidget);
      },
    );

    testWidgets('left group shows read-only CTA and hides actions', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedLeftGroupFixture(db);
      await pumpGroupDetailScreen(
        tester,
        db: db,
        catalog: catalog,
        groupId: 'g-left',
        initialTab: 'balances',
        reducedMotion: true,
      );

      final cta = find.byKey(const Key('balances-settle-cta'));
      expect(cta, findsOneWidget);
      expect(tester.widget<TeiloCta>(cta).label, 'Read-only');
      expect(tester.widget<TeiloCta>(cta).state, TeiloCtaState.disabled);
      expect(find.byKey(const Key('balances-record-payment')), findsNothing);
      expect(find.text('Record a payment'), findsNothing);
      expect(find.byKey(const Key('group-fab')), findsNothing);
      expect(find.byKey(const Key('balances-net-list')), findsOneWidget);
    });

    testWidgets('Settle up CTA navigates to the settle route', (tester) async {
      final db = openGroupsTestDb();
      await seedGroupDetailFixture(db);
      final harness = await pumpAtLocation(
        tester,
        db: db,
        location: '/groups/g-eur?tab=balances',
      );

      expect(find.byType(GroupDetailScreen), findsOneWidget);
      await tester.tap(find.byKey(const Key('balances-settle-cta')));
      await tester.pumpAndSettle();
      expect(harness.path, '/groups/g-eur/settle');
      expect(find.byType(SettleUpScreen), findsOneWidget);
      expect(find.byKey(const Key('settle-up-screen')), findsOneWidget);
    });

    testWidgets('renders at 200% text scale without overflow', (tester) async {
      final db = openGroupsTestDb();
      await seedGroupDetailFixture(db);
      await pumpGroupDetailScreen(
        tester,
        db: db,
        catalog: catalog,
        groupId: 'g-eur',
        initialTab: 'balances',
        reducedMotion: true,
        textScale: 2,
      );
      expect(find.byType(GroupDetailScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Balances goldens', () {
    goldenTest(
      'balances_content',
      (context) => goldenSettleHost(
        catalog: catalog,
        balances: goldenLisbonBalances(catalog),
        detail: goldenLisbonDetail(catalog),
        child: const GroupDetailScreen(
          groupId: 'g-eur',
          initialTab: 'balances',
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
      'balances_all_square',
      (context) => goldenSettleHost(
        catalog: catalog,
        balances: goldenLisbonBalances(catalog, allSquare: true),
        detail: goldenLisbonDetail(catalog),
        child: const GroupDetailScreen(
          groupId: 'g-eur',
          initialTab: 'balances',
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
      'balances_content_scale200',
      (context) => goldenSettleHost(
        catalog: catalog,
        balances: goldenLisbonBalances(catalog),
        detail: goldenLisbonDetail(catalog),
        child: const GroupDetailScreen(
          groupId: 'g-eur',
          initialTab: 'balances',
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
