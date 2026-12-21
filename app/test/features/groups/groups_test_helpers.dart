import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/api/api.dart' show ApiClient, NetworkFailure;
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/database/providers.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/push/push_service.dart';
import 'package:teilo/core/sync/group_snapshot_refresher.dart';
import 'package:teilo/core/sync/outbox.dart';
import 'package:teilo/core/sync/sync_controller.dart';
import 'package:teilo/core/sync/sync_state.dart';
import 'package:teilo/core/time/clock.dart';
import 'package:teilo/features/groups/data/groups_repository.dart';
import 'package:teilo/features/groups/data/invites_repository.dart';
import 'package:teilo/features/groups/presentation/group_detail_screen.dart';
import 'package:teilo/features/groups/presentation/groups_screen.dart';
import 'package:teilo/features/groups/presentation/share_invite_sheet.dart';

import '../../core/database/database_test_utils.dart';
import '../../support/fake_clock.dart';
import '../../support/fake_push_service.dart';
import '../../support/pump.dart';

/// Deterministic clock anchored at Sat 19 Dec 2026 local noon.
FakeClock testGroupsClock() {
  return FakeClock(initialTime: DateTime(2026, 12, 19, 12));
}

/// Test double for the sync controller exposing call counters.
class TestSyncController extends SyncController {
  /// Creates a controller returning [initial].
  new(this.initial);

  /// State returned from [build].
  final SyncState initial;

  /// Recorded trigger names (`kick` and `syncNow`).
  final List<String> calls = <String>[];

  @override
  SyncState build() => initial;

  @override
  Future<void> kick() async {
    calls.add('kick');
  }

  @override
  Future<void> syncNow() async {
    calls.add('syncNow');
  }
}

/// Builds the standard provider overrides used by Groups home tests.
List<Override> groupsOverrides({
  required AppDatabase db,
  required CurrencyCatalog catalog,
  required TeiloClock clock,
  SyncState syncState = const SyncState(),
  TestSyncController? syncController,
}) {
  final push = FakePushService(initializeResult: false, enabled: false);
  addTearDown(push.dispose);
  return <Override>[
    appDatabaseProvider.overrideWithValue(db),
    syncUserIdProvider.overrideWith((ref) => 'user-1'),
    syncClockProvider.overrideWithValue(clock),
    syncControllerProvider.overrideWith(
      () => syncController ?? TestSyncController(syncState),
    ),
    currencyCatalogProvider.overrideWith((ref) => catalog),
    pushServiceProvider.overrideWithValue(push),
  ];
}

/// Creates a provider container wired for Groups home provider tests.
ProviderContainer createGroupsContainer({
  required AppDatabase db,
  required CurrencyCatalog catalog,
  required TeiloClock clock,
  SyncState syncState = const SyncState(),
  TestSyncController? syncController,
}) {
  return ProviderContainer(
    overrides: groupsOverrides(
      db: db,
      catalog: catalog,
      clock: clock,
      syncState: syncState,
      syncController: syncController,
    ),
  );
}

/// Pumps [GroupsScreen] inside the Teilo test host with standard overrides.
Future<void> pumpGroupsScreen(
  WidgetTester tester, {
  required AppDatabase db,
  required CurrencyCatalog catalog,
  TeiloClock? clock,
  SyncState syncState = const SyncState(),
  TestSyncController? syncController,
  TargetPlatform platform = TargetPlatform.iOS,
  bool reducedMotion = false,
  double textScale = 1,
}) async {
  final container = ProviderContainer(
    overrides: groupsOverrides(
      db: db,
      catalog: catalog,
      clock: clock ?? testGroupsClock(),
      syncState: syncState,
      syncController: syncController,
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
  debugDefaultTargetPlatformOverride = platform;
  addTearDown(() {
    debugDefaultTargetPlatformOverride = null;
  });
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: TeiloTestHost(
        platform: platform,
        textScale: textScale,
        reducedMotion: reducedMotion,
        child: const GroupsScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Opens a fresh in-memory DB for a Groups test and closes it on teardown.
AppDatabase openGroupsTestDb() {
  final db = openTestDatabase();
  addTearDown(db.close);
  return db;
}

/// Seeds a profile row.
Future<void> seedProfile(
  AppDatabase db, {
  required String id,
  required String displayName,
  String email = '',
}) {
  return db.profilesDao.upsertProfile(
    ProfilesCompanion.insert(
      id: id,
      email: email,
      displayName: displayName,
      avatarColor: 0,
      locale: 'en',
      notificationPrefs: '{}',
      serverVersion: 1,
      updatedAt: DateTime.utc(2026, 12),
    ),
  );
}

/// Seeds a group row.
Future<void> seedGroup(
  AppDatabase db, {
  required String id,
  required String name,
  String currency = 'EUR',
  String icon = '',
  int color = 1,
  bool simplifyDebts = true,
  String ownerId = 'user-1',
  DateTime? updatedAt,
  bool deleted = false,
}) {
  return db.groupsDao.upsertGroup(
    GroupsCompanion.insert(
      id: id,
      name: name,
      currency: currency,
      icon: icon,
      color: color,
      simplifyDebts: Value(simplifyDebts),
      createdBy: ownerId,
      serverVersion: 1,
      updatedAt: updatedAt ?? DateTime.utc(2026, 12, 19, 8),
      deleted: Value(deleted),
    ),
  );
}

/// Seeds a membership row.
Future<void> seedMember(
  AppDatabase db, {
  required String groupId,
  required String userId,
  String role = 'member',
  bool muted = false,
  DateTime? joinedAt,
  DateTime? leftAt,
}) {
  final stamp = joinedAt ?? DateTime.utc(2026, 12);
  return db.groupMembersDao.upsertMember(
    GroupMembersCompanion.insert(
      groupId: groupId,
      userId: userId,
      role: role,
      muted: Value(muted),
      joinedAt: stamp,
      leftAt: Value(leftAt),
      serverVersion: 1,
      updatedAt: stamp,
    ),
  );
}

/// Seeds an expense with explicit payers and splits.
Future<void> seedExpense(
  AppDatabase db, {
  required String id,
  required String groupId,
  required String description,
  required int amountMinor,
  required Map<String, int> payers,
  required Map<String, int> splits,
  String currency = 'EUR',
  String category = 'food',
  String expenseDate = '2026-12-19',
  String splitMode = 'equal',
  String createdBy = 'user-1',
  DateTime? updatedAt,
}) {
  return db.expensesDao.upsertExpenseWithParts(
    id,
    ExpensesCompanion.insert(
      id: id,
      groupId: groupId,
      description: description,
      amountMinor: amountMinor,
      currency: currency,
      category: category,
      expenseDate: expenseDate,
      splitMode: splitMode,
      createdBy: createdBy,
      serverVersion: 1,
      updatedAt: updatedAt ?? DateTime.utc(2026, 12, 19, 9),
      deleted: const Value(false),
    ),
    payers: <ExpensePayersCompanion>[
      for (final entry in payers.entries)
        ExpensePayersCompanion.insert(
          expenseId: id,
          userId: entry.key,
          amountMinor: entry.value,
        ),
    ],
    splits: <ExpenseSplitsCompanion>[
      for (final entry in splits.entries)
        ExpenseSplitsCompanion.insert(
          expenseId: id,
          userId: entry.key,
          amountMinor: entry.value,
          inputValue: const Value(null),
        ),
    ],
  );
}

/// Seeds a settlement payment row.
Future<void> seedSettlement(
  AppDatabase db, {
  required String id,
  required String groupId,
  required String fromUserId,
  required String toUserId,
  required int amountMinor,
  String currency = 'EUR',
  String settlementDate = '2026-12-19',
  String createdBy = 'user-1',
  DateTime? updatedAt,
}) {
  return db.settlementsDao.upsertSettlement(
    SettlementsCompanion.insert(
      id: id,
      groupId: groupId,
      fromUserId: fromUserId,
      toUserId: toUserId,
      amountMinor: amountMinor,
      currency: currency,
      settlementDate: settlementDate,
      note: const Value(null),
      createdBy: createdBy,
      serverVersion: 1,
      updatedAt: updatedAt ?? DateTime.utc(2026, 12, 19, 9),
      deleted: const Value(false),
    ),
  );
}

/// Queues a pending group outbox row so the repository marks it pending.
Future<void> seedPendingGroup(
  AppDatabase db, {
  required String groupId,
  String op = OutboxOps.create,
}) {
  return db.outboxDao.upsert(
    scopeKey: OutboxScopeKeys.group(groupId),
    entityType: OutboxEntityTypes.group,
    entityId: groupId,
    groupId: groupId,
    op: op,
    payload: '{}',
  );
}

/// Seeds the rich multi-currency fixture used by home widget tests and goldens.
Future<void> seedHomeFixture(AppDatabase db) async {
  await seedProfile(db, id: 'user-1', displayName: 'Alice');
  await seedProfile(db, id: 'bob', displayName: 'Bob');
  await seedProfile(db, id: 'meera', displayName: 'Meera');
  await seedProfile(db, id: 'priya', displayName: 'Priya');
  await seedProfile(db, id: 'kenji', displayName: 'Kenji');

  await seedGroup(
    db,
    id: 'g-eur',
    name: 'Lisbon Weekend',
    icon: 'plane',
    color: 0,
    updatedAt: DateTime.utc(2026, 12, 19, 8),
  );
  await seedMember(db, groupId: 'g-eur', userId: 'user-1', role: 'owner');
  await seedMember(db, groupId: 'g-eur', userId: 'bob');
  await seedMember(db, groupId: 'g-eur', userId: 'meera');
  await seedExpense(
    db,
    id: 'e-dinner',
    groupId: 'g-eur',
    description: 'Dinner at Time Out Market',
    amountMinor: 4500,
    payers: const <String, int>{'user-1': 4500},
    splits: const <String, int>{'user-1': 1500, 'bob': 1500, 'meera': 1500},
  );

  await seedGroup(
    db,
    id: 'g-gbp',
    name: 'Flat 12B',
    currency: 'GBP',
    icon: 'home',
    color: 2,
    updatedAt: DateTime.utc(2026, 12, 15, 8),
  );
  await seedMember(db, groupId: 'g-gbp', userId: 'user-1', role: 'owner');
  await seedMember(db, groupId: 'g-gbp', userId: 'priya');
  await seedMember(db, groupId: 'g-gbp', userId: 'bob');
  await seedExpense(
    db,
    id: 'e-electricity',
    groupId: 'g-gbp',
    description: 'Electricity · December',
    amountMinor: 7230,
    currency: 'GBP',
    category: 'utilities',
    expenseDate: '2026-12-14',
    payers: const <String, int>{'priya': 7230},
    splits: const <String, int>{'user-1': 2410, 'priya': 2410, 'bob': 2410},
  );

  await seedGroup(
    db,
    id: 'g-jpy',
    name: 'Tokyo 2027',
    currency: 'JPY',
    icon: 'mountain',
    updatedAt: DateTime.utc(2026, 12, 1, 8),
  );
  await seedMember(db, groupId: 'g-jpy', userId: 'user-1', role: 'owner');
  await seedMember(db, groupId: 'g-jpy', userId: 'kenji');
  await seedExpense(
    db,
    id: 'e-ryokan',
    groupId: 'g-jpy',
    description: 'Ryokan deposit',
    amountMinor: 36000,
    currency: 'JPY',
    category: 'lodging',
    expenseDate: '2026-11-28',
    payers: const <String, int>{'kenji': 36000},
    splits: const <String, int>{'user-1': 18000, 'kenji': 18000},
  );

  await seedGroup(
    db,
    id: 'g-inr',
    name: 'Goa · Nov 2026',
    currency: 'INR',
    color: 3,
    updatedAt: DateTime.utc(2026, 11, 22, 8),
  );
  await seedMember(db, groupId: 'g-inr', userId: 'user-1', role: 'owner');
  await seedMember(db, groupId: 'g-inr', userId: 'meera');
  await seedMember(db, groupId: 'g-inr', userId: 'priya');
  await seedMember(db, groupId: 'g-inr', userId: 'bob');
  await seedExpense(
    db,
    id: 'e-villa',
    groupId: 'g-inr',
    description: 'Beach villa',
    amountMinor: 200000,
    currency: 'INR',
    category: 'lodging',
    expenseDate: '2026-11-14',
    payers: const <String, int>{'user-1': 200000},
    splits: const <String, int>{
      'user-1': 50000,
      'meera': 50000,
      'priya': 50000,
      'bob': 50000,
    },
  );
  await seedSettlement(
    db,
    id: 's-meera',
    groupId: 'g-inr',
    fromUserId: 'meera',
    toUserId: 'user-1',
    amountMinor: 150000,
    currency: 'INR',
    settlementDate: '2026-11-21',
  );
}

/// Scriptable [GroupSnapshotRefresher] used by unknown-group tests.
class TestSnapshotRefresher implements GroupSnapshotRefresher {
  /// Creates a refresher with an optional [handler].
  new([this.handler]);

  /// Group ids passed to [refresh].
  final List<String> calls = <String>[];

  /// Handler invoked for each refresh; throws [NetworkFailure] by default.
  Future<void> Function(String groupId)? handler;

  @override
  Future<void> refresh(String groupId) {
    calls.add(groupId);
    final current = handler;
    if (current == null) {
      throw const NetworkFailure();
    }
    return current(groupId);
  }
}

/// Builds provider overrides for Group detail tests.
List<Override> groupDetailOverrides({
  required AppDatabase db,
  required CurrencyCatalog catalog,
  required TeiloClock clock,
  SyncState syncState = const SyncState(),
  TestSyncController? syncController,
  GroupSnapshotRefresher? snapshotRefresher,
  ApiClient? apiClient,
  InvitesRepository? invitesRepository,
  ClipboardWriter? clipboardWriter,
  ShareLinkSharer? shareLinkSharer,
}) {
  return <Override>[
    appDatabaseProvider.overrideWithValue(db),
    syncUserIdProvider.overrideWith((ref) => 'user-1'),
    syncClockProvider.overrideWithValue(clock),
    syncControllerProvider.overrideWith(
      () => syncController ?? TestSyncController(syncState),
    ),
    currencyCatalogProvider.overrideWith((ref) => catalog),
    if (snapshotRefresher != null)
      groupSnapshotRefresherProvider.overrideWithValue(snapshotRefresher),
    if (apiClient != null) syncApiClientProvider.overrideWithValue(apiClient),
    if (invitesRepository != null)
      invitesRepositoryProvider.overrideWithValue(invitesRepository),
    if (clipboardWriter != null)
      clipboardWriterProvider.overrideWithValue(clipboardWriter),
    if (shareLinkSharer != null)
      shareLinkSharerProvider.overrideWithValue(shareLinkSharer),
  ];
}

/// Creates a provider container wired for Group detail provider tests.
ProviderContainer createGroupDetailContainer({
  required AppDatabase db,
  required CurrencyCatalog catalog,
  required TeiloClock clock,
  SyncState syncState = const SyncState(),
  TestSyncController? syncController,
  GroupSnapshotRefresher? snapshotRefresher,
  ApiClient? apiClient,
  InvitesRepository? invitesRepository,
  ClipboardWriter? clipboardWriter,
  ShareLinkSharer? shareLinkSharer,
}) {
  return ProviderContainer(
    overrides: groupDetailOverrides(
      db: db,
      catalog: catalog,
      clock: clock,
      syncState: syncState,
      syncController: syncController,
      snapshotRefresher: snapshotRefresher,
      apiClient: apiClient,
      invitesRepository: invitesRepository,
      clipboardWriter: clipboardWriter,
      shareLinkSharer: shareLinkSharer,
    ),
  );
}

/// Pumps [GroupDetailScreen] with standard overrides and test host.
Future<void> pumpGroupDetailScreen(
  WidgetTester tester, {
  required AppDatabase db,
  required CurrencyCatalog catalog,
  required String groupId,
  String? initialTab,
  TeiloClock? clock,
  SyncState syncState = const SyncState(),
  TestSyncController? syncController,
  GroupSnapshotRefresher? snapshotRefresher,
  ApiClient? apiClient,
  InvitesRepository? invitesRepository,
  ClipboardWriter? clipboardWriter,
  ShareLinkSharer? shareLinkSharer,
  TargetPlatform platform = TargetPlatform.iOS,
  bool reducedMotion = false,
  double textScale = 1,
  bool settle = true,
}) async {
  final container = ProviderContainer(
    overrides: groupDetailOverrides(
      db: db,
      catalog: catalog,
      clock: clock ?? testGroupsClock(),
      syncState: syncState,
      syncController: syncController,
      snapshotRefresher: snapshotRefresher,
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
  debugDefaultTargetPlatformOverride = platform;
  addTearDown(() {
    debugDefaultTargetPlatformOverride = null;
  });
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: TeiloTestHost(
        platform: platform,
        textScale: textScale,
        reducedMotion: reducedMotion,
        child: GroupDetailScreen(groupId: groupId, initialTab: initialTab),
      ),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}

/// Seeds the Lisbon Weekend group detail fixture with four expenses.
Future<void> seedGroupDetailFixture(AppDatabase db) async {
  await seedProfile(db, id: 'user-1', displayName: 'Alice');
  await seedProfile(db, id: 'bob', displayName: 'Bob');
  await seedProfile(db, id: 'meera', displayName: 'Meera');
  await seedGroup(
    db,
    id: 'g-eur',
    name: 'Lisbon Weekend',
    icon: 'plane',
    color: 0,
    updatedAt: DateTime.utc(2026, 12, 19, 8),
  );
  await seedMember(db, groupId: 'g-eur', userId: 'user-1', role: 'owner');
  await seedMember(db, groupId: 'g-eur', userId: 'bob');
  await seedMember(db, groupId: 'g-eur', userId: 'meera');
  await seedExpense(
    db,
    id: 'e-dinner',
    groupId: 'g-eur',
    description: 'Dinner at Time Out Market',
    amountMinor: 4500,
    category: 'food_drink',
    payers: const <String, int>{'user-1': 4500},
    splits: const <String, int>{'user-1': 1500, 'bob': 1500, 'meera': 1500},
    updatedAt: DateTime.utc(2026, 12, 19, 9),
  );
  await seedExpense(
    db,
    id: 'e-fado',
    groupId: 'g-eur',
    description: 'Fado night tickets',
    amountMinor: 5400,
    category: 'entertainment',
    expenseDate: '2026-12-18',
    payers: const <String, int>{'bob': 5400},
    splits: const <String, int>{'user-1': 1800, 'bob': 1800, 'meera': 1800},
    createdBy: 'bob',
    updatedAt: DateTime.utc(2026, 12, 18, 21),
  );
  await seedExpense(
    db,
    id: 'e-tram',
    groupId: 'g-eur',
    description: 'Tram 28 tickets',
    amountMinor: 1890,
    category: 'transport',
    expenseDate: '2026-12-18',
    payers: const <String, int>{'bob': 1890},
    splits: const <String, int>{'user-1': 630, 'bob': 630, 'meera': 630},
    createdBy: 'bob',
    updatedAt: DateTime.utc(2026, 12, 18, 10),
  );
  await seedExpense(
    db,
    id: 'e-pastels',
    groupId: 'g-eur',
    description: 'Pastéis & coffee',
    amountMinor: 3000,
    category: 'food_drink',
    expenseDate: '2026-12-17',
    payers: const <String, int>{'user-1': 3000},
    splits: const <String, int>{'user-1': 1500, 'bob': 1500},
    updatedAt: DateTime.utc(2026, 12, 17, 9),
  );
}

/// Seeds the empty Porto Spring group owned by the signed-in user.
Future<void> seedEmptyGroupFixture(AppDatabase db) async {
  await seedProfile(db, id: 'user-1', displayName: 'Alice');
  await seedGroup(
    db,
    id: 'g-empty',
    name: 'Porto Spring',
    updatedAt: DateTime.utc(2026, 12, 19, 11),
  );
  await seedMember(db, groupId: 'g-empty', userId: 'user-1', role: 'owner');
}

/// Seeds the left Barcelona 2025 group read-only fixture.
Future<void> seedLeftGroupFixture(AppDatabase db) async {
  await seedProfile(db, id: 'user-1', displayName: 'Alice');
  await seedProfile(db, id: 'meera', displayName: 'Meera');
  await seedGroup(
    db,
    id: 'g-left',
    name: 'Barcelona 2025',
    color: 3,
    updatedAt: DateTime.utc(2026, 12, 14, 8),
  );
  await seedMember(
    db,
    groupId: 'g-left',
    userId: 'user-1',
    leftAt: DateTime.utc(2026, 11, 30),
  );
  await seedMember(db, groupId: 'g-left', userId: 'meera');
  await seedExpense(
    db,
    id: 'e-tapas',
    groupId: 'g-left',
    description: 'Tapas at El Born',
    amountMinor: 4200,
    category: 'food_drink',
    expenseDate: '2026-12-14',
    payers: const <String, int>{'meera': 4200},
    splits: const <String, int>{'user-1': 2100, 'meera': 2100},
    createdBy: 'meera',
    updatedAt: DateTime.utc(2026, 12, 14, 20),
  );
  await seedSettlement(
    db,
    id: 's-left',
    groupId: 'g-left',
    fromUserId: 'user-1',
    toUserId: 'meera',
    amountMinor: 2100,
    settlementDate: '2026-12-15',
    updatedAt: DateTime.utc(2026, 12, 15, 9),
  );
}

/// Queues a pending outbox row for an expense.
Future<void> seedPendingExpense(
  AppDatabase db, {
  required String groupId,
  required String expenseId,
  String op = OutboxOps.create,
}) {
  return db.outboxDao.upsert(
    scopeKey: OutboxScopeKeys.expense(groupId, expenseId),
    entityType: OutboxEntityTypes.expense,
    entityId: expenseId,
    groupId: groupId,
    op: op,
    payload: '{}',
  );
}
