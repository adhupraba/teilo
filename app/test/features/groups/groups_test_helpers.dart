import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/database/providers.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/sync/outbox.dart';
import 'package:teilo/core/sync/sync_controller.dart';
import 'package:teilo/core/sync/sync_state.dart';
import 'package:teilo/core/time/clock.dart';
import 'package:teilo/features/groups/data/groups_repository.dart';
import 'package:teilo/features/groups/presentation/groups_screen.dart';

import '../../core/database/database_test_utils.dart';
import '../../support/fake_clock.dart';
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
  return <Override>[
    appDatabaseProvider.overrideWithValue(db),
    syncUserIdProvider.overrideWith((ref) => 'user-1'),
    syncClockProvider.overrideWithValue(clock),
    syncControllerProvider.overrideWith(
      () => syncController ?? TestSyncController(syncState),
    ),
    currencyCatalogProvider.overrideWith((ref) => catalog),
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
