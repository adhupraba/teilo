import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/api/api.dart' show ApiClient;
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/ledger/balance_calculator.dart';
import 'package:teilo/core/ledger/debt_simplifier.dart';
import 'package:teilo/core/ledger/group_ledger.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/sync/outbox.dart';
import 'package:teilo/core/sync/sync_controller.dart';
import 'package:teilo/core/sync/sync_state.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/motion/flash.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/groups/data/group_detail_repository.dart';
import 'package:teilo/features/groups/data/groups_repository.dart';
import 'package:teilo/features/groups/data/invites_repository.dart';
import 'package:teilo/features/groups/presentation/share_invite_sheet.dart';
import 'package:teilo/features/settle/data/settle_repository.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

import '../../app/router_test_helpers.dart';
import '../../support/fake_clock.dart';
import '../../support/pump.dart';
import '../groups/groups_test_helpers.dart';

export '../groups/groups_test_helpers.dart'
    show
        TestSnapshotRefresher,
        TestSyncController,
        createGroupDetailContainer,
        groupDetailOverrides,
        openGroupsTestDb,
        pumpGroupDetailScreen,
        seedEmptyGroupFixture,
        seedExpense,
        seedGroup,
        seedGroupDetailFixture,
        seedLeftGroupFixture,
        seedMember,
        seedPendingGroup,
        seedProfile,
        seedSettlement,
        testGroupsClock;

/// Seed profiles, a two-member Alice/Bob group and one equal expense.
Future<void> seedPairGroupFixture(
  AppDatabase db, {
  String groupId = 'g-pair',
  String name = 'Flat Pair',
  String currency = 'EUR',
}) async {
  await seedProfile(db, id: 'user-1', displayName: 'Alice');
  await seedProfile(db, id: 'bob', displayName: 'Bob');
  await seedGroup(db, id: groupId, name: name, currency: currency);
  await seedMember(db, groupId: groupId, userId: 'user-1', role: 'owner');
  await seedMember(db, groupId: groupId, userId: 'bob');
  await seedExpense(
    db,
    id: 'e-rent',
    groupId: groupId,
    description: 'Rent',
    amountMinor: 1000,
    currency: currency,
    payers: const <String, int>{'user-1': 1000},
    splits: const <String, int>{'user-1': 500, 'bob': 500},
  );
}

/// Seed a three-member group whose plan is already square.
Future<void> seedSquareGroupFixture(
  AppDatabase db, {
  String groupId = 'g-square',
  String name = 'Square Flat',
}) async {
  await seedProfile(db, id: 'user-1', displayName: 'Alice');
  await seedProfile(db, id: 'bob', displayName: 'Bob');
  await seedGroup(db, id: groupId, name: name);
  await seedMember(db, groupId: groupId, userId: 'user-1', role: 'owner');
  await seedMember(db, groupId: groupId, userId: 'bob');
  await seedExpense(
    db,
    id: 'e-square-food',
    groupId: groupId,
    description: 'Lunch',
    amountMinor: 1000,
    payers: const <String, int>{'user-1': 1000},
    splits: const <String, int>{'user-1': 500, 'bob': 500},
  );
  await seedSettlement(
    db,
    id: 's-square',
    groupId: groupId,
    fromUserId: 'bob',
    toUserId: 'user-1',
    amountMinor: 500,
  );
}

/// Queues a pending settlement outbox row.
Future<void> seedPendingSettlementRow(
  AppDatabase db, {
  required String groupId,
  required String settlementId,
  String op = OutboxOps.create,
}) {
  return db.outboxDao.upsert(
    scopeKey: OutboxScopeKeys.settlement(groupId, settlementId),
    entityType: OutboxEntityTypes.settlement,
    entityId: settlementId,
    groupId: groupId,
    op: op,
    payload: '{}',
  );
}

/// Pumps the router at [location] with reduced motion for deterministic tests.
Future<RouterHarness> pumpAtLocation(
  WidgetTester tester, {
  required AppDatabase db,
  String location = '/groups/g-eur/settle',
  bool reducedMotion = true,
  double textScale = 1,
  bool settleAfterGo = true,
  List<Override> extraOverrides = const <Override>[],
  SyncState syncState = const SyncState(),
}) async {
  final harness = await pumpTeiloRouter(
    tester,
    authState: const AuthState.signedIn('user-1'),
    bootState: const BootState.readyAuthenticated(testAuthUser),
    database: db,
    reducedMotion: reducedMotion,
    textScale: textScale,
    syncState: syncState,
    extraOverrides: extraOverrides,
  );
  harness.router.go(location);
  if (settleAfterGo) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
  return harness;
}

/// Pumps a launcher button that opens a dialog sheet when tapped.
Future<void> pumpDialogLauncher(
  WidgetTester tester, {
  required AppDatabase db,
  required CurrencyCatalog catalog,
  required Future<void> Function(BuildContext context) onOpen,
  FakeClock? clock,
  bool reducedMotion = true,
  double textScale = 1,
  ApiClient? apiClient,
  InvitesRepository? invitesRepository,
  ClipboardWriter? clipboardWriter,
  ShareLinkSharer? shareLinkSharer,
}) async {
  final container = ProviderContainer(
    overrides: groupDetailOverrides(
      db: db,
      catalog: catalog,
      clock: clock ?? testGroupsClock(),
      apiClient: apiClient,
      invitesRepository: invitesRepository,
      clipboardWriter: clipboardWriter,
      shareLinkSharer: shareLinkSharer,
    ),
  );
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.idle();
    container.dispose();
    await tester.idle();
    await tester.pump(const Duration(milliseconds: 1));
    await tester.idle();
  });
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: TeiloTestHost(
        reducedMotion: reducedMotion,
        textScale: textScale,
        child: Builder(
          builder: (context) {
            return Scaffold(
              backgroundColor: TeiloColors.graphite,
              body: Center(
                child: TeiloKey(
                  'Open',
                  key: const Key('open-sheet'),
                  onTap: () {
                    unawaited(onOpen(context));
                  },
                ),
              ),
            );
          },
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('open-sheet')));
  await tester.pumpAndSettle();
}

/// Builds a profile data row for golden fixtures.
Profile goldenProfile({
  required String id,
  required String displayName,
  required int color,
}) {
  return Profile(
    id: id,
    email: '',
    displayName: displayName,
    avatarColor: color,
    locale: 'en',
    notificationPrefs: '{}',
    serverVersion: 1,
    updatedAt: DateTime.utc(2026, 12, 19),
    deleted: false,
  );
}

/// Builds the Lisbon group detail read model used by goldens.
GroupDetailData goldenLisbonDetail(
  CurrencyCatalog catalog, {
  bool left = false,
}) {
  final group = Group(
    id: 'g-eur',
    name: 'Lisbon Weekend',
    currency: 'EUR',
    icon: 'plane',
    color: 0,
    simplifyDebts: true,
    createdBy: 'user-1',
    serverVersion: 1,
    updatedAt: DateTime.utc(2026, 12, 19, 8),
    deleted: false,
  );
  final owner = GroupMember(
    groupId: 'g-eur',
    userId: 'user-1',
    role: left ? 'member' : 'owner',
    muted: false,
    joinedAt: DateTime.utc(2026, 12),
    leftAt: left ? DateTime.utc(2026, 12, 10) : null,
    serverVersion: 1,
    updatedAt: DateTime.utc(2026, 12),
  );
  final bob = GroupMember(
    groupId: 'g-eur',
    userId: 'bob',
    role: 'member',
    muted: false,
    joinedAt: DateTime.utc(2026, 12),
    serverVersion: 1,
    updatedAt: DateTime.utc(2026, 12),
  );
  final meera = GroupMember(
    groupId: 'g-eur',
    userId: 'meera',
    role: 'member',
    muted: false,
    joinedAt: DateTime.utc(2026, 12),
    serverVersion: 1,
    updatedAt: DateTime.utc(2026, 12),
  );
  final profiles = <String, Profile>{
    'user-1': goldenProfile(id: 'user-1', displayName: 'Alice', color: 0),
    'bob': goldenProfile(id: 'bob', displayName: 'Bob', color: 1),
    'meera': goldenProfile(id: 'meera', displayName: 'Meera', color: 2),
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
    currency: catalog.lookup('EUR')!,
    ledger: ledger,
    netMinor: 2070,
    peopleWhoOweYou: 2,
    hasRows: true,
    currentUserId: 'user-1',
  );
}

/// Builds the Lisbon balances read model used by goldens.
BalancesData goldenLisbonBalances(
  CurrencyCatalog catalog, {
  bool simplify = true,
  bool allSquare = false,
}) {
  final detail = goldenLisbonDetail(catalog);
  const simplified = <Transfer>[
    Transfer(from: 'meera', to: 'user-1', amountMinor: 2070),
    Transfer(from: 'meera', to: 'bob', amountMinor: 1860),
  ];
  const direct = <Transfer>[
    Transfer(from: 'bob', to: 'user-1', amountMinor: 570),
    Transfer(from: 'meera', to: 'bob', amountMinor: 2430),
    Transfer(from: 'meera', to: 'user-1', amountMinor: 1500),
  ];
  return BalancesData(
    group: detail.group,
    currency: detail.currency,
    currentUserId: 'user-1',
    memberIds: const <String>['user-1', 'bob', 'meera'],
    profiles: detail.profiles,
    left: false,
    simplify: simplify,
    netRows: allSquare
        ? const <BalanceNetRow>[
            BalanceNetRow(userId: 'user-1', paidMinor: 7500, netMinor: 0),
            BalanceNetRow(userId: 'bob', paidMinor: 7290, netMinor: 0),
            BalanceNetRow(userId: 'meera', paidMinor: 0, netMinor: 0),
          ]
        : const <BalanceNetRow>[
            BalanceNetRow(userId: 'user-1', paidMinor: 7500, netMinor: 2070),
            BalanceNetRow(userId: 'bob', paidMinor: 7290, netMinor: 1860),
            BalanceNetRow(userId: 'meera', paidMinor: 0, netMinor: -3930),
          ],
    spentByYouMinor: 7500,
    totalSpentMinor: 14790,
    expenseCount: 4,
    simplifiedPlan: allSquare ? const <Transfer>[] : simplified,
    directPlan: allSquare ? const <Transfer>[] : direct,
    plan: allSquare ? const <Transfer>[] : (simplify ? simplified : direct),
  );
}

/// Builds golden payment rows for Lisbon.
List<PaymentRowData> goldenLisbonPayments({bool pending = false}) {
  return <PaymentRowData>[
    PaymentRowData(
      settlement: Settlement(
        id: 's-pay-1',
        groupId: 'g-eur',
        fromUserId: 'bob',
        toUserId: 'user-1',
        amountMinor: 1500,
        currency: 'EUR',
        settlementDate: '2026-12-19',
        note: 'Cash',
        createdBy: 'bob',
        serverVersion: 1,
        updatedAt: DateTime.utc(2026, 12, 19, 10),
        deleted: false,
      ),
      pending: pending,
    ),
    PaymentRowData(
      settlement: Settlement(
        id: 's-pay-2',
        groupId: 'g-eur',
        fromUserId: 'user-1',
        toUserId: 'meera',
        amountMinor: 2570,
        currency: 'EUR',
        settlementDate: '2026-12-18',
        createdBy: 'user-1',
        serverVersion: 1,
        updatedAt: DateTime.utc(2026, 12, 18, 10),
        deleted: false,
      ),
      pending: false,
    ),
  ];
}

/// Builds a goldens host wrapping [child] with provider overrides.
Widget goldenSettleHost({
  required Widget child,
  required CurrencyCatalog catalog,
  GroupDetailData? detail,
  BalancesData? balances,
  List<PaymentRowData>? payments,
  String groupId = 'g-eur',
  List<Override> extraOverrides = const <Override>[],
}) {
  final resolvedDetail = detail ?? goldenLisbonDetail(catalog);
  return ProviderScope(
    overrides: <Override>[
      groupDetailProvider.overrideWithBuild(
        (ref, notifier) => GroupDetailState(data: resolvedDetail),
      ),
      if (balances != null)
        balancesProvider(groupId)
            .overrideWithValue(AsyncValue<BalancesData?>.data(balances)),
      paymentsProvider(groupId).overrideWithValue(
        AsyncValue<List<PaymentRowData>>.data(
          payments ?? const <PaymentRowData>[],
        ),
      ),
      syncControllerProvider.overrideWith(
        () => TestSyncController(const SyncState()),
      ),
      groupsClockProvider.overrideWithValue(testGroupsClock()),
      ...extraOverrides,
    ],
    child: child,
  );
}

/// Pumps short frames until any [FlashOnChange] widget is highlighted.
Future<bool> pumpUntilWidgetFlash(
  WidgetTester tester, {
  int maxFrames = 100,
}) async {
  for (var frame = 0; frame < maxFrames; frame++) {
    await tester.pump(const Duration(milliseconds: 5));
    final highlighted = find.byWidgetPredicate(
      (widget) => widget is FlashOnChange && widget.highlight,
    );
    if (highlighted.evaluate().isNotEmpty) {
      return true;
    }
  }
  return false;
}

/// Localization for golden/direct widgets wanting English strings in tests.
AppLocalizations get goldenL10n => lookupAppLocalizations(const Locale('en'));
