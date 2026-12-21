import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/api/models/models.dart' show UpdateGroupRequest;
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/database/providers.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/sync/sync_controller.dart';
import 'package:teilo/core/sync/sync_state.dart';
import 'package:teilo/design/motion/flash.dart';
import 'package:teilo/features/groups/data/groups_repository.dart';
import 'package:teilo/features/groups/presentation/groups_screen.dart';
import 'package:teilo/features/groups/presentation/new_group_sheet.dart';

import '../../app/router_test_helpers.dart';
import '../../support/golden.dart';
import 'groups_test_helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CurrencyCatalog catalog;
  setUpAll(() async {
    catalog = await CurrencyCatalog.fromAsset();
  });

  group('GroupsList provider', () {
    test(
      'sorts open and settled groups, counts groups and formats balances',
      () async {
        final db = openGroupsTestDb();
        final clock = testGroupsClock();
        await seedHomeFixture(db);
        await seedGroup(
          db,
          id: 'g-empty',
          name: 'Porto Spring',
          updatedAt: DateTime.utc(2026, 12, 19, 11),
        );
        await seedMember(
          db,
          groupId: 'g-empty',
          userId: 'user-1',
          role: 'owner',
        );
        await seedGroup(
          db,
          id: 'g-left',
          name: 'Barcelona 2025',
          updatedAt: DateTime.utc(2026, 12, 18, 8),
        );
        await seedMember(
          db,
          groupId: 'g-left',
          userId: 'user-1',
          leftAt: DateTime.utc(2026, 12, 10),
        );
        await seedGroup(
          db,
          id: 'g-deleted',
          name: 'Deleted trip',
          updatedAt: DateTime.utc(2026, 12, 18, 9),
          deleted: true,
        );
        await seedMember(db, groupId: 'g-deleted', userId: 'user-1');
        await seedPendingGroup(db, groupId: 'g-eur');

        final container = createGroupsContainer(
          db: db,
          catalog: catalog,
          clock: clock,
        );
        addTearDown(container.dispose);
        final sub = container.listen(groupsListProvider, (_, _) {});
        addTearDown(sub.close);

        final data = await container.read(groupsListProvider.future);

        expect(data.dateKicker, 'Sat · 19 Dec');
        expect(data.isEmpty, isFalse);
        expect(data.owedToYouCount, 1);
        expect(data.youOweCount, 2);
        expect(data.allSquareCount, 1);

        expect(data.openGroups.map((group) => group.id).toList(), <String>[
          'g-empty',
          'g-eur',
          'g-gbp',
          'g-jpy',
        ]);
        expect(data.settledGroups.map((group) => group.id).toList(), <String>[
          'g-inr',
        ]);

        final lisbon = data.openGroups.firstWhere((g) => g.id == 'g-eur');
        expect(lisbon.netMinor, 3000);
        expect(lisbon.balanceFormatted, '€30.00');
        expect(lisbon.settled, isFalse);
        expect(lisbon.memberCount, 3);
        expect(lisbon.dateLabel, 'Today');
        expect(
          lisbon.latestActivityLine,
          'You paid €45.00 for Dinner at Time Out Market',
        );
        expect(lisbon.pending, isTrue);

        final flat = data.openGroups.firstWhere((g) => g.id == 'g-gbp');
        expect(flat.netMinor, -2410);
        expect(flat.balanceFormatted, '£24.10');
        expect(
          flat.latestActivityLine,
          'Priya paid £72.30 for Electricity · December',
        );
        expect(flat.dateLabel, '14 Dec');
        expect(flat.pending, isFalse);

        final tokyo = data.openGroups.firstWhere((g) => g.id == 'g-jpy');
        expect(tokyo.netMinor, -18000);
        expect(tokyo.balanceFormatted, '¥18,000');
        expect(
          tokyo.latestActivityLine,
          'Kenji paid ¥36,000 for Ryokan deposit',
        );

        final empty = data.openGroups.firstWhere((g) => g.id == 'g-empty');
        expect(empty.netMinor, 0);
        expect(empty.hasRows, isFalse);
        expect(empty.settled, isFalse);
        expect(empty.balanceFormatted, '€0.00');
        expect(empty.dateLabel, 'new');
        expect(
          empty.latestActivityLine,
          'No expenses yet · invite people to start',
        );
        expect(empty.memberCount, 1);

        final goa = data.settledGroups.single;
        expect(goa.netMinor, 0);
        expect(goa.hasRows, isTrue);
        expect(goa.settled, isTrue);
        expect(goa.latestActivityLine, 'Meera paid you ₹1,500.00');
        expect(goa.dateLabel, '21 Nov');
        expect(goa.balanceFormatted, '₹0.00');

        expect(<String>[
          ...data.openGroups.map((g) => g.currencyCode),
          ...data.settledGroups.map((g) => g.currencyCode),
        ], containsAll(<String>['EUR', 'GBP', 'JPY', 'INR']));
        expect(data.openGroups.any((g) => g.id == 'g-left'), isFalse);
        expect(data.openGroups.any((g) => g.id == 'g-deleted'), isFalse);
      },
    );

    test('mutation methods write local rows and outbox', () async {
      final db = openGroupsTestDb();
      final clock = testGroupsClock();
      final sync = TestSyncController(const SyncState());
      final container = createGroupsContainer(
        db: db,
        catalog: catalog,
        clock: clock,
        syncController: sync,
      );
      addTearDown(container.dispose);
      final repository = container.read(groupsRepositoryProvider);

      for (final id in <String>['g-upd', 'g-del', 'g-members', 'g-leave']) {
        await seedGroup(db, id: id, name: 'Group $id');
        await seedMember(db, groupId: id, userId: 'user-1', role: 'owner');
      }

      await repository.updateGroup(
        'g-upd',
        const UpdateGroupRequest(
          name: 'Renamed',
          currency: 'GBP',
          icon: 'plane',
          color: 3,
          simplifyDebts: false,
          baseVersion: 1,
        ),
      );
      final updated = await db.groupsDao.getGroup('g-upd');
      expect(updated!.name, 'Renamed');
      expect(updated.currency, 'GBP');
      expect(updated.icon, 'plane');
      expect(updated.color, 3);
      expect(updated.simplifyDebts, isFalse);
      final updateOutbox = await db.outboxDao.get(
        OutboxScopeKeys.group('g-upd'),
      );
      expect(updateOutbox!.op, 'update');
      expect(updateOutbox.baseVersion, 1);

      await repository.deleteGroup('g-del', 1);
      final deletedRows = await db.select(db.groups).get();
      final deleted = deletedRows.firstWhere((row) => row.id == 'g-del');
      expect(deleted.deleted, isTrue);
      final deleteOutbox = await db.outboxDao.get(
        OutboxScopeKeys.group('g-del'),
      );
      expect(deleteOutbox!.op, 'delete');

      await repository.addMember('g-members', 'bob');
      final added = await db.groupMembersDao.getMember('g-members', 'bob');
      expect(added, isNotNull);
      expect(added!.role, 'member');
      expect(added.leftAt, isNull);

      await repository.setMuted('g-members', true);
      final muted = await db.groupMembersDao.getMember('g-members', 'user-1');
      expect(muted!.muted, isTrue);

      await repository.removeMember('g-members', 'bob');
      final removed = await db.groupMembersDao.getMember('g-members', 'bob');
      expect(removed!.leftAt, isNotNull);

      await repository.leaveGroup('g-leave');
      final left = await db.groupMembersDao.getMember('g-leave', 'user-1');
      expect(left!.leftAt, isNotNull);
      final outbox = await db.outboxDao.getAll();
      expect(
        outbox.map((row) => row.scopeKey),
        containsAll(<String>[
          OutboxScopeKeys.groupMemberAdd('g-members', 'bob'),
          OutboxScopeKeys.groupMemberMute('g-members', 'user-1'),
          OutboxScopeKeys.groupMemberRemove('g-members', 'bob'),
          OutboxScopeKeys.groupMemberRemove('g-leave', 'user-1'),
        ]),
      );

      await repository.rememberCurrency('JPY');
      expect(await db.localMetaDao.get(LocalMetaKeys.lastGroupCurrency), 'JPY');
    });

    test(
      'autoDispose group providers tolerate disposal while catalog loads',
      () async {
        final errors = <Object>[];
        await runZonedGuarded(
          () async {
            final db = openGroupsTestDb();
            final catalogCompleter = Completer<CurrencyCatalog>();
            final container = ProviderContainer(
              overrides: [
                appDatabaseProvider.overrideWithValue(db),
                syncUserIdProvider.overrideWith((ref) => 'user-1'),
                syncClockProvider.overrideWithValue(testGroupsClock()),
                syncControllerProvider.overrideWith(
                  () => TestSyncController(const SyncState()),
                ),
                currencyCatalogProvider.overrideWith(
                  (ref) => catalogCompleter.future,
                ),
              ],
            );
            final listSub = container.listen(groupsListProvider, (_, _) {});
            final defaultSub = container.listen(
              newGroupDefaultCurrencyProvider,
              (_, _) {},
            );
            await Future<void>.delayed(Duration.zero);
            listSub.close();
            defaultSub.close();
            container.dispose();
            catalogCompleter.complete(catalog);
            await Future<void>.delayed(Duration.zero);
            await Future<void>.delayed(Duration.zero);
          },
          (error, stack) {
            errors.add(error);
          },
        );
        expect(errors, isEmpty);
      },
    );

    test(
      'default currency resolves local meta, latest group, then USD',
      () async {
        final clock = testGroupsClock();
        final db = openGroupsTestDb();
        var container = createGroupsContainer(
          db: db,
          catalog: catalog,
          clock: clock,
        );
        addTearDown(() => container.dispose());

        expect(
          await container.read(newGroupDefaultCurrencyProvider.future),
          'USD',
        );

        await seedGroup(
          db,
          id: 'g-old',
          name: 'Old',
          updatedAt: DateTime.utc(2026, 11),
        );
        await seedGroup(
          db,
          id: 'g-new',
          name: 'New',
          currency: 'GBP',
          updatedAt: DateTime.utc(2026, 12),
        );
        container.dispose();
        container = createGroupsContainer(
          db: db,
          catalog: catalog,
          clock: clock,
        );
        addTearDown(() => container.dispose());
        expect(
          await container.read(newGroupDefaultCurrencyProvider.future),
          'GBP',
        );

        await db.localMetaDao.set(LocalMetaKeys.lastGroupCurrency, 'JPY');
        container.dispose();
        container = createGroupsContainer(
          db: db,
          catalog: catalog,
          clock: clock,
        );
        addTearDown(() => container.dispose());
        expect(
          await container.read(newGroupDefaultCurrencyProvider.future),
          'JPY',
        );
      },
    );
  });

  group('GroupsScreen', () {
    testWidgets('renders header, counts, hint, sections, rows and footer', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedHomeFixture(db);
      await seedGroup(
        db,
        id: 'g-empty',
        name: 'Porto Spring',
        updatedAt: DateTime.utc(2026, 12, 19, 11),
      );
      await seedMember(db, groupId: 'g-empty', userId: 'user-1', role: 'owner');

      await pumpGroupsScreen(tester, db: db, catalog: catalog);

      expect(find.byType(GroupsScreen), findsOneWidget);
      expect(find.text('SAT · 19 DEC'), findsOneWidget);
      expect(find.text('Groups'), findsOneWidget);
      expect(find.text('SYNCED'), findsOneWidget);
      expect(find.byKey(const Key('groups-sync-pill')), findsOneWidget);
      expect(find.byKey(const Key('groups-new-group')), findsOneWidget);

      expect(find.text('OWED TO YOU'), findsWidgets);
      expect(find.text('YOU OWE'), findsWidgets);
      expect(find.text('ALL SQUARE'), findsWidgets);
      expect(find.text('01'), findsNWidgets(2));
      expect(find.text('02'), findsOneWidget);
      expect(find.text('GROUPS'), findsWidgets);
      expect(find.text('GROUP'), findsWidgets);
      expect(
        find.text(
          'Each balance stays in its group’s own currency. Nothing is '
          'added up across currencies or converted.',
        ),
        findsOneWidget,
      );

      expect(find.text('OPEN · 04'), findsOneWidget);
      expect(find.text('LATEST FIRST'), findsOneWidget);
      expect(find.text('SETTLED · 01'), findsOneWidget);
      expect(find.text('HISTORY KEPT'), findsOneWidget);

      expect(find.text('Lisbon Weekend'), findsOneWidget);
      expect(
        find.text('You paid €45.00 for Dinner at Time Out Market'),
        findsOneWidget,
      );
      expect(find.text('EUR · 3 MEMBERS · TODAY'), findsOneWidget);
      expect(find.text('€30.00'), findsOneWidget);
      expect(find.text('OWED TO YOU'), findsWidgets);

      expect(find.text('Flat 12B'), findsOneWidget);
      expect(find.text('£24.10'), findsOneWidget);
      expect(find.text('YOU OWE'), findsWidgets);

      expect(find.text('Tokyo 2027'), findsOneWidget);
      expect(find.text('¥18,000'), findsOneWidget);

      expect(find.text('Goa · Nov 2026'), findsOneWidget);
      expect(find.text('Settled'), findsOneWidget);
      expect(find.text('ALL SQUARE'), findsWidgets);
      expect(find.text('Meera paid you ₹1,500.00'), findsOneWidget);

      expect(find.text('Porto Spring'), findsOneWidget);
      expect(find.text('—'), findsOneWidget);
      expect(find.text('EMPTY'), findsOneWidget);
      expect(
        find.text('No expenses yet · invite people to start'),
        findsOneWidget,
      );

      expect(find.text('EVERY CENT ACCOUNTED FOR'), findsOneWidget);
      expect(find.text('LOCAL-FIRST'), findsOneWidget);

      expect(find.byType(FloatingActionButton), findsNothing);
      expect(find.textContaining('Leave group'), findsNothing);
      expect(find.textContaining('Delete group'), findsNothing);
    });

    testWidgets('never combines money across group currencies', (tester) async {
      final db = openGroupsTestDb();
      await seedHomeFixture(db);
      await pumpGroupsScreen(tester, db: db, catalog: catalog);
      final texts = tester
          .widgetList<Text>(find.byType(Text))
          .map((text) => text.data ?? text.textSpan?.toPlainText() ?? '')
          .toList();
      expect(texts, contains('€30.00'));
      expect(texts, contains('¥18,000'));
      expect(texts, contains('£24.10'));
      for (final value in texts) {
        final hasEuro = value.contains('€');
        final hasYen = value.contains('¥');
        final hasPound = value.contains('£');
        final moneyKinds = [hasEuro, hasYen, hasPound].where((v) => v).length;
        expect(moneyKinds, lessThan(2), reason: 'combined currencies: $value');
      }
    });

    testWidgets('empty home shows CTA and opens the New group sheet', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await pumpGroupsScreen(tester, db: db, catalog: catalog);

      expect(find.text('SAT · 19 DEC'), findsOneWidget);
      expect(find.text('Groups'), findsOneWidget);
      expect(find.text('NO GROUPS YET'), findsOneWidget);
      expect(
        find.text(
          'Create a group for a trip, a flat or a dinner. Every group keeps '
          'its own currency and its own ledger — nothing is added up across '
          'currencies.',
        ),
        findsOneWidget,
      );
      expect(find.text('OWED TO YOU'), findsNothing);
      expect(find.text('OPEN ·'), findsNothing);
      expect(find.text('EVERY CENT ACCOUNTED FOR'), findsOneWidget);
      expect(find.text('NEW GROUP'), findsOneWidget);
      expect(find.byKey(const Key('groups-empty-cta')), findsOneWidget);

      await tester.tap(find.byKey(const Key('groups-empty-cta')));
      await tester.pumpAndSettle();
      expect(find.byType(NewGroupSheet), findsOneWidget);
      expect(find.text('New group'), findsOneWidget);
      expect(find.text('Create group'.toUpperCase()), findsOneWidget);
    });

    testWidgets('offline shows pill and strip and pill tap requests sync', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedHomeFixture(db);
      final sync = TestSyncController(
        const SyncState(status: SyncStatus.offline(), pendingCount: 2),
      );
      await pumpGroupsScreen(
        tester,
        db: db,
        catalog: catalog,
        syncController: sync,
      );

      expect(find.text('OFFLINE'), findsOneWidget);
      expect(
        find.text('OFFLINE — CHANGES ARE SAVED ON THIS DEVICE'),
        findsOneWidget,
      );
      expect(find.textContaining('COULD NOT REACH THE SERVER'), findsNothing);
      expect(find.bySemanticsLabel('Offline, Sync now'), findsOneWidget);

      await tester.tap(find.byKey(const Key('groups-sync-pill')));
      await tester.pump();
      expect(sync.calls.where((call) => call == 'syncNow'), hasLength(1));
    });

    testWidgets('retrying shows retrying pill and retry strip', (tester) async {
      final db = openGroupsTestDb();
      await seedHomeFixture(db);
      await pumpGroupsScreen(
        tester,
        db: db,
        catalog: catalog,
        syncState: const SyncState(status: SyncStatus.retrying('boom')),
        reducedMotion: true,
      );

      expect(find.text('RETRYING'), findsOneWidget);
      expect(
        find.text('COULD NOT REACH THE SERVER — RETRYING IN THE BACKGROUND.'),
        findsOneWidget,
      );
    });

    testWidgets('pending pill and pending outbox row marker render', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedHomeFixture(db);
      await seedPendingGroup(db, groupId: 'g-eur');
      await pumpGroupsScreen(
        tester,
        db: db,
        catalog: catalog,
        syncState: const SyncState(pendingCount: 1),
      );

      expect(find.text('1 PENDING'), findsOneWidget);
      expect(find.bySemanticsLabel('1 pending, Sync now'), findsOneWidget);
      expect(find.text('Syncing · '), findsOneWidget);
      final pendingFlash = tester.widget<FlashOnChange>(
        find.descendant(
          of: find.byKey(const ValueKey<String>('group-row-g-eur')),
          matching: find.byType(FlashOnChange),
        ),
      );
      expect(pendingFlash.highlight, isTrue);
    });

    testWidgets('newly inserted group row mounts with flash highlight', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedProfile(db, id: 'user-1', displayName: 'Alice');
      await seedGroup(
        db,
        id: 'g-old',
        name: 'Old Group',
        updatedAt: DateTime.utc(2026, 12, 19, 8),
      );
      await seedMember(db, groupId: 'g-old', userId: 'user-1', role: 'owner');
      await pumpGroupsScreen(tester, db: db, catalog: catalog);

      final oldFlash = tester.widget<FlashOnChange>(
        find.descendant(
          of: find.byKey(const ValueKey<String>('group-row-g-old')),
          matching: find.byType(FlashOnChange),
        ),
      );
      expect(oldFlash.highlight, isFalse);

      await seedGroup(
        db,
        id: 'g-new',
        name: 'New Group',
        updatedAt: DateTime.utc(2026, 12, 19, 9),
      );
      await seedMember(db, groupId: 'g-new', userId: 'user-1', role: 'owner');
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey<String>('group-row-g-new')),
        findsOneWidget,
      );
      final newFlash = tester.widget<FlashOnChange>(
        find.descendant(
          of: find.byKey(const ValueKey<String>('group-row-g-new')),
          matching: find.byType(FlashOnChange),
        ),
      );
      expect(newFlash.highlight, isTrue);
    });

    testWidgets('row tap navigates to the group detail route', (tester) async {
      final db = openGroupsTestDb();
      await seedHomeFixture(db);
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedIn('user-1'),
        bootState: const BootState.readyAuthenticated(testAuthUser),
        database: db,
      );

      expect(harness.path, '/groups');
      await tester.ensureVisible(find.text('Lisbon Weekend'));
      await tester.tap(find.text('Lisbon Weekend'));
      await tester.pumpAndSettle();
      expect(harness.path, '/groups/g-eur');
      expect(find.byKey(const Key('group-detail-screen')), findsOneWidget);
    });
  });

  group('Groups home goldens', () {
    GroupsList contentList({bool pending = false}) {
      final eur = catalog.lookup('EUR')!;
      final gbp = catalog.lookup('GBP')!;
      final jpy = catalog.lookup('JPY')!;
      final inr = catalog.lookup('INR')!;
      return GroupsList(
        dateKicker: 'Sat · 19 Dec',
        owedToYouCount: 1,
        youOweCount: 2,
        allSquareCount: 1,
        openGroups: <GroupRowData>[
          GroupRowData(
            id: 'g-eur',
            name: 'Lisbon Weekend',
            currencyCode: 'EUR',
            currency: eur,
            icon: 'plane',
            color: 0,
            netMinor: 3000,
            balanceFormatted: '€30.00',
            hasRows: true,
            settled: false,
            memberCount: 3,
            latestActivityLine: 'You paid €45.00 for Dinner at Time Out Market',
            dateLabel: 'Today',
            metaLine: 'EUR · 3 members · Today',
            lastActivityDate: '2026-12-19',
            pending: pending,
            updatedAt: DateTime.utc(2026, 12, 19, 8),
          ),
          GroupRowData(
            id: 'g-gbp',
            name: 'Flat 12B',
            currencyCode: 'GBP',
            currency: gbp,
            icon: 'home',
            color: 2,
            netMinor: -2410,
            balanceFormatted: '£24.10',
            hasRows: true,
            settled: false,
            memberCount: 3,
            latestActivityLine: 'Priya paid £72.30 for Electricity · December',
            dateLabel: '14 Dec',
            metaLine: 'GBP · 3 members · 14 Dec',
            lastActivityDate: '2026-12-14',
            pending: false,
            updatedAt: DateTime.utc(2026, 12, 15, 8),
          ),
          GroupRowData(
            id: 'g-jpy',
            name: 'Tokyo 2027',
            currencyCode: 'JPY',
            currency: jpy,
            icon: 'mountain',
            color: 1,
            netMinor: -18000,
            balanceFormatted: '¥18,000',
            hasRows: true,
            settled: false,
            memberCount: 2,
            latestActivityLine: 'Kenji paid ¥36,000 for Ryokan deposit',
            dateLabel: '28 Nov',
            metaLine: 'JPY · 2 members · 28 Nov',
            lastActivityDate: '2026-11-28',
            pending: false,
            updatedAt: DateTime.utc(2026, 12),
          ),
        ],
        settledGroups: <GroupRowData>[
          GroupRowData(
            id: 'g-inr',
            name: 'Goa · Nov 2026',
            currencyCode: 'INR',
            currency: inr,
            icon: '',
            color: 3,
            netMinor: 0,
            balanceFormatted: '₹0.00',
            hasRows: true,
            settled: true,
            memberCount: 4,
            latestActivityLine: 'Meera paid you ₹1,500.00',
            dateLabel: '21 Nov',
            metaLine: 'INR · 4 members · 21 Nov',
            lastActivityDate: '2026-11-21',
            pending: false,
            updatedAt: DateTime.utc(2026, 11, 22, 8),
          ),
        ],
      );
    }

    const emptyList = GroupsList(
      dateKicker: 'Sat · 19 Dec',
      owedToYouCount: 0,
      youOweCount: 0,
      allSquareCount: 0,
      openGroups: <GroupRowData>[],
      settledGroups: <GroupRowData>[],
    );

    Widget host(GroupsList data, {SyncState syncState = const SyncState()}) {
      return ProviderScope(
        overrides: [
          groupsListProvider.overrideWithValue(
            AsyncValue<GroupsList>.data(data),
          ),
          syncControllerProvider.overrideWith(
            () => TestSyncController(syncState),
          ),
          groupsClockProvider.overrideWithValue(testGroupsClock()),
        ],
        child: const GroupsScreen(),
      );
    }

    goldenTest(
      'groups_home_content',
      (context) => host(contentList()),
      platforms: const <TargetPlatform>[
        TargetPlatform.iOS,
        TargetPlatform.android,
      ],
      reducedMotion: true,
      phases: const <double>[0],
    );

    goldenTest(
      'groups_home_empty',
      (context) => host(emptyList),
      platforms: const <TargetPlatform>[
        TargetPlatform.iOS,
        TargetPlatform.android,
      ],
      reducedMotion: true,
      phases: const <double>[0],
    );

    goldenTest(
      'groups_home_offline',
      (context) => host(
        contentList(),
        syncState: const SyncState(status: SyncStatus.offline()),
      ),
      platforms: const <TargetPlatform>[
        TargetPlatform.iOS,
        TargetPlatform.android,
      ],
      reducedMotion: true,
      phases: const <double>[0],
    );

    goldenTest(
      'groups_home_retrying',
      (context) => host(
        contentList(),
        syncState: const SyncState(status: SyncStatus.retrying('boom')),
      ),
      platforms: const <TargetPlatform>[
        TargetPlatform.iOS,
        TargetPlatform.android,
      ],
      reducedMotion: true,
      phases: const <double>[0],
    );

    goldenTest(
      'groups_home_pending',
      (context) => host(
        contentList(pending: true),
        syncState: const SyncState(pendingCount: 1),
      ),
      platforms: const <TargetPlatform>[
        TargetPlatform.iOS,
        TargetPlatform.android,
      ],
      reducedMotion: true,
      phases: const <double>[0],
    );

    goldenTest(
      'groups_home_content_scale200',
      (context) => host(contentList()),
      platforms: const <TargetPlatform>[
        TargetPlatform.iOS,
        TargetPlatform.android,
      ],
      textScale: 2,
      reducedMotion: true,
      phases: const <double>[0],
    );
  });
}
