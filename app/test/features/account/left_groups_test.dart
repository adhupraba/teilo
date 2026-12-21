import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/api/api.dart' as api;
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/ledger/balance_calculator.dart'
    show ExpenseLedgerRow, SettlementRow;
import 'package:teilo/core/ledger/group_ledger.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/sync/sync_controller.dart';
import 'package:teilo/core/sync/sync_state.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/features/account/data/account_repository.dart';
import 'package:teilo/features/account/presentation/left_groups_screen.dart';
import 'package:teilo/features/groups/data/group_detail_repository.dart';
import 'package:teilo/features/groups/data/groups_repository.dart'
    show groupsClockProvider;
import 'package:teilo/features/groups/presentation/group_detail_screen.dart';

import '../../app/router_test_helpers.dart';
import '../../support/golden.dart';
import '../groups/groups_test_helpers.dart';
import 'account_test_helpers.dart';

List<Override> _accountRouterExtras() {
  return <Override>[
    accountServerHostProvider.overrideWith((ref) async => 'api.teilo.app'),
  ];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CurrencyCatalog catalog;
  setUpAll(() async {
    catalog = await CurrencyCatalog.fromAsset();
  });

  group('Left groups list', () {
    testWidgets('shows empty state with lede and note when no groups left', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedAccountProfile(db);
      await seedGroup(db, id: 'g-eur', name: 'Lisbon Weekend');
      await seedMember(db, groupId: 'g-eur', userId: 'user-1', role: 'owner');

      await pumpAccountScreen(
        tester,
        const LeftGroupsScreen(),
        db: db,
        catalog: catalog,
        reducedMotion: true,
      );

      expect(find.byKey(const Key('left-groups-screen')), findsOneWidget);
      expect(find.text('ACCOUNT'), findsOneWidget);
      expect(find.text('READ-ONLY HISTORY'), findsOneWidget);
      expect(find.text('Left groups'), findsOneWidget);
      expect(
        find.text(
          'You left these groups. They no longer appear on Groups, Friends '
          'or Activity; the history already on this device stays readable.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('left-groups-empty')), findsOneWidget);
      expect(find.text('NO LEFT GROUPS'), findsOneWidget);
      expect(
        find.text('When you leave a group it appears here, read-only.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('left-group-row-g-eur')), findsNothing);
      expect(find.byKey(const Key('left-groups-note')), findsNothing);
    });

    testWidgets('lists only non-deleted left groups with activity and meta', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedAccountProfile(db);
      await seedLeftGroupFixture(db);
      await seedGroup(db, id: 'g-eur', name: 'Lisbon Weekend');
      await seedMember(db, groupId: 'g-eur', userId: 'user-1', role: 'owner');
      await seedGroup(db, id: 'g-deleted', name: 'Old Flat', deleted: true);
      await seedMember(
        db,
        groupId: 'g-deleted',
        userId: 'user-1',
        leftAt: DateTime.utc(2026, 10),
      );

      await pumpAccountScreen(
        tester,
        const LeftGroupsScreen(),
        db: db,
        catalog: catalog,
        reducedMotion: true,
      );

      expect(find.byKey(const Key('left-groups-empty')), findsNothing);
      expect(find.byKey(const Key('left-group-row-g-left')), findsOneWidget);
      expect(find.byKey(const Key('left-group-row-g-eur')), findsNothing);
      expect(find.byKey(const Key('left-group-row-g-deleted')), findsNothing);
      expect(find.text('Barcelona 2025'), findsOneWidget);
      expect(find.text('You paid Meera €21.00'), findsOneWidget);
      expect(find.text('EUR · 2 MEMBERS · 15 DEC'), findsOneWidget);
      expect(find.text('Read-only'), findsOneWidget);
      expect(find.text('LEFT'), findsOneWidget);
      expect(
        find.text(
          'A left group is read-only: no new expenses, payments, comments or '
          'invites. The server sends no further changes for it.',
        ),
        findsOneWidget,
      );
      expect(find.text('Lisbon Weekend'), findsNothing);
      expect(find.text('Old Flat'), findsNothing);
    });

    testWidgets('tapping a left group opens read-only group detail', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedAccountProfile(db);
      await seedLeftGroupFixture(db);
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedIn('user-1'),
        bootState: const BootState.readyAuthenticated(testAuthUser),
        database: db,
        reducedMotion: true,
        extraOverrides: _accountRouterExtras(),
      );
      harness.router.go('/account/left-groups');
      await tester.pumpAndSettle();
      expect(find.byType(LeftGroupsScreen), findsOneWidget);

      await tester.tap(find.byKey(const Key('left-group-row-g-left')));
      await tester.pumpAndSettle();

      expect(harness.path, '/account/left-groups/g-left');
      expect(find.byType(GroupDetailScreen), findsOneWidget);
      expect(find.text('LEFT · READ-ONLY'), findsOneWidget);
      expect(find.byKey(const Key('group-readonly-lock')), findsOneWidget);
      expect(find.byKey(const Key('group-settings')), findsNothing);
      expect(find.byKey(const Key('group-fab')), findsNothing);
      expect(
        find.text('You left this group. Its history stays on this device.'),
        findsOneWidget,
      );
    });

    testWidgets('left read-only detail disables actions and hides editing '
        'and comment composer', (tester) async {
      final db = openGroupsTestDb();
      await seedAccountProfile(db);
      await seedLeftGroupFixture(db);
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedIn('user-1'),
        bootState: const BootState.readyAuthenticated(testAuthUser),
        database: db,
        reducedMotion: true,
        extraOverrides: _accountRouterExtras(),
      );
      harness.router.go('/account/left-groups/g-left');
      await tester.pumpAndSettle();

      expect(find.text('LEFT · READ-ONLY'), findsOneWidget);
      expect(find.byKey(const Key('group-readonly-lock')), findsOneWidget);
      expect(find.byKey(const Key('group-settings')), findsNothing);
      expect(find.byKey(const Key('group-fab')), findsNothing);

      // Balances remains readable with disabled Settle up CTA.
      await tester.tap(find.text('BALANCES'));
      await tester.pumpAndSettle();
      final cta = tester.widget<TeiloCta>(
        find.byKey(const Key('balances-settle-cta')),
      );
      expect(cta.state, TeiloCtaState.disabled);
      expect(cta.label, 'Read-only');
      expect(find.byKey(const Key('balances-record-payment')), findsNothing);
      expect(find.byKey(const Key('balances-net-list')), findsOneWidget);

      // Expenses remain readable and open read-only expense detail.
      await tester.tap(find.text('EXPENSES'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tapas at El Born'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('expense-detail-screen')), findsOneWidget);
      expect(
        find.byKey(const Key('expense-detail-readonly-lock')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('expense-detail-edit')), findsNothing);
      expect(find.byKey(const Key('expense-detail-delete')), findsNothing);
      expect(find.byKey(const Key('comments-readonly-note')), findsOneWidget);
      expect(find.byKey(const Key('comment-input')), findsNothing);
      expect(find.text('Tapas at El Born'), findsWidgets);
    });

    testWidgets('left flag forces read-only mode even for an active group', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedAccountProfile(db);
      await seedGroupDetailFixture(db);
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedIn('user-1'),
        bootState: const BootState.readyAuthenticated(testAuthUser),
        database: db,
        reducedMotion: true,
        extraOverrides: _accountRouterExtras(),
      );
      harness.router.go('/account/left-groups/g-eur');
      await tester.pumpAndSettle();

      expect(find.text('LEFT · READ-ONLY'), findsOneWidget);
      expect(find.byKey(const Key('group-readonly-lock')), findsOneWidget);
      expect(find.byKey(const Key('group-settings')), findsNothing);
      expect(find.byKey(const Key('group-fab')), findsNothing);
      expect(
        find.text('You left this group. Its history stays on this device.'),
        findsOneWidget,
      );

      final dinner = find.text('Dinner at Time Out Market');
      await tester.ensureVisible(dinner);
      await tester.pumpAndSettle();
      await tester.tap(dinner);
      await tester.pumpAndSettle();

      expect(harness.path, '/groups/g-eur/expenses/e-dinner');
      expect(find.byKey(const Key('expense-detail-screen')), findsOneWidget);
      expect(
        find.byKey(const Key('expense-detail-readonly-lock')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('expense-detail-edit')), findsNothing);
      expect(find.byKey(const Key('expense-detail-delete')), findsNothing);
      expect(find.byKey(const Key('comments-readonly-note')), findsOneWidget);
      expect(find.byKey(const Key('comment-input')), findsNothing);
    });

    testWidgets('forced-left loading and error states keep read-only chrome', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedAccountProfile(db);
      final completer = Completer<void>();
      final refresher = TestSnapshotRefresher((groupId) => completer.future);
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedIn('user-1'),
        bootState: const BootState.readyAuthenticated(testAuthUser),
        database: db,
        reducedMotion: true,
        extraOverrides: <Override>[
          ..._accountRouterExtras(),
          groupSnapshotRefresherProvider.overrideWithValue(refresher),
        ],
      );
      harness.router.go('/account/left-groups/g-unknown');
      await tester.pump();
      await tester.pump();

      expect(find.byKey(const Key('group-detail-loading')), findsOneWidget);
      expect(find.text('LEFT · READ-ONLY'), findsOneWidget);
      expect(find.byKey(const Key('group-readonly-lock')), findsOneWidget);
      expect(
        find.text('You left this group. Its history stays on this device.'),
        findsOneWidget,
      );

      completer.completeError(const api.NetworkFailure());
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('group-detail-error')), findsOneWidget);
      expect(find.text('LEFT · READ-ONLY'), findsOneWidget);
      expect(find.byKey(const Key('group-readonly-lock')), findsOneWidget);
      expect(
        find.text('You left this group. Its history stays on this device.'),
        findsOneWidget,
      );
    });

    testWidgets('left group detail renders at 200% text scale', (tester) async {
      final db = openGroupsTestDb();
      await seedAccountProfile(db);
      await seedLeftGroupFixture(db);
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedIn('user-1'),
        bootState: const BootState.readyAuthenticated(testAuthUser),
        database: db,
        reducedMotion: true,
        textScale: 2,
        extraOverrides: _accountRouterExtras(),
      );
      harness.router.go('/account/left-groups/g-left');
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('group-detail-screen')), findsOneWidget);
      expect(find.text('LEFT · READ-ONLY'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders at 200% text scale without overflow', (tester) async {
      final db = openGroupsTestDb();
      await seedAccountProfile(db);
      await seedLeftGroupFixture(db);
      await pumpAccountScreen(
        tester,
        const LeftGroupsScreen(),
        db: db,
        catalog: catalog,
        textScale: 2,
        reducedMotion: true,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('Left group goldens', () {
    const platforms = <TargetPlatform>[
      TargetPlatform.iOS,
      TargetPlatform.android,
    ];

    goldenTest(
      'left_groups_content',
      (context) {
        final updatedAt = DateTime.utc(2026, 12, 15, 9);
        final row = LeftGroupRowData(
          id: 'g-left',
          name: 'Barcelona 2025',
          currencyCode: 'EUR',
          currency: catalog.lookup('EUR')!,
          icon: '',
          color: 3,
          lastActivityLine: 'You paid Meera €21.00',
          dateLabel: '15 Dec',
          metaLine: 'EUR · 2 members · 15 Dec',
          lastActivityDate: '2026-12-15',
          updatedAt: updatedAt,
          leftAt: DateTime.utc(2026, 11, 30),
        );
        return ProviderScope(
          overrides: <Override>[
            accountLeftGroupsProvider.overrideWithValue(
              AsyncValue<List<LeftGroupRowData>>.data(<LeftGroupRowData>[row]),
            ),
          ],
          child: const LeftGroupsScreen(),
        );
      },
      platforms: platforms,
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) async {
        await tester.pumpAndSettle();
      },
    );

    goldenTest(
      'left_groups_content_scale200',
      (context) {
        final updatedAt = DateTime.utc(2026, 12, 15, 9);
        final row = LeftGroupRowData(
          id: 'g-left',
          name: 'Barcelona 2025',
          currencyCode: 'EUR',
          currency: catalog.lookup('EUR')!,
          icon: '',
          color: 3,
          lastActivityLine: 'You paid Meera €21.00',
          dateLabel: '15 Dec',
          metaLine: 'EUR · 2 members · 15 Dec',
          lastActivityDate: '2026-12-15',
          updatedAt: updatedAt,
          leftAt: DateTime.utc(2026, 11, 30),
        );
        return ProviderScope(
          overrides: <Override>[
            accountLeftGroupsProvider.overrideWithValue(
              AsyncValue<List<LeftGroupRowData>>.data(<LeftGroupRowData>[row]),
            ),
          ],
          child: const LeftGroupsScreen(),
        );
      },
      platforms: platforms,
      textScale: 2,
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) async {
        await tester.pumpAndSettle();
      },
    );

    goldenTest(
      'left_groups_empty',
      (context) {
        return ProviderScope(
          overrides: <Override>[
            accountLeftGroupsProvider.overrideWithValue(
              const AsyncValue<List<LeftGroupRowData>>.data(
                <LeftGroupRowData>[],
              ),
            ),
          ],
          child: const LeftGroupsScreen(),
        );
      },
      platforms: platforms,
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) async {
        await tester.pumpAndSettle();
      },
    );

    goldenTest(
      'left_group_detail',
      (context) {
        final stamp = DateTime.utc(2026, 12, 14, 20);
        final expense = Expense(
          id: 'e-tapas',
          groupId: 'g-left',
          description: 'Tapas at El Born',
          amountMinor: 4200,
          currency: 'EUR',
          category: 'food_drink',
          expenseDate: '2026-12-14',
          splitMode: 'equal',
          createdBy: 'meera',
          serverVersion: 1,
          updatedAt: stamp,
          deleted: false,
        );
        final group = Group(
          id: 'g-left',
          name: 'Barcelona 2025',
          currency: 'EUR',
          icon: '',
          color: 3,
          simplifyDebts: true,
          createdBy: 'meera',
          serverVersion: 1,
          updatedAt: stamp,
          deleted: false,
        );
        final alice = GroupMember(
          groupId: 'g-left',
          userId: 'user-1',
          role: 'member',
          muted: false,
          joinedAt: DateTime.utc(2026),
          leftAt: DateTime.utc(2026, 11, 30),
          serverVersion: 1,
          updatedAt: DateTime.utc(2026, 11, 30),
        );
        final meera = GroupMember(
          groupId: 'g-left',
          userId: 'meera',
          role: 'owner',
          muted: false,
          joinedAt: DateTime.utc(2026),
          serverVersion: 1,
          updatedAt: stamp,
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
            updatedAt: stamp,
            deleted: false,
          ),
          'meera': Profile(
            id: 'meera',
            email: '',
            displayName: 'Meera',
            avatarColor: 1,
            locale: 'en',
            notificationPrefs: '{}',
            serverVersion: 1,
            updatedAt: stamp,
            deleted: false,
          ),
        };
        final ledger = GroupLedger(
          members: const <String>['meera', 'user-1'],
          expenses: const <ExpenseLedgerRow>[
            ExpenseLedgerRow(
              payers: <String, int>{'meera': 4200},
              splits: <String, int>{'user-1': 2100, 'meera': 2100},
            ),
          ],
          settlements: const <SettlementRow>[
            SettlementRow(from: 'user-1', to: 'meera', amountMinor: 2100),
          ],
          currentUserId: 'user-1',
        );
        final data = GroupDetailData(
          group: group,
          members: <GroupMember>[alice, meera],
          ownMembership: alice,
          profiles: profiles,
          currency: catalog.lookup('EUR')!,
          ledger: ledger,
          netMinor: 0,
          peopleWhoOweYou: 0,
          hasRows: true,
          currentUserId: 'user-1',
        );
        final rows = <GroupExpenseRowData>[
          GroupExpenseRowData(
            expense: expense,
            payers: const <String, int>{'meera': 4200},
            splits: const <String, int>{'user-1': 2100, 'meera': 2100},
            payerIds: const <String>['meera'],
            yourEffectMinor: -2100,
            pending: false,
          ),
        ];
        return ProviderScope(
          overrides: <Override>[
            groupDetailProvider.overrideWithBuild(
              (ref, notifier) => GroupDetailState(data: data),
            ),
            groupExpensesProvider('g-left').overrideWithValue(
              AsyncValue<List<GroupExpenseRowData>>.data(rows),
            ),
            syncControllerProvider.overrideWith(
              () => TestSyncController(const SyncState()),
            ),
            groupsClockProvider.overrideWithValue(testGroupsClock()),
          ],
          child: const GroupDetailScreen(groupId: 'g-left', left: true),
        );
      },
      platforms: platforms,
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) async {
        await tester.pumpAndSettle();
      },
    );
  });
}
