import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/deeplinks.dart';
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/money/money.dart';
import 'package:teilo/core/money/money_formatter.dart';
import 'package:teilo/core/sync/sync_controller.dart';
import 'package:teilo/core/sync/sync_state.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/motion/tween_number.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/groups/data/groups_repository.dart';
import 'package:teilo/features/groups/data/stats_provider.dart';
import 'package:teilo/features/groups/presentation/group_stats_screen.dart';

import '../../app/router_test_helpers.dart';
import '../../support/golden.dart';
import '../../support/pump.dart';
import 'groups_test_helpers.dart';

/// Seeds the Lisbon stats fixture with three active members.
///
/// Total spent: 9000 minor units across three categories; Alice paid 4500,
/// Bob paid 3500 across two expenses (including a multi-payer expense) and
/// Meera paid 1000. A deleted entertainment expense must be excluded.
Future<void> seedStatsFixture(
  AppDatabase db, {
  String groupId = 'g-stats',
  String name = 'Lisbon Weekend',
  String currency = 'EUR',
}) async {
  await seedProfile(db, id: 'user-1', displayName: 'Alice');
  await seedProfile(db, id: 'bob', displayName: 'Bob');
  await seedProfile(db, id: 'meera', displayName: 'Meera');
  await seedGroup(
    db,
    id: groupId,
    name: name,
    currency: currency,
    icon: 'plane',
    color: 0,
  );
  await seedMember(db, groupId: groupId, userId: 'user-1', role: 'owner');
  await seedMember(db, groupId: groupId, userId: 'bob');
  await seedMember(db, groupId: groupId, userId: 'meera');
  await seedExpense(
    db,
    id: '$groupId-dinner',
    groupId: groupId,
    description: 'Dinner at Time Out Market',
    amountMinor: 4500,
    currency: currency,
    category: 'food_drink',
    payers: const <String, int>{'user-1': 4500},
    splits: const <String, int>{'user-1': 1500, 'bob': 1500, 'meera': 1500},
  );
  await seedExpense(
    db,
    id: '$groupId-groceries',
    groupId: groupId,
    description: 'Groceries',
    amountMinor: 3000,
    currency: currency,
    category: 'groceries',
    payers: const <String, int>{'bob': 2000, 'meera': 1000},
    splits: const <String, int>{'user-1': 1000, 'bob': 1000, 'meera': 1000},
    splitMode: 'shares',
    createdBy: 'bob',
  );
  await seedExpense(
    db,
    id: '$groupId-train',
    groupId: groupId,
    description: 'Train tickets',
    amountMinor: 1500,
    currency: currency,
    category: 'transport',
    payers: const <String, int>{'bob': 1500},
    splits: const <String, int>{'user-1': 750, 'bob': 750},
    createdBy: 'bob',
  );
  await seedExpense(
    db,
    id: '$groupId-deleted',
    groupId: groupId,
    description: 'Deleted tickets',
    amountMinor: 9000,
    currency: currency,
    category: 'entertainment',
    payers: const <String, int>{'user-1': 9000},
    splits: const <String, int>{'user-1': 3000, 'bob': 3000, 'meera': 3000},
  );
  await db.expensesDao.softDeleteExpense(
    '$groupId-deleted',
    serverVersion: 1,
    updatedAt: DateTime.utc(2026, 12, 19, 10),
  );
}

Future<GroupStatsData> _waitForStats(
  ProviderContainer container,
  String groupId,
) async {
  for (var attempt = 0; attempt < 200; attempt++) {
    final value = container.read(groupStatsProvider(groupId)).value;
    if (value != null) {
      return value;
    }
    await Future<void>.delayed(const Duration(milliseconds: 2));
  }
  final value = await container.read(groupStatsProvider(groupId).future);
  return value!;
}

Future<GroupStatsData> _readStats(
  AppDatabase db,
  CurrencyCatalog catalog,
  String groupId,
) {
  final container = createGroupDetailContainer(
    db: db,
    catalog: catalog,
    clock: testGroupsClock(),
  );
  addTearDown(container.dispose);
  final sub = container.listen(groupStatsProvider(groupId), (_, _) {});
  addTearDown(sub.close);
  return _waitForStats(container, groupId);
}

Future<ProviderContainer> pumpStatsScreen(
  WidgetTester tester, {
  required AppDatabase db,
  required CurrencyCatalog catalog,
  required String groupId,
  TargetPlatform platform = TargetPlatform.iOS,
  bool reducedMotion = false,
  double textScale = 1,
  bool settle = true,
}) async {
  final container = ProviderContainer(
    overrides: groupDetailOverrides(
      db: db,
      catalog: catalog,
      clock: testGroupsClock(),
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
        child: GroupStatsScreen(groupId: groupId),
      ),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
  return container;
}

GroupStatsData goldenStatsData(CurrencyCatalog catalog) {
  final profile = Profile(
    id: 'user-1',
    email: '',
    displayName: 'Alice',
    avatarColor: 0,
    locale: 'en',
    notificationPrefs: '{}',
    serverVersion: 1,
    updatedAt: DateTime.utc(2026, 12, 19, 8),
    deleted: false,
  );
  final bob = Profile(
    id: 'bob',
    email: '',
    displayName: 'Bob',
    avatarColor: 1,
    locale: 'en',
    notificationPrefs: '{}',
    serverVersion: 1,
    updatedAt: DateTime.utc(2026, 12, 19, 8),
    deleted: false,
  );
  final meera = Profile(
    id: 'meera',
    email: '',
    displayName: 'Meera',
    avatarColor: 2,
    locale: 'en',
    notificationPrefs: '{}',
    serverVersion: 1,
    updatedAt: DateTime.utc(2026, 12, 19, 8),
    deleted: false,
  );
  return GroupStatsData(
    group: Group(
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
    ),
    currency: catalog.lookup('EUR')!,
    currentUserId: 'user-1',
    profiles: <String, Profile>{'user-1': profile, 'bob': bob, 'meera': meera},
    memberIds: const <String>['user-1', 'bob', 'meera'],
    expenseCount: 3,
    totalMinor: 9000,
    yourShareMinor: 3250,
    yourSharePercent: 36,
    categories: const <GroupStatsCategoryTotal>[
      GroupStatsCategoryTotal(
        category: 'food_drink',
        amountMinor: 4500,
        percent: 50,
        barFraction: 1,
      ),
      GroupStatsCategoryTotal(
        category: 'groceries',
        amountMinor: 3000,
        percent: 33,
        barFraction: 0.6666666666666666,
      ),
      GroupStatsCategoryTotal(
        category: 'transport',
        amountMinor: 1500,
        percent: 17,
        barFraction: 0.3333333333333333,
      ),
    ],
    paidBy: const <GroupStatsPaidByTotal>[
      GroupStatsPaidByTotal(
        userId: 'user-1',
        amountMinor: 4500,
        percent: 50,
        barFraction: 1,
      ),
      GroupStatsPaidByTotal(
        userId: 'bob',
        amountMinor: 3500,
        percent: 39,
        barFraction: 0.7777777777777778,
      ),
      GroupStatsPaidByTotal(
        userId: 'meera',
        amountMinor: 1000,
        percent: 11,
        barFraction: 0.2222222222222222,
      ),
    ],
  );
}

Widget goldenStatsHost({
  required CurrencyCatalog catalog,
  required GroupStatsData? data,
  String groupId = 'g-eur',
}) {
  return ProviderScope(
    overrides: <Override>[
      groupStatsProvider(groupId)
          .overrideWithValue(AsyncValue<GroupStatsData?>.data(data)),
      syncControllerProvider.overrideWith(
        () => TestSyncController(const SyncState()),
      ),
      groupsClockProvider.overrideWithValue(testGroupsClock()),
    ],
    child: GroupStatsScreen(groupId: groupId),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CurrencyCatalog catalog;
  setUpAll(() async {
    catalog = await CurrencyCatalog.fromAsset();
  });

  group('groupStatsProvider', () {
    test('computes totals, share, categories and paid-by with multi-payer '
        'sums while excluding deleted expenses', () async {
      final db = openGroupsTestDb();
      await seedStatsFixture(db);
      final data = await _readStats(db, catalog, 'g-stats');

      expect(data.group.id, 'g-stats');
      expect(data.group.name, 'Lisbon Weekend');
      expect(data.currency.code, 'EUR');
      expect(data.currentUserId, 'user-1');
      expect(data.memberIds, <String>['user-1', 'bob', 'meera']);
      expect(data.expenseCount, 3);
      expect(data.hasExpenses, isTrue);
      expect(data.totalMinor, 9000);
      expect(data.yourShareMinor, 3250);
      expect(data.yourSharePercent, 36);

      expect(data.categories.map((item) => item.category).toList(), <String>[
        'food_drink',
        'groceries',
        'transport',
      ]);
      expect(data.categories.map((item) => item.amountMinor).toList(), <int>[
        4500,
        3000,
        1500,
      ]);
      expect(data.categories.map((item) => item.percent).toList(), <int>[
        50,
        33,
        17,
      ]);
      expect(data.categories[0].barFraction, 1);
      expect(data.categories[1].barFraction, closeTo(3000 / 4500, 1e-9));
      expect(data.categories[2].barFraction, closeTo(1500 / 4500, 1e-9));

      expect(data.paidBy.map((item) => item.userId).toList(), <String>[
        'user-1',
        'bob',
        'meera',
      ]);
      expect(data.paidBy.map((item) => item.amountMinor).toList(), <int>[
        4500,
        3500,
        1000,
      ]);
      expect(data.paidBy.map((item) => item.percent).toList(), <int>[
        50,
        39,
        11,
      ]);
      expect(data.paidBy[0].barFraction, 1);
      expect(data.paidBy[1].barFraction, closeTo(3500 / 4500, 1e-9));
      expect(data.paidBy[2].barFraction, closeTo(1000 / 4500, 1e-9));
    });

    test(
      'normalizes legacy and unknown categories and merges totals',
      () async {
        final db = openGroupsTestDb();
        await seedProfile(db, id: 'user-1', displayName: 'Alice');
        await seedProfile(db, id: 'bob', displayName: 'Bob');
        await seedGroup(db, id: 'g-cats', name: 'Category Group');
        await seedMember(
          db,
          groupId: 'g-cats',
          userId: 'user-1',
          role: 'owner',
        );
        await seedMember(db, groupId: 'g-cats', userId: 'bob');
        await seedExpense(
          db,
          id: 'e-food-legacy',
          groupId: 'g-cats',
          description: 'Legacy food',
          amountMinor: 1200,
          payers: const <String, int>{'user-1': 1200},
          splits: const <String, int>{'user-1': 600, 'bob': 600},
        );
        await seedExpense(
          db,
          id: 'e-food-current',
          groupId: 'g-cats',
          description: 'Current food',
          amountMinor: 800,
          category: 'food_drink',
          payers: const <String, int>{'bob': 800},
          splits: const <String, int>{'user-1': 400, 'bob': 400},
        );
        await seedExpense(
          db,
          id: 'e-unknown',
          groupId: 'g-cats',
          description: 'Mystery',
          amountMinor: 500,
          category: 'mystery',
          payers: const <String, int>{'user-1': 500},
          splits: const <String, int>{'user-1': 500},
        );

        final data = await _readStats(db, catalog, 'g-cats');
        expect(data.totalMinor, 2500);
        expect(data.categories.map((item) => item.category).toList(), <String>[
          'food_drink',
          'other',
        ]);
        expect(data.categories.map((item) => item.amountMinor).toList(), <int>[
          2000,
          500,
        ]);
        expect(data.paidBy.map((item) => item.userId).toList(), <String>[
          'user-1',
          'bob',
        ]);
        expect(data.paidBy[0].amountMinor, 1700);
        expect(data.paidBy[1].amountMinor, 800);
      },
    );

    test('renders all-zero expense data with flat bars and no division by '
        'zero', () async {
      final db = openGroupsTestDb();
      await seedProfile(db, id: 'user-1', displayName: 'Alice');
      await seedProfile(db, id: 'bob', displayName: 'Bob');
      await seedGroup(db, id: 'g-zero', name: 'Zero Group');
      await seedMember(db, groupId: 'g-zero', userId: 'user-1', role: 'owner');
      await seedMember(db, groupId: 'g-zero', userId: 'bob');
      await seedExpense(
        db,
        id: 'e-zero',
        groupId: 'g-zero',
        description: 'Zero',
        amountMinor: 0,
        category: 'food_drink',
        payers: const <String, int>{'user-1': 0},
        splits: const <String, int>{'user-1': 0, 'bob': 0},
      );

      final data = await _readStats(db, catalog, 'g-zero');
      expect(data.hasExpenses, isTrue);
      expect(data.totalMinor, 0);
      expect(data.yourShareMinor, 0);
      expect(data.yourSharePercent, 0);
      expect(data.categories, isEmpty);
      expect(data.paidBy, hasLength(2));
      for (final item in data.paidBy) {
        expect(item.amountMinor, 0);
        expect(item.percent, 0);
        expect(item.barFraction, 0);
        expect(item.barFraction.isNaN, isFalse);
      }
    });

    test('keeps the departed viewer share while paid-by lists active '
        'members only', () async {
      final db = openGroupsTestDb();
      await seedLeftGroupFixture(db);
      final data = await _readStats(db, catalog, 'g-left');
      expect(data.expenseCount, 1);
      expect(data.totalMinor, 4200);
      expect(data.yourShareMinor, 2100);
      expect(data.yourSharePercent, 50);
      expect(data.paidBy.map((item) => item.userId).toList(), <String>[
        'meera',
      ]);
      expect(data.paidBy.single.amountMinor, 4200);
      expect(data.paidBy.single.percent, 100);
      expect(data.paidBy.single.barFraction, 1);
    });
  });

  group('Group stats screen', () {
    testWidgets('renders content, copy, charts and semantics', (tester) async {
      final db = openGroupsTestDb();
      await seedStatsFixture(db);
      await pumpStatsScreen(
        tester,
        db: db,
        catalog: catalog,
        groupId: 'g-stats',
        reducedMotion: true,
      );

      expect(find.byKey(const Key('group-stats-screen')), findsOneWidget);
      expect(find.text('LISBON WEEKEND'), findsOneWidget);
      expect(find.text('GROUP SPENDING'), findsOneWidget);
      expect(find.text('Stats'), findsOneWidget);
      expect(find.text('EUR ONLY'), findsOneWidget);
      expect(find.byKey(const Key('group-stats-hero')), findsOneWidget);
      expect(find.text('TOTAL SPENT'), findsOneWidget);
      expect(find.text('€90.00'), findsOneWidget);
      expect(find.text('36%'), findsOneWidget);
      expect(find.text('YOUR SHARE · €32.50'), findsOneWidget);
      expect(find.text('BY CATEGORY'), findsOneWidget);
      expect(find.text('3 CATEGORIES'), findsOneWidget);
      expect(find.text('PAID BY'), findsOneWidget);
      expect(find.text('OUT OF POCKET'), findsOneWidget);

      expect(find.text('Food & drink'), findsOneWidget);
      expect(find.text('50%'), findsWidgets);
      expect(find.text('€45.00'), findsWidgets);
      expect(find.text('Groceries'), findsOneWidget);
      expect(find.text('33%'), findsOneWidget);
      expect(find.text('€30.00'), findsOneWidget);
      expect(find.text('Transport'), findsOneWidget);
      expect(find.text('17%'), findsOneWidget);
      expect(find.text('€15.00'), findsOneWidget);

      expect(find.text('Alice'), findsOneWidget);
      expect(find.text('Bob'), findsOneWidget);
      expect(find.text('Meera'), findsOneWidget);
      expect(find.text('39%'), findsOneWidget);
      expect(find.text('€35.00'), findsOneWidget);
      expect(find.text('11%'), findsOneWidget);
      expect(find.text('€10.00'), findsOneWidget);

      expect(
        find.text(
          'Every figure is in EUR, this group’s only currency. '
          'Teilo never converts between currencies.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('group-stats-note')), findsOneWidget);
      expect(find.byKey(const Key('group-stats-empty')), findsNothing);

      // No currency switch, no insights navigation and no FAB on stats.
      expect(find.byType(TeiloSegmented<Object?>), findsNothing);
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(find.textContaining('Insights'), findsNothing);

      final semantics = tester.ensureSemantics();
      expect(
        find.bySemanticsLabel('Total spent, €90.00 in EUR'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('36% your share, €32.50 in EUR'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Food & drink, €45.00 in EUR, 50%'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Alice, paid €45.00 in EUR, 50%'),
        findsOneWidget,
      );
      semantics.dispose();
    });

    testWidgets('renders category and paid-by bar proportions, sorted '
        'descending with acid leading fills', (tester) async {
      final db = openGroupsTestDb();
      await seedStatsFixture(db);
      await pumpStatsScreen(
        tester,
        db: db,
        catalog: catalog,
        groupId: 'g-stats',
        reducedMotion: true,
      );

      final categoryBars = <String, TeiloStatBar>{
        for (final key in <String>['food_drink', 'groceries', 'transport'])
          key: tester.widget<TeiloStatBar>(
            find.byKey(ValueKey<String>('group-stats-category-bar-$key')),
          ),
      };
      expect(categoryBars['food_drink']!.value, 1);
      expect(categoryBars['groceries']!.value, closeTo(3000 / 4500, 1e-9));
      expect(categoryBars['transport']!.value, closeTo(1500 / 4500, 1e-9));
      expect(categoryBars['food_drink']!.leading, isTrue);
      expect(categoryBars['groceries']!.leading, isFalse);
      expect(categoryBars['transport']!.leading, isFalse);

      final paidBars = <String, TeiloStatBar>{
        for (final userId in <String>['user-1', 'bob', 'meera'])
          userId: tester.widget<TeiloStatBar>(
            find.byKey(ValueKey<String>('group-stats-paid-bar-$userId')),
          ),
      };
      expect(paidBars['user-1']!.value, 1);
      expect(paidBars['bob']!.value, closeTo(3500 / 4500, 1e-9));
      expect(paidBars['meera']!.value, closeTo(1000 / 4500, 1e-9));
      expect(paidBars['user-1']!.leading, isTrue);
      expect(paidBars['bob']!.leading, isFalse);
      expect(paidBars['meera']!.leading, isFalse);

      final foodTop = tester.getTopLeft(
        find.byKey(const ValueKey<String>('group-stats-category-food_drink')),
      );
      final groceries = tester.getTopLeft(
        find.byKey(const ValueKey<String>('group-stats-category-groceries')),
      );
      final transport = tester.getTopLeft(
        find.byKey(const ValueKey<String>('group-stats-category-transport')),
      );
      expect(foodTop.dy, lessThan(groceries.dy));
      expect(groceries.dy, lessThan(transport.dy));

      final aliceTop = tester.getTopLeft(
        find.byKey(const ValueKey<String>('group-stats-paid-user-1')),
      );
      final bobTop = tester.getTopLeft(
        find.byKey(const ValueKey<String>('group-stats-paid-bob')),
      );
      final meeraTop = tester.getTopLeft(
        find.byKey(const ValueKey<String>('group-stats-paid-meera')),
      );
      expect(aliceTop.dy, lessThan(bobTop.dy));
      expect(bobTop.dy, lessThan(meeraTop.dy));
    });

    testWidgets('empty group shows exact empty copy and no charts', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedEmptyGroupFixture(db);
      await pumpStatsScreen(
        tester,
        db: db,
        catalog: catalog,
        groupId: 'g-empty',
        reducedMotion: true,
      );

      expect(find.byKey(const Key('group-stats-empty')), findsOneWidget);
      expect(
        find.text('No spending yet — add the first expense to see stats.'),
        findsOneWidget,
      );
      expect(find.byType(TeiloStatBar), findsNothing);
      expect(find.text('TOTAL SPENT'), findsNothing);
      expect(find.text('Stats'), findsOneWidget);
      expect(find.text('EUR ONLY'), findsOneWidget);
    });

    testWidgets('formats zero-decimal JPY and INR amounts with currency-only '
        'note', (tester) async {
      final db = openGroupsTestDb();
      await seedProfile(db, id: 'user-1', displayName: 'Alice');
      await seedProfile(db, id: 'kenji', displayName: 'Kenji');
      await seedProfile(db, id: 'meera', displayName: 'Meera');
      await seedGroup(db, id: 'g-jpy', name: 'Tokyo 2027', currency: 'JPY');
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
        payers: const <String, int>{'kenji': 36000},
        splits: const <String, int>{'user-1': 18000, 'kenji': 18000},
      );
      await pumpStatsScreen(
        tester,
        db: db,
        catalog: catalog,
        groupId: 'g-jpy',
        reducedMotion: true,
      );
      expect(find.text('JPY ONLY'), findsOneWidget);
      expect(find.text('¥36,000'), findsWidgets);
      expect(find.text('YOUR SHARE · ¥18,000'), findsOneWidget);
      expect(find.text('50%'), findsWidgets);
      expect(find.text('Lodging'), findsOneWidget);
      expect(
        find.text(
          'Every figure is in JPY, this group’s only currency. '
          'Teilo never converts between currencies.',
        ),
        findsOneWidget,
      );

      await seedGroup(db, id: 'g-inr', name: 'Goa · Nov 2026', currency: 'INR');
      await seedMember(db, groupId: 'g-inr', userId: 'user-1', role: 'owner');
      await seedMember(db, groupId: 'g-inr', userId: 'meera');
      await seedExpense(
        db,
        id: 'e-villa',
        groupId: 'g-inr',
        description: 'Beach villa',
        amountMinor: 120000,
        currency: 'INR',
        category: 'lodging',
        payers: const <String, int>{'user-1': 120000},
        splits: const <String, int>{'user-1': 60000, 'meera': 60000},
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await pumpStatsScreen(
        tester,
        db: db,
        catalog: catalog,
        groupId: 'g-inr',
        reducedMotion: true,
      );
      expect(find.text('INR ONLY'), findsOneWidget);
      expect(find.text('₹1,200.00'), findsWidgets);
      expect(find.text('YOUR SHARE · ₹600.00'), findsOneWidget);
      expect(
        find.text(
          'Every figure is in INR, this group’s only currency. '
          'Teilo never converts between currencies.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('all-zero data shows 0% and flat tracks without exceptions', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedProfile(db, id: 'user-1', displayName: 'Alice');
      await seedProfile(db, id: 'bob', displayName: 'Bob');
      await seedGroup(db, id: 'g-zero', name: 'Zero Group');
      await seedMember(db, groupId: 'g-zero', userId: 'user-1', role: 'owner');
      await seedMember(db, groupId: 'g-zero', userId: 'bob');
      await seedExpense(
        db,
        id: 'e-zero',
        groupId: 'g-zero',
        description: 'Zero',
        amountMinor: 0,
        category: 'food_drink',
        payers: const <String, int>{'user-1': 0},
        splits: const <String, int>{'user-1': 0, 'bob': 0},
      );
      await pumpStatsScreen(
        tester,
        db: db,
        catalog: catalog,
        groupId: 'g-zero',
        reducedMotion: true,
      );
      expect(tester.takeException(), isNull);
      expect(find.text('€0.00'), findsWidgets);
      expect(find.text('0%'), findsWidgets);
      expect(find.text('0 CATEGORIES'), findsOneWidget);
      expect(
        find.byKey(const Key('group-stats-category-food_drink')),
        findsNothing,
      );
      final bars = tester.widgetList<TeiloStatBar>(find.byType(TeiloStatBar));
      expect(bars, hasLength(2));
      for (final bar in bars) {
        expect(bar.value, 0);
        expect(bar.value.isNaN, isFalse);
      }
    });

    testWidgets('first paint renders final values and subsequent data '
        'changes tween over 640 ms', (tester) async {
      final db = openGroupsTestDb();
      await seedStatsFixture(db);
      await pumpStatsScreen(
        tester,
        db: db,
        catalog: catalog,
        groupId: 'g-stats',
      );

      expect(find.byKey(const Key('group-stats-total')), findsOneWidget);
      expect(find.text('€90.00'), findsOneWidget);
      final totalTween = tester.widget<TweenedNumber>(
        find.byKey(const Key('group-stats-total')),
      );
      expect(totalTween.value, 9000);

      // Add a new 3000 expense paid by Alice and split equally with Bob.
      await seedExpense(
        db,
        id: 'g-stats-extra',
        groupId: 'g-stats',
        description: 'Museum',
        amountMinor: 3000,
        category: 'entertainment',
        payers: const <String, int>{'user-1': 3000},
        splits: const <String, int>{'user-1': 1500, 'bob': 1500},
      );
      // Pump zero-time frames until the local stream delivers the new totals.
      for (var i = 0; i < 30; i++) {
        await tester.pump();
      }
      expect(find.byKey(const Key('group-stats-total')), findsOneWidget);
      // First rebuild keeps the previous value while the tween starts.
      expect(find.text('€120.00'), findsNothing);

      await tester.pump(TeiloMotion.count * 0.5);
      final mid = IntTween(
        begin: 9000,
        end: 12000,
      ).transform(TeiloMotion.countCurve.transform(0.5));
      expect(
        find.text(
          MoneyFormatter.format(
            Money(minorUnits: mid, currency: catalog.lookup('EUR')!),
          ),
        ),
        findsOneWidget,
      );
      expect(find.text('€120.00'), findsNothing);

      await tester.pump(TeiloMotion.count * 0.5);
      expect(find.text('€120.00'), findsOneWidget);
      expect(find.text('4 CATEGORIES'), findsOneWidget);
      expect(find.text('Entertainment'), findsOneWidget);
    });

    testWidgets('bar reveal animates 850 ms and settles to the target '
        'proportion', (tester) async {
      final db = openGroupsTestDb();
      await seedStatsFixture(db);
      await pumpStatsScreen(
        tester,
        db: db,
        catalog: catalog,
        groupId: 'g-stats',
        settle: false,
      );
      await tester.pump();

      final barFinder = find.byKey(
        const ValueKey<String>('group-stats-category-bar-groceries'),
      );
      Transform barTransform() {
        return tester.widget<Transform>(
          find.descendant(of: barFinder, matching: find.byType(Transform)),
        );
      }

      expect(barTransform().transform.entry(0, 0), closeTo(0, 0.001));
      await tester.pump(TeiloMotion.barGrowX * 0.5);
      final halfScale = barTransform().transform.entry(0, 0);
      expect(halfScale, greaterThan(0));
      expect(halfScale, lessThan(3000 / 4500));
      await tester.pump(TeiloMotion.barGrowX * 0.5);
      expect(barTransform().transform.entry(0, 0), closeTo(3000 / 4500, 0.001));
      expect(TeiloMotion.barGrowX, const Duration(milliseconds: 850));
    });

    testWidgets('reduced motion snaps values and bars immediately', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedStatsFixture(db);
      await pumpStatsScreen(
        tester,
        db: db,
        catalog: catalog,
        groupId: 'g-stats',
        reducedMotion: true,
        settle: false,
      );
      await tester.pump();

      expect(find.text('€90.00'), findsOneWidget);
      final barFinder = find.byKey(
        const ValueKey<String>('group-stats-category-bar-groceries'),
      );
      final transform = tester.widget<Transform>(
        find.descendant(of: barFinder, matching: find.byType(Transform)),
      );
      expect(transform.transform.entry(0, 0), closeTo(3000 / 4500, 0.001));

      await seedExpense(
        db,
        id: 'g-stats-extra',
        groupId: 'g-stats',
        description: 'Museum',
        amountMinor: 3000,
        category: 'entertainment',
        payers: const <String, int>{'user-1': 3000},
        splits: const <String, int>{'user-1': 1500, 'bob': 1500},
      );
      for (var i = 0; i < 30; i++) {
        await tester.pump();
      }
      expect(find.text('€120.00'), findsOneWidget);
    });

    testWidgets('renders at 200% text scale without overflow', (tester) async {
      final db = openGroupsTestDb();
      await seedStatsFixture(db);
      await pumpStatsScreen(
        tester,
        db: db,
        catalog: catalog,
        groupId: 'g-stats',
        reducedMotion: true,
        textScale: 2,
      );
      expect(find.byType(GroupStatsScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('route renders stats and back returns to the group', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedStatsFixture(db);
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedIn('user-1'),
        bootState: const BootState.readyAuthenticated(testAuthUser),
        database: db,
        reducedMotion: true,
      );
      harness.router.go('/groups/g-stats/stats');
      await tester.pumpAndSettle();
      expect(harness.path, '/groups/g-stats/stats');
      expect(find.byType(GroupStatsScreen), findsOneWidget);
      expect(find.text('€90.00'), findsOneWidget);

      await tester.tap(find.byKey(const Key('group-stats-back')));
      await tester.pumpAndSettle();
      expect(harness.path, '/groups/g-stats');
    });

    testWidgets('parseAppLink maps stats links to a typed target', (
      tester,
    ) async {
      final target = parseAppLink(Uri.parse('teilo://groups/g1/stats'));
      expect(target, const GroupStatsAppLinkTarget('g1'));
      expect(target.location, '/groups/g1/stats');
      expect(
        parseAppLink(Uri.parse('https://teilo.app/groups/g1/stats')).location,
        '/groups/g1/stats',
      );
    });
  });

  group('Group stats goldens', () {
    goldenTest(
      'group_stats_content',
      (context) =>
          goldenStatsHost(catalog: catalog, data: goldenStatsData(catalog)),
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
      'group_stats_content_scale200',
      (context) =>
          goldenStatsHost(catalog: catalog, data: goldenStatsData(catalog)),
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
      'group_stats_empty',
      (context) => goldenStatsHost(
        catalog: catalog,
        data: GroupStatsData(
          group: Group(
            id: 'g-empty',
            name: 'Porto Spring',
            currency: 'EUR',
            icon: '',
            color: 1,
            simplifyDebts: true,
            createdBy: 'user-1',
            serverVersion: 1,
            updatedAt: DateTime.utc(2026, 12, 19, 11),
            deleted: false,
          ),
          currency: catalog.lookup('EUR')!,
          currentUserId: 'user-1',
          profiles: const <String, Profile>{},
          memberIds: const <String>['user-1'],
          expenseCount: 0,
          totalMinor: 0,
          yourShareMinor: 0,
          yourSharePercent: 0,
          categories: const <GroupStatsCategoryTotal>[],
          paidBy: const <GroupStatsPaidByTotal>[],
        ),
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
  });
}
