import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/api/api.dart' as api;
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/database/providers.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/sync/sync_controller.dart';
import 'package:teilo/core/sync/sync_state.dart';
import 'package:teilo/core/time/clock.dart';
import 'package:teilo/features/activity/data/activity_repository.dart';
import 'package:teilo/features/activity/presentation/activity_screen.dart';
import 'package:teilo/features/common/presentation/activity_pager.dart';
import 'package:teilo/features/groups/data/groups_repository.dart';

import '../../support/fake_api.dart';
import '../../support/fake_clock.dart';
import '../../support/pump.dart';
import '../groups/groups_test_helpers.dart';
import '../settle/settle_test_helpers.dart' show seedPendingSettlementRow;

/// Deterministic clock anchored at Sat 19 Dec 2026 local noon.
FakeClock testActivityClock() {
  return FakeClock(initialTime: DateTime(2026, 12, 19, 12));
}

/// Converts a local wall-clock timestamp to UTC for seeding activity rows.
DateTime localUtc(
  int year,
  int month,
  int day, [
  int hour = 10,
  int minute = 0,
]) {
  return DateTime(year, month, day, hour, minute).toUtc();
}

/// Scripted API double recording activity requests.
class ScriptedActivityApi extends FakeApi {
  /// Recorded activity requests in call order.
  final List<({String? groupId, String? expenseId, String? before, int? limit})>
  requests =
      <({String? groupId, String? expenseId, String? before, int? limit})>[];

  /// Handler returning one page for a request.
  Future<api.ActivityListResponse> Function({
    String? groupId,
    String? expenseId,
    String? before,
    int? limit,
  })?
  handler;

  @override
  Future<api.ActivityListResponse> activity({
    String? groupId,
    String? expenseId,
    String? before,
    int? limit,
  }) async {
    requests.add((
      groupId: groupId,
      expenseId: expenseId,
      before: before,
      limit: limit,
    ));
    final current = handler;
    if (current != null) {
      return await current(
        groupId: groupId,
        expenseId: expenseId,
        before: before,
        limit: limit,
      );
    }
    return const api.ActivityListResponse(
      items: <api.Activity>[],
      nextBefore: null,
    );
  }
}

/// Builds an API activity response row.
api.Activity apiActivity({
  required String id,
  String groupId = 'g-eur',
  String type = 'expense_added',
  String actorId = 'bob',
  String? expenseId = 'e-dinner',
  String? settlementId,
  String? commentId,
  Map<String, dynamic> payload = const <String, dynamic>{},
  DateTime? createdAt,
}) {
  return api.Activity(
    id: id,
    groupId: groupId,
    type: type,
    actorId: actorId,
    expenseId: expenseId,
    settlementId: settlementId,
    commentId: commentId,
    payload: payload,
    createdAt: createdAt ?? localUtc(2026, 12, 19),
  );
}

/// Seeds one activity row directly in Drift.
Future<void> seedActivityRow(
  AppDatabase db, {
  required String id,
  String groupId = 'g-eur',
  String type = 'expense_added',
  String actorId = 'bob',
  String? expenseId,
  String? settlementId,
  String? commentId,
  String payload = '{}',
  DateTime? createdAt,
}) {
  return db.activitiesDao.upsertActivity(
    ActivitiesCompanion.insert(
      id: id,
      groupId: groupId,
      type: type,
      actorId: actorId,
      expenseId: Value(expenseId),
      settlementId: Value(settlementId),
      commentId: Value(commentId),
      payload: payload,
      createdAt: createdAt ?? localUtc(2026, 12, 19),
    ),
  );
}

/// Standard active-group fixture with profiles used by Activity tests.
Future<void> seedActivityBaseFixture(AppDatabase db) async {
  await seedProfile(db, id: 'user-1', displayName: 'Alice');
  await seedProfile(db, id: 'bob', displayName: 'Bob');
  await seedProfile(db, id: 'meera', displayName: 'Meera');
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

  await seedGroup(
    db,
    id: 'g-jpy',
    name: 'Tokyo 2027',
    currency: 'JPY',
    icon: 'mountain',
    updatedAt: DateTime.utc(2026, 12, 18, 8),
  );
  await seedMember(db, groupId: 'g-jpy', userId: 'user-1', role: 'owner');
  await seedMember(db, groupId: 'g-jpy', userId: 'kenji');
  await seedMember(db, groupId: 'g-jpy', userId: 'bob');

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
    updatedAt: DateTime.utc(2026, 12, 18, 9),
  );
  await seedExpense(
    db,
    id: 'e-tram',
    groupId: 'g-eur',
    description: 'Tram 28 tickets',
    amountMinor: 1800,
    category: 'transport',
    expenseDate: '2026-12-17',
    payers: const <String, int>{'bob': 1800},
    splits: const <String, int>{'bob': 1800},
    updatedAt: DateTime.utc(2026, 12, 17, 9),
  );
  await seedExpense(
    db,
    id: 'e-ryokan',
    groupId: 'g-jpy',
    description: 'Ryokan deposit',
    amountMinor: 18000,
    currency: 'JPY',
    category: 'lodging',
    expenseDate: '2026-12-16',
    payers: const <String, int>{'user-1': 18000},
    splits: const <String, int>{'user-1': 9000, 'kenji': 9000},
    updatedAt: DateTime.utc(2026, 12, 16, 9),
  );

  await seedGroup(
    db,
    id: 'g-left',
    name: 'Barcelona 2025',
    color: 3,
    updatedAt: DateTime.utc(2026, 12, 10, 8),
  );
  await seedMember(
    db,
    groupId: 'g-left',
    userId: 'user-1',
    role: 'owner',
    leftAt: DateTime.utc(2026, 11, 30),
  );
  await seedMember(db, groupId: 'g-left', userId: 'meera');
}

/// Rich event fixture covering every Activity event type and effect sign.
Future<void> seedRichActivityFixture(AppDatabase db) async {
  await seedActivityBaseFixture(db);

  await seedExpense(
    db,
    id: 'e-square',
    groupId: 'g-eur',
    description: 'Airport snacks',
    amountMinor: 1000,
    category: 'food_drink',
    expenseDate: '2026-12-15',
    payers: const <String, int>{'user-1': 1000},
    splits: const <String, int>{'user-1': 1000},
    updatedAt: DateTime.utc(2026, 12, 15, 9),
  );

  await seedSettlement(
    db,
    id: 's-pending',
    groupId: 'g-eur',
    fromUserId: 'bob',
    toUserId: 'user-1',
    amountMinor: 2570,
    updatedAt: localUtc(2026, 12, 19, 11),
  );
  await seedPendingSettlementRow(
    db,
    groupId: 'g-eur',
    settlementId: 's-pending',
  );

  await seedActivityRow(
    db,
    id: 'a-added',
    expenseId: 'e-dinner',
    payload:
        '{"description":"Dinner at Time Out Market","amount_minor":4500,'
        ' "currency":"EUR","split_mode":"equal"}',
    createdAt: localUtc(2026, 12, 19, 9),
  );
  await seedActivityRow(
    db,
    id: 'a-updated',
    type: 'expense_updated',
    expenseId: 'e-fado',
    payload:
        '{"description":"Fado night tickets","amount_minor":5400,'
        ' "currency":"EUR","split_mode":"equal"}',
    createdAt: localUtc(2026, 12, 18),
  );
  await seedActivityRow(
    db,
    id: 'a-deleted',
    type: 'expense_deleted',
    actorId: 'meera',
    expenseId: 'e-square',
    payload:
        '{"description":"Airport snacks","amount_minor":1000,'
        ' "currency":"EUR","split_mode":"equal"}',
    createdAt: localUtc(2026, 12, 17),
  );
  await seedActivityRow(
    db,
    id: 'a-not-involved',
    actorId: 'meera',
    expenseId: 'e-tram',
    payload:
        '{"description":"Tram 28 tickets","amount_minor":1800,'
        ' "currency":"EUR","split_mode":"equal"}',
    createdAt: localUtc(2026, 12, 17, 9),
  );
  await seedActivityRow(
    db,
    id: 'a-settlement-in',
    type: 'settlement_recorded',
    settlementId: 's-settlement-in',
    payload:
        '{"from_user_id":"bob","to_user_id":"user-1","amount_minor":1000,'
        '"currency":"EUR"}',
    createdAt: localUtc(2026, 12, 18, 9),
  );
  await seedActivityRow(
    db,
    id: 'a-settlement-out',
    type: 'settlement_recorded',
    actorId: 'user-1',
    settlementId: 's-settlement-out',
    payload:
        '{"from_user_id":"user-1","to_user_id":"bob","amount_minor":1000,'
        '"currency":"EUR"}',
    createdAt: localUtc(2026, 12, 18, 8),
  );
  await seedActivityRow(
    db,
    id: 'a-settlement-other',
    type: 'settlement_recorded',
    settlementId: 's-settlement-other',
    payload:
        '{"from_user_id":"bob","to_user_id":"meera","amount_minor":500,'
        '"currency":"EUR"}',
    createdAt: localUtc(2026, 12, 16, 9),
  );
  await seedActivityRow(
    db,
    id: 'a-comment',
    type: 'comment_added',
    expenseId: 'e-dinner',
    commentId: 'c-1',
    payload:
        '{"expense_id":"e-dinner",'
        '"body":"Same table on Sunday? I can book it."}',
    createdAt: localUtc(2026, 12, 19, 8),
  );
  await seedActivityRow(
    db,
    id: 'a-joined',
    type: 'member_joined',
    actorId: 'meera',
    payload: '{"user_id":"meera"}',
    createdAt: localUtc(2026, 12, 19, 7),
  );
  await seedActivityRow(
    db,
    id: 'a-left',
    type: 'member_left',
    actorId: 'user-1',
    payload: '{"user_id":"bob"}',
    createdAt: localUtc(2026, 12, 18, 7),
  );
  await seedActivityRow(
    db,
    id: 'a-simplify-on',
    type: 'group_settings_changed',
    actorId: 'user-1',
    payload: '{"changed":["simplify_debts"],"simplify_debts":true}',
    createdAt: localUtc(2026, 12, 18, 6),
  );
  await seedActivityRow(
    db,
    id: 'a-simplify-off',
    type: 'group_settings_changed',
    payload: '{"changed":["simplify_debts"],"simplify_debts":false}',
    createdAt: localUtc(2026, 12, 16, 7),
  );
  await seedActivityRow(
    db,
    id: 'a-currency',
    type: 'group_settings_changed',
    actorId: 'user-1',
    payload: '{"changed":["currency"],"currency":"USD"}',
    createdAt: localUtc(2026, 12, 16, 6),
  );
  await seedActivityRow(
    db,
    id: 'a-created',
    type: 'group_created',
    actorId: 'user-1',
    payload: '{"name":"Lisbon Weekend","currency":"EUR"}',
    createdAt: localUtc(2026, 12, 16, 5),
  );
  await seedActivityRow(
    db,
    id: 'a-jpy',
    groupId: 'g-jpy',
    actorId: 'kenji',
    expenseId: 'e-ryokan',
    payload:
        '{"description":"Ryokan deposit","amount_minor":18000,'
        ' "currency":"JPY","split_mode":"equal"}',
    createdAt: localUtc(2026, 12, 16),
  );
  await seedActivityRow(
    db,
    id: 'a-left-group',
    groupId: 'g-left',
    actorId: 'meera',
    expenseId: 'e-left',
    payload:
        '{"description":"Tapas at El Born","amount_minor":4200,'
        ' "currency":"EUR","split_mode":"equal"}',
    createdAt: localUtc(2026, 12, 14),
  );
}

/// Builds standard provider overrides for Activity tests.
List<Override> activityOverrides({
  required AppDatabase db,
  required CurrencyCatalog catalog,
  TeiloClock? clock,
  SyncState syncState = const SyncState(),
  SyncController? syncController,
  api.ApiClient? apiClient,
  ActivityPager? pager,
  String pagerScope = '',
}) {
  return <Override>[
    appDatabaseProvider.overrideWithValue(db),
    syncUserIdProvider.overrideWith((ref) => 'user-1'),
    syncClockProvider.overrideWithValue(clock ?? testActivityClock()),
    syncControllerProvider.overrideWith(
      () => syncController ?? TestSyncController(syncState),
    ),
    currencyCatalogProvider.overrideWith((ref) => catalog),
    if (apiClient != null) syncApiClientProvider.overrideWithValue(apiClient),
    if (pager != null)
      activityPagerProvider(pagerScope).overrideWithValue(pager),
  ];
}

/// Creates a provider container for Activity repository/provider tests.
ProviderContainer createActivityContainer({
  required AppDatabase db,
  required CurrencyCatalog catalog,
  TeiloClock? clock,
  SyncState syncState = const SyncState(),
  api.ApiClient? apiClient,
}) {
  return ProviderContainer(
    overrides: activityOverrides(
      db: db,
      catalog: catalog,
      clock: clock,
      syncState: syncState,
      apiClient: apiClient,
    ),
  );
}

/// Pumps [ActivityScreen] inside the Teilo test host.
Future<ProviderContainer> pumpActivityScreen(
  WidgetTester tester, {
  required AppDatabase db,
  required CurrencyCatalog catalog,
  TeiloClock? clock,
  SyncState syncState = const SyncState(),
  SyncController? syncController,
  api.ApiClient? apiClient,
  ActivityPager? pager,
  String pagerScope = '',
  TargetPlatform platform = TargetPlatform.iOS,
  bool reducedMotion = true,
  double textScale = 1,
}) async {
  final container = ProviderContainer(
    overrides: activityOverrides(
      db: db,
      catalog: catalog,
      clock: clock,
      syncState: syncState,
      syncController: syncController,
      apiClient: apiClient,
      pager: pager,
      pagerScope: pagerScope,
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
        child: const ActivityScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

/// Controllable sync controller whose `syncNow` waits for [gate].
class BlockingSyncController extends SyncController {
  /// Creates a controller that blocks `syncNow` until [gate] completes.
  new(this.gate, {this.initial = const SyncState()});

  /// Gate resolving the manual sync.
  final Completer<void> gate;

  /// State returned from `build`.
  final SyncState initial;

  /// Recorded `syncNow` invocations.
  final List<String> calls = <String>[];

  @override
  SyncState build() => initial;

  @override
  Future<void> syncNow() async {
    calls.add('syncNow');
    await gate.future;
  }

  @override
  Future<void> kick() async {}
}

ScrollableState _activityScrollable(WidgetTester tester) {
  return tester.state<ScrollableState>(
    find.descendant(
      of: find.byKey(const Key('activity-scroll')),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is Scrollable && widget.axisDirection == AxisDirection.down,
      ),
    ),
  );
}

/// Scrolls the vertical Activity feed to its oldest visible item.
Future<void> scrollActivityToBottom(WidgetTester tester) async {
  final position = _activityScrollable(tester).position;
  for (var attempt = 0; attempt < 12; attempt++) {
    final max = position.maxScrollExtent;
    position.jumpTo(max);
    await tester.pump(const Duration(milliseconds: 20));
    await tester.idle();
    if ((position.maxScrollExtent - max).abs() < 0.5 &&
        (position.pixels - position.maxScrollExtent).abs() < 0.5) {
      break;
    }
  }
  await tester.pumpAndSettle();
}

/// Scrolls the vertical Activity feed downward until [finder] is mounted.
Future<void> scrollActivityUntilFound(
  WidgetTester tester,
  Finder finder, {
  double step = 160,
}) async {
  final position = _activityScrollable(tester).position;
  for (var attempt = 0; attempt < 120; attempt++) {
    if (finder.evaluate().isNotEmpty) {
      break;
    }
    final max = position.maxScrollExtent;
    if (position.pixels >= max) {
      break;
    }
    final next = (position.pixels + step).clamp(0.0, max);
    position.jumpTo(next);
    await tester.pump(const Duration(milliseconds: 16));
    await tester.idle();
  }
  await tester.pump();
  expect(finder, findsWidgets);
  await tester.ensureVisible(finder.first);
  await tester.pumpAndSettle();
}
