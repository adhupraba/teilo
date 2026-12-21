import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/routes.dart';
import 'package:teilo/core/api/api.dart' show NetworkFailure, SnapshotResponse;
import 'package:teilo/core/api/models/models.dart'
    as models
    show GroupMember, GroupWithMemberships, PublicProfile;
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/ledger/balance_calculator.dart';
import 'package:teilo/core/ledger/group_ledger.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/sync/sync_controller.dart';
import 'package:teilo/core/sync/sync_state.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/motion/tween_number.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/groups/data/group_detail_repository.dart';
import 'package:teilo/features/groups/data/groups_repository.dart';
import 'package:teilo/features/groups/presentation/group_detail_screen.dart';
import 'package:teilo/features/groups/presentation/widgets/balance_hero.dart';

import '../../app/router_test_helpers.dart';
import '../../support/fake_api.dart';
import '../../support/golden.dart';
import '../../support/pump.dart';
import 'groups_test_helpers.dart';

Future<GroupDetailState> _waitForDetail(
  ProviderContainer container,
  String groupId, {
  bool expectError = false,
}) async {
  for (var attempt = 0; attempt < 200; attempt++) {
    final state = container.read(groupDetailProvider(groupId));
    if (state.data != null || (expectError && state.error)) {
      return state;
    }
    await Future<void>.delayed(const Duration(milliseconds: 2));
  }
  return await Future<GroupDetailState>.value(
    container.read(groupDetailProvider(groupId)),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CurrencyCatalog catalog;
  setUpAll(() async {
    catalog = await CurrencyCatalog.fromAsset();
  });

  group('groupDetailProvider', () {
    test(
      'computes group, members, profiles, role and ledger balance for a group',
      () async {
        final db = openGroupsTestDb();
        final clock = testGroupsClock();
        await seedGroupDetailFixture(db);
        final container = createGroupDetailContainer(
          db: db,
          catalog: catalog,
          clock: clock,
        );
        addTearDown(container.dispose);
        final sub = container.listen(groupDetailProvider('g-eur'), (_, _) {});
        addTearDown(sub.close);

        final state = await _waitForDetail(container, 'g-eur');
        final data = state.data!;
        expect(data.group.id, 'g-eur');
        expect(data.group.name, 'Lisbon Weekend');
        expect(data.group.currency, 'EUR');
        expect(data.currency.code, 'EUR');
        expect(data.members.map((member) => member.userId).toList(), <String>[
          'user-1',
          'bob',
          'meera',
        ]);
        expect(data.memberCount, 3);
        expect(data.profiles['bob']!.displayName, 'Bob');
        expect(data.ownMembership!.role, 'owner');
        expect(data.role, 'owner');
        expect(data.isOwner, isTrue);
        expect(data.left, isFalse);
        expect(data.netMinor, 2070);
        expect(data.peopleWhoOweYou, 2);
        expect(data.hasRows, isTrue);
        expect(data.ledger.standWhere('user-1'), 2070);
        expect(data.ledger.standWhere('bob'), 1860);
        expect(data.ledger.standWhere('meera'), -3930);
      },
    );

    test('reports left flag and role for a left group', () async {
      final db = openGroupsTestDb();
      await seedLeftGroupFixture(db);
      final container = createGroupDetailContainer(
        db: db,
        catalog: catalog,
        clock: testGroupsClock(),
      );
      addTearDown(container.dispose);
      final sub = container.listen(groupDetailProvider('g-left'), (_, _) {});
      addTearDown(sub.close);

      final state = await _waitForDetail(container, 'g-left');
      final data = state.data!;
      expect(data.left, isTrue);
      expect(data.role, 'member');
      expect(data.isOwner, isFalse);
      expect(data.memberCount, 2);
      expect(data.netMinor, 0);
      expect(data.hasRows, isTrue);
    });

    test(
      'unknown group exposes loading then error and retry recovers',
      () async {
        final db = openGroupsTestDb();
        final completer = Completer<void>();
        final refresher = TestSnapshotRefresher((groupId) {
          return completer.future;
        });
        final container = createGroupDetailContainer(
          db: db,
          catalog: catalog,
          clock: testGroupsClock(),
          snapshotRefresher: refresher,
        );
        addTearDown(container.dispose);
        final sub = container.listen(
          groupDetailProvider('g-unknown'),
          (_, _) {},
        );
        addTearDown(sub.close);

        await Future<void>.delayed(const Duration(milliseconds: 5));
        expect(refresher.calls, <String>['g-unknown']);
        final loading = container.read(groupDetailProvider('g-unknown'));
        expect(loading.isLoading, isTrue);
        expect(loading.data, isNull);

        completer.completeError(const NetworkFailure());
        final failed = await _waitForDetail(
          container,
          'g-unknown',
          expectError: true,
        );
        expect(failed.isError, isTrue);
        expect(failed.data, isNull);

        refresher.handler = (groupId) async {
          await seedProfile(db, id: 'user-1', displayName: 'Alice');
          await seedGroup(db, id: groupId, name: 'Recovered Group');
          await seedMember(
            db,
            groupId: groupId,
            userId: 'user-1',
            role: 'owner',
          );
        };
        await container.read(groupDetailProvider('g-unknown').notifier).retry();
        final recovered = await _waitForDetail(container, 'g-unknown');
        expect(recovered.data!.group.name, 'Recovered Group');
        expect(refresher.calls, <String>['g-unknown', 'g-unknown']);
      },
    );

    test(
      'unknown group loads through the ApiGroupSnapshotRefresher path',
      () async {
        final db = openGroupsTestDb();
        final stamped = DateTime.utc(2026, 12, 19, 12);
        final api = FakeApi()
          ..enqueueResult(
            'groupSnapshot',
            SnapshotResponse(
              cursor: 1,
              group: models.GroupWithMemberships(
                id: 'g-snap',
                name: 'Snapshot Group',
                currency: 'EUR',
                icon: '',
                color: 1,
                simplifyDebts: true,
                createdBy: 'user-1',
                version: 1,
                createdAt: stamped,
                updatedAt: stamped,
                memberships: <models.GroupMember>[
                  models.GroupMember(
                    groupId: 'g-snap',
                    userId: 'user-1',
                    role: 'owner',
                    muted: false,
                    joinedAt: stamped,
                    leftAt: null,
                    version: 1,
                    updatedAt: stamped,
                  ),
                ],
              ),
              profiles: <models.PublicProfile>[
                models.PublicProfile(
                  id: 'user-1',
                  displayName: 'Alice',
                  avatarColor: 0,
                  locale: 'en',
                  version: 1,
                  createdAt: stamped,
                  updatedAt: stamped,
                ),
              ],
              expenses: const [],
              settlements: const [],
              comments: const [],
              activity: const [],
            ),
          );
        final container = createGroupDetailContainer(
          db: db,
          catalog: catalog,
          clock: testGroupsClock(),
          apiClient: api,
        );
        addTearDown(container.dispose);
        final sub = container.listen(groupDetailProvider('g-snap'), (_, _) {});
        addTearDown(sub.close);

        final state = await _waitForDetail(container, 'g-snap');
        expect(state.data!.group.name, 'Snapshot Group');
        expect(state.data!.memberCount, 1);
        expect(state.data!.role, 'owner');
        expect(
          api.calls.map((call) => call.operation),
          contains('groupSnapshot'),
        );
      },
    );

    test('group without own membership is treated as read-only', () async {
      final db = openGroupsTestDb();
      await seedProfile(db, id: 'bob', displayName: 'Bob');
      await seedGroup(db, id: 'g-orphan', name: 'Orphan Group', ownerId: 'bob');
      await seedMember(db, groupId: 'g-orphan', userId: 'bob', role: 'owner');
      final container = createGroupDetailContainer(
        db: db,
        catalog: catalog,
        clock: testGroupsClock(),
      );
      addTearDown(container.dispose);
      final sub = container.listen(groupDetailProvider('g-orphan'), (_, _) {});
      addTearDown(sub.close);

      final state = await _waitForDetail(container, 'g-orphan');
      final data = state.data!;
      expect(data.left, isTrue);
      expect(data.isActiveMember, isFalse);
      expect(data.role, 'member');
      expect(data.isOwner, isFalse);
    });

    test(
      'group disappearing after load surfaces retry instead of stuck loading',
      () async {
        final db = openGroupsTestDb();
        await seedProfile(db, id: 'user-1', displayName: 'Alice');
        await seedGroup(db, id: 'g-gone', name: 'Gone Group');
        await seedMember(
          db,
          groupId: 'g-gone',
          userId: 'user-1',
          role: 'owner',
        );
        final refresher = TestSnapshotRefresher();
        final container = createGroupDetailContainer(
          db: db,
          catalog: catalog,
          clock: testGroupsClock(),
          snapshotRefresher: refresher,
        );
        addTearDown(container.dispose);
        final sub = container.listen(groupDetailProvider('g-gone'), (_, _) {});
        addTearDown(sub.close);

        final loaded = await _waitForDetail(container, 'g-gone');
        expect(loaded.data!.group.name, 'Gone Group');

        await db.groupsDao.softDeleteGroup(
          'g-gone',
          serverVersion: 2,
          updatedAt: DateTime.utc(2026, 12, 20),
        );
        var failed = container.read(groupDetailProvider('g-gone'));
        for (var attempt = 0; attempt < 200 && !failed.isError; attempt++) {
          await Future<void>.delayed(const Duration(milliseconds: 2));
          failed = container.read(groupDetailProvider('g-gone'));
        }
        expect(failed.isError, isTrue);
        expect(failed.data, isNull);
        expect(refresher.calls, <String>['g-gone']);
      },
    );

    test('pendingOutboxProvider tracks pending expense ids', () async {
      final db = openGroupsTestDb();
      await seedGroupDetailFixture(db);
      await seedPendingExpense(db, groupId: 'g-eur', expenseId: 'e-dinner');
      final container = createGroupDetailContainer(
        db: db,
        catalog: catalog,
        clock: testGroupsClock(),
      );
      addTearDown(container.dispose);
      final sub = container.listen(pendingOutboxProvider, (_, _) {});
      addTearDown(sub.close);

      final snapshot = await container.read(pendingOutboxProvider.future);
      expect(snapshot.isExpensePending('e-dinner'), isTrue);
      expect(snapshot.isExpensePending('e-fado'), isFalse);
      expect(snapshot.hasPendingInGroup('g-eur'), isTrue);
    });
  });

  group('GroupDetailScreen', () {
    testWidgets('renders top bar, header, hero, tabs and FAB', (tester) async {
      final db = openGroupsTestDb();
      await seedGroupDetailFixture(db);
      await pumpGroupDetailScreen(
        tester,
        db: db,
        catalog: catalog,
        groupId: 'g-eur',
        reducedMotion: true,
      );

      expect(find.byType(GroupDetailScreen), findsOneWidget);
      expect(find.text('GROUP · EUR'), findsOneWidget);
      expect(find.text('Lisbon Weekend'), findsOneWidget);
      expect(find.byType(TeiloGroupTile), findsOneWidget);
      expect(find.text('3 MEMBERS'), findsOneWidget);
      expect(find.byType(TeiloAvatar), findsNWidgets(3));

      expect(find.text('YOUR BALANCE'), findsOneWidget);
      expect(find.text('SIMPLIFY ON'), findsOneWidget);
      expect(find.text('€20.70'), findsOneWidget);
      expect(find.text('OWED TO YOU · 2 PEOPLE OWE YOU'), findsOneWidget);
      expect(find.byKey(const Key('balance-hero-amount')), findsOneWidget);

      expect(find.text('EXPENSES'), findsOneWidget);
      expect(find.text('BALANCES'), findsOneWidget);
      expect(find.text('PAYMENTS'), findsOneWidget);
      expect(find.byKey(const Key('group-tab-expenses')), findsOneWidget);
      expect(find.byKey(const Key('group-fab')), findsOneWidget);
      expect(find.byKey(const Key('group-stats')), findsOneWidget);
      expect(find.byKey(const Key('group-settings')), findsOneWidget);
      expect(find.byKey(const Key('group-readonly-lock')), findsNothing);
      expect(find.byType(FloatingActionButton), findsNothing);
    });

    testWidgets('tab segment switch and initial payments tab', (tester) async {
      final db = openGroupsTestDb();
      await seedGroupDetailFixture(db);
      await pumpGroupDetailScreen(
        tester,
        db: db,
        catalog: catalog,
        groupId: 'g-eur',
        initialTab: 'payments',
        reducedMotion: true,
      );

      expect(find.byKey(const Key('group-tab-payments')), findsOneWidget);
      expect(find.byKey(const Key('group-tab-expenses')), findsNothing);
      expect(find.byKey(const Key('group-fab')), findsNothing);

      await tester.tap(find.text('BALANCES'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('group-tab-balances')), findsOneWidget);
      expect(find.byKey(const Key('group-fab')), findsOneWidget);

      await tester.tap(find.text('EXPENSES'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('group-tab-expenses')), findsOneWidget);
      expect(find.byKey(const Key('expenses-search')), findsOneWidget);
      expect(find.byKey(const Key('group-fab')), findsOneWidget);
    });

    testWidgets('missing own membership renders read-only and hides actions', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedProfile(db, id: 'bob', displayName: 'Bob');
      await seedGroup(db, id: 'g-orphan', name: 'Orphan Group', ownerId: 'bob');
      await seedMember(db, groupId: 'g-orphan', userId: 'bob', role: 'owner');
      await pumpGroupDetailScreen(
        tester,
        db: db,
        catalog: catalog,
        groupId: 'g-orphan',
        reducedMotion: true,
      );

      expect(find.text('LEFT · READ-ONLY'), findsOneWidget);
      expect(find.byKey(const Key('group-readonly-lock')), findsOneWidget);
      expect(find.byKey(const Key('group-fab')), findsNothing);
      expect(find.byKey(const Key('group-settings')), findsNothing);
      expect(find.byKey(const Key('expenses-share-invite')), findsNothing);
    });

    testWidgets('renders at 200% text scale without overflow', (tester) async {
      final db = openGroupsTestDb();
      await seedGroupDetailFixture(db);
      await pumpGroupDetailScreen(
        tester,
        db: db,
        catalog: catalog,
        groupId: 'g-eur',
        reducedMotion: true,
        textScale: 2,
      );

      expect(find.byType(GroupDetailScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('left group shows read-only bar, lock and hides actions', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedLeftGroupFixture(db);
      await pumpGroupDetailScreen(
        tester,
        db: db,
        catalog: catalog,
        groupId: 'g-left',
        reducedMotion: true,
      );

      expect(find.text('LEFT · READ-ONLY'), findsOneWidget);
      expect(find.text('READ-ONLY'), findsOneWidget);
      expect(
        find.text('You left this group. Its history stays on this device.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('group-readonly-lock')), findsOneWidget);
      expect(find.byKey(const Key('group-settings')), findsNothing);
      expect(find.byKey(const Key('group-fab')), findsNothing);
      expect(find.text('YOU LEFT THIS GROUP · HISTORY KEPT'), findsOneWidget);
      expect(find.text('€0.00'), findsOneWidget);
      expect(find.text('EXPENSES'), findsOneWidget);
    });

    testWidgets('empty group hero says nothing to split yet', (tester) async {
      final db = openGroupsTestDb();
      await seedEmptyGroupFixture(db);
      await pumpGroupDetailScreen(
        tester,
        db: db,
        catalog: catalog,
        groupId: 'g-empty',
        reducedMotion: true,
      );

      expect(find.text('Porto Spring'), findsOneWidget);
      expect(find.text('1 MEMBER · JUST YOU'), findsOneWidget);
      expect(find.text('€0.00'), findsOneWidget);
      expect(find.text('NOTHING TO SPLIT YET'), findsOneWidget);
    });

    testWidgets('unknown group shows loading card then error retry card', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      final completer = Completer<void>();
      final refresher = TestSnapshotRefresher((groupId) => completer.future);
      await pumpGroupDetailScreen(
        tester,
        db: db,
        catalog: catalog,
        groupId: 'g-unknown',
        snapshotRefresher: refresher,
        reducedMotion: true,
        settle: false,
      );
      await tester.pump();

      expect(find.byKey(const Key('group-detail-loading')), findsOneWidget);
      expect(refresher.calls, <String>['g-unknown']);

      completer.completeError(const NetworkFailure());
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('group-detail-error')), findsOneWidget);
      expect(
        find.text(
          "Couldn't load this group yet. Check your connection and retry.",
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('group-detail-retry')), findsOneWidget);

      refresher.handler = (groupId) async {
        await seedProfile(db, id: 'user-1', displayName: 'Alice');
        await seedGroup(db, id: groupId, name: 'Recovered Group');
        await seedMember(db, groupId: groupId, userId: 'user-1', role: 'owner');
      };
      await tester.tap(find.byKey(const Key('group-detail-retry')));
      await tester.pumpAndSettle();
      expect(find.text('Recovered Group'), findsOneWidget);
      expect(refresher.calls, hasLength(2));
    });

    testWidgets('syncing status shows hero sweep', (tester) async {
      final db = openGroupsTestDb();
      await seedGroupDetailFixture(db);
      await pumpGroupDetailScreen(
        tester,
        db: db,
        catalog: catalog,
        groupId: 'g-eur',
        syncState: const SyncState(status: SyncStatus.syncing()),
        reducedMotion: true,
      );
      expect(find.byKey(const Key('balance-hero-sweep')), findsOneWidget);
    });

    testWidgets('idle status hides hero sweep', (tester) async {
      final db = openGroupsTestDb();
      await seedGroupDetailFixture(db);
      await pumpGroupDetailScreen(
        tester,
        db: db,
        catalog: catalog,
        groupId: 'g-eur',
        reducedMotion: true,
      );
      expect(find.byKey(const Key('balance-hero-sweep')), findsNothing);
    });

    testWidgets('top bar keys navigate to stats and settings routes', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedGroupDetailFixture(db);
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedIn('user-1'),
        bootState: const BootState.readyAuthenticated(testAuthUser),
        database: db,
      );
      harness.router.go('/groups/g-eur');
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('group-stats')));
      await tester.pumpAndSettle();
      expect(harness.path, '/groups/g-eur/stats');

      harness.router.pop();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('group-settings')));
      await tester.pumpAndSettle();
      expect(harness.path, '/groups/g-eur/settings');
      expect(find.byKey(const Key('group-settings-screen')), findsOneWidget);
    });

    testWidgets('router reads tab query and payments alias', (tester) async {
      final db = openGroupsTestDb();
      await seedGroupDetailFixture(db);
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedIn('user-1'),
        bootState: const BootState.readyAuthenticated(testAuthUser),
        database: db,
      );

      harness.router.go('/groups/g-eur?tab=balances');
      await tester.pumpAndSettle();
      expect(harness.path, '/groups/g-eur');
      expect(find.byType(GroupDetailScreen), findsOneWidget);
      expect(find.byKey(const Key('group-tab-balances')), findsOneWidget);

      harness.router.go('/groups/g-eur?tab=payments');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('group-tab-payments')), findsOneWidget);

      harness.router.go('/groups/g-eur/payments');
      await tester.pumpAndSettle();
      expect(harness.path, '/groups/g-eur/payments');
      expect(find.byKey(const Key('group-tab-payments')), findsOneWidget);

      harness.router.go(goGroup('g-eur'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('group-tab-expenses')), findsOneWidget);
    });
  });

  group('BalanceHero', () {
    Future<void> pumpHero(
      WidgetTester tester, {
      required int netMinor,
      Currency? currency,
      bool simplifyDebts = true,
      bool left = false,
      bool hasRows = true,
      int peopleWhoOweYou = 0,
      bool syncing = false,
      bool reducedMotion = false,
      Key? key,
    }) async {
      final eur = currency ?? catalog.lookup('EUR')!;
      await tester.pumpWidget(
        TeiloTestHost(
          reducedMotion: reducedMotion,
          child: Scaffold(
            backgroundColor: TeiloColors.graphite,
            body: BalanceHero(
              key: key,
              netMinor: netMinor,
              currency: eur,
              simplifyDebts: simplifyDebts,
              left: left,
              hasRows: hasRows,
              peopleWhoOweYou: peopleWhoOweYou,
              syncing: syncing,
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('first paint is static and updates tween to new amount', (
      tester,
    ) async {
      await pumpHero(
        tester,
        netMinor: 3000,
        peopleWhoOweYou: 2,
        key: const ValueKey<String>('hero'),
      );
      expect(find.text('€30.00'), findsOneWidget);
      expect(find.text('OWED TO YOU · 2 PEOPLE OWE YOU'), findsOneWidget);
      expect(find.byType(TweenedNumber), findsOneWidget);
      final owedText = tester.widget<Text>(find.text('€30.00'));
      expect(owedText.style!.color, TeiloColors.acid);

      await pumpHero(
        tester,
        netMinor: 5000,
        peopleWhoOweYou: 1,
        key: const ValueKey<String>('hero'),
      );
      expect(find.text('€30.00'), findsOneWidget);
      expect(find.text('€50.00'), findsNothing);

      await tester.pump(const Duration(milliseconds: 320));
      expect(find.text('€50.00'), findsNothing);

      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('€50.00'), findsOneWidget);
      expect(find.text('OWED TO YOU · 1 PERSON OWES YOU'), findsOneWidget);
      final updated = tester.widget<Text>(find.text('€50.00'));
      expect(updated.style!.color, TeiloColors.acid);
    });

    testWidgets('reduced motion snaps immediately to the final value', (
      tester,
    ) async {
      await pumpHero(
        tester,
        netMinor: -1500,
        reducedMotion: true,
        key: const ValueKey<String>('hero'),
      );
      expect(find.text('€15.00'), findsOneWidget);
      final text = tester.widget<Text>(find.text('€15.00'));
      expect(text.style!.color, TeiloColors.rose);
      expect(find.text('YOU OWE · SETTLE FROM BALANCES'), findsOneWidget);

      await pumpHero(
        tester,
        netMinor: 2500,
        reducedMotion: true,
        key: const ValueKey<String>('hero'),
      );
      expect(find.text('€25.00'), findsOneWidget);
    });

    testWidgets('formats zero-decimal currencies and square sublines', (
      tester,
    ) async {
      await pumpHero(
        tester,
        netMinor: -18000,
        currency: catalog.lookup('JPY'),
        reducedMotion: true,
      );
      expect(find.text('¥18,000'), findsOneWidget);
      final text = tester.widget<Text>(find.text('¥18,000'));
      expect(text.style!.color, TeiloColors.rose);

      await pumpHero(
        tester,
        netMinor: 0,
        currency: catalog.lookup('JPY'),
        reducedMotion: true,
      );
      expect(find.text('¥0'), findsOneWidget);
      expect(find.text('ALL SQUARE IN JPY'), findsOneWidget);

      await pumpHero(tester, netMinor: 0, hasRows: false, reducedMotion: true);
      expect(find.text('NOTHING TO SPLIT YET'), findsOneWidget);

      await pumpHero(tester, netMinor: 0, left: true, reducedMotion: true);
      expect(find.text('YOU LEFT THIS GROUP · HISTORY KEPT'), findsOneWidget);
    });

    testWidgets('direct IOUs label and left subline render', (tester) async {
      await pumpHero(
        tester,
        netMinor: 100,
        simplifyDebts: false,
        reducedMotion: true,
      );
      expect(find.text('DIRECT IOUS'), findsOneWidget);
    });
  });

  group('Group detail goldens', () {
    GroupDetailData dataFor({
      required String groupId,
      required String name,
      String currency = 'EUR',
      String icon = '',
      int color = 0,
      bool left = false,
      bool simplifyDebts = true,
      int netMinor = 0,
      int peopleWhoOweYou = 0,
      bool hasRows = true,
      String iconForMembers = 'plane',
    }) {
      final group = Group(
        id: groupId,
        name: name,
        currency: currency,
        icon: iconForMembers,
        color: color,
        simplifyDebts: simplifyDebts,
        createdBy: 'user-1',
        serverVersion: 1,
        updatedAt: DateTime.utc(2026, 12, 19, 8),
        deleted: false,
      );
      final owner = GroupMember(
        groupId: groupId,
        userId: 'user-1',
        role: left ? 'member' : 'owner',
        muted: false,
        joinedAt: DateTime.utc(2026, 12),
        leftAt: left ? DateTime.utc(2026, 12, 10) : null,
        serverVersion: 1,
        updatedAt: DateTime.utc(2026, 12),
      );
      final bob = GroupMember(
        groupId: groupId,
        userId: 'bob',
        role: 'member',
        muted: false,
        joinedAt: DateTime.utc(2026, 12),
        serverVersion: 1,
        updatedAt: DateTime.utc(2026, 12),
      );
      final meera = GroupMember(
        groupId: groupId,
        userId: 'meera',
        role: 'member',
        muted: false,
        joinedAt: DateTime.utc(2026, 12),
        serverVersion: 1,
        updatedAt: DateTime.utc(2026, 12),
      );
      final profiles = <String, Profile>{
        'user-1': Profile(
          id: 'user-1',
          email: '',
          displayName: 'Alice',
          avatarColor: 0,
          locale: 'en',
          notificationPrefs: '{}',
          serverVersion: 1,
          updatedAt: DateTime.utc(2026, 12),
          deleted: false,
        ),
        'bob': Profile(
          id: 'bob',
          email: '',
          displayName: 'Bob',
          avatarColor: 1,
          locale: 'en',
          notificationPrefs: '{}',
          serverVersion: 1,
          updatedAt: DateTime.utc(2026, 12),
          deleted: false,
        ),
        'meera': Profile(
          id: 'meera',
          email: '',
          displayName: 'Meera',
          avatarColor: 2,
          locale: 'en',
          notificationPrefs: '{}',
          serverVersion: 1,
          updatedAt: DateTime.utc(2026, 12),
          deleted: false,
        ),
      };
      final ledger = GroupLedger(
        members: const <String>['user-1', 'bob', 'meera'],
        expenses: const <ExpenseLedgerRow>[],
        currentUserId: 'user-1',
      );
      return GroupDetailData(
        group: group,
        members: <GroupMember>[owner, bob, meera],
        ownMembership: owner,
        profiles: profiles,
        currency: catalog.lookup(currency)!,
        ledger: ledger,
        netMinor: netMinor,
        peopleWhoOweYou: peopleWhoOweYou,
        hasRows: hasRows,
        currentUserId: 'user-1',
      );
    }

    GroupExpenseRowData rowFor({
      required String id,
      required String title,
      required int amountMinor,
      required String category,
      required String date,
      required Map<String, int> payers,
      required Map<String, int> splits,
      required int effect,
      bool pending = false,
      bool includeYouAsPayer = true,
    }) {
      final payerIds =
          payers.entries
              .where((entry) => entry.value > 0)
              .map((entry) => entry.key)
              .toList()
            ..sort((a, b) {
              if (includeYouAsPayer) {
                if (a == 'user-1') return -1;
                if (b == 'user-1') return 1;
              }
              return a.compareTo(b);
            });
      return GroupExpenseRowData(
        expense: Expense(
          id: id,
          groupId: 'g-eur',
          description: title,
          amountMinor: amountMinor,
          currency: 'EUR',
          category: category,
          expenseDate: date,
          splitMode: 'equal',
          createdBy: payers.keys.first,
          serverVersion: 1,
          updatedAt: DateTime.utc(2026, 12, 19, 9),
          deleted: false,
        ),
        payers: payers,
        splits: splits,
        payerIds: payerIds,
        yourEffectMinor: effect,
        pending: pending,
      );
    }

    List<GroupExpenseRowData> fixtureRows() {
      return <GroupExpenseRowData>[
        rowFor(
          id: 'e-dinner',
          title: 'Dinner at Time Out Market',
          amountMinor: 4500,
          category: 'food_drink',
          date: '2026-12-19',
          payers: const <String, int>{'user-1': 4500},
          splits: const <String, int>{
            'user-1': 1500,
            'bob': 1500,
            'meera': 1500,
          },
          effect: 3000,
        ),
        rowFor(
          id: 'e-fado',
          title: 'Fado night tickets',
          amountMinor: 5400,
          category: 'entertainment',
          date: '2026-12-18',
          payers: const <String, int>{'bob': 5400},
          splits: const <String, int>{
            'user-1': 1800,
            'bob': 1800,
            'meera': 1800,
          },
          effect: -1800,
          includeYouAsPayer: false,
        ),
        rowFor(
          id: 'e-tram',
          title: 'Tram 28 tickets',
          amountMinor: 1890,
          category: 'transport',
          date: '2026-12-18',
          payers: const <String, int>{'bob': 1890},
          splits: const <String, int>{'user-1': 630, 'bob': 630, 'meera': 630},
          effect: -630,
          includeYouAsPayer: false,
        ),
      ];
    }

    Widget host({
      required GroupDetailData data,
      required List<GroupExpenseRowData> rows,
      String? initialTab,
      String groupId = 'g-eur',
      SyncState syncState = const SyncState(),
    }) {
      return ProviderScope(
        overrides: [
          groupDetailProvider.overrideWithBuild(
            (ref, notifier) => GroupDetailState(data: data),
          ),
          groupExpensesProvider(
            data.group.id,
          ).overrideWithValue(AsyncValue<List<GroupExpenseRowData>>.data(rows)),
          syncControllerProvider.overrideWith(
            () => TestSyncController(syncState),
          ),
          groupsClockProvider.overrideWithValue(testGroupsClock()),
        ],
        child: GroupDetailScreen(groupId: groupId, initialTab: initialTab),
      );
    }

    goldenTest(
      'group_detail_expenses',
      (context) => host(
        data: dataFor(
          groupId: 'g-eur',
          name: 'Lisbon Weekend',
          netMinor: 2070,
          peopleWhoOweYou: 2,
        ),
        rows: fixtureRows(),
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
      'group_detail_expenses_scale200',
      (context) => host(
        data: dataFor(
          groupId: 'g-eur',
          name: 'Lisbon Weekend',
          netMinor: 2070,
          peopleWhoOweYou: 2,
        ),
        rows: fixtureRows(),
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
      'group_detail_empty',
      (context) => host(
        data: dataFor(
          groupId: 'g-empty',
          name: 'Porto Spring',
          color: 1,
          iconForMembers: '',
          hasRows: false,
        ),
        rows: const <GroupExpenseRowData>[],
        groupId: 'g-empty',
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
      'group_detail_search',
      (context) => host(
        data: dataFor(
          groupId: 'g-eur',
          name: 'Lisbon Weekend',
          netMinor: 2070,
          peopleWhoOweYou: 2,
        ),
        rows: fixtureRows(),
      ),
      platforms: const <TargetPlatform>[
        TargetPlatform.iOS,
        TargetPlatform.android,
      ],
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) async {
        await tester.pumpAndSettle();
        final field = find.descendant(
          of: find.byKey(const Key('expenses-search')),
          matching: find.byType(TextField),
        );
        await tester.enterText(field, 'fado');
        await tester.pumpAndSettle();
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
      },
    );

    goldenTest(
      'group_detail_readonly',
      (context) => host(
        data: dataFor(
          groupId: 'g-left',
          name: 'Barcelona 2025',
          color: 3,
          left: true,
          iconForMembers: '',
        ),
        rows: <GroupExpenseRowData>[
          rowFor(
            id: 'e-tapas',
            title: 'Tapas at El Born',
            amountMinor: 4200,
            category: 'food_drink',
            date: '2026-12-14',
            payers: const <String, int>{'meera': 4200},
            splits: const <String, int>{'user-1': 2100, 'meera': 2100},
            effect: -2100,
            includeYouAsPayer: false,
          ),
        ],
        groupId: 'g-left',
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
