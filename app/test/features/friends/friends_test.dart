import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/app.dart' show teiloTheme;
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/database/providers.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/money/money.dart';
import 'package:teilo/core/money/money_formatter.dart';
import 'package:teilo/core/sync/sync_controller.dart';
import 'package:teilo/core/sync/sync_state.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/motion/flash.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/friends/data/friends_repository.dart';
import 'package:teilo/features/friends/presentation/friend_detail_screen.dart';
import 'package:teilo/features/friends/presentation/friends_screen.dart';
import 'package:teilo/features/groups/data/groups_repository.dart';
import 'package:teilo/features/groups/presentation/group_detail_screen.dart';
import 'package:teilo/features/groups/presentation/new_group_sheet.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

import '../../app/router_test_helpers.dart';
import '../../support/golden.dart';
import '../../support/pump.dart';
import '../groups/groups_test_helpers.dart';

/// Seeds synthetic profiles/groups used by Friends tests and goldens.
Future<void> seedFriendsFixture(AppDatabase db) async {
  await seedProfile(db, id: 'user-1', displayName: 'Alice');
  await seedProfile(db, id: 'bob', displayName: 'Bob');
  await seedProfile(db, id: 'kenji', displayName: 'Kenji');
  await seedProfile(db, id: 'meera', displayName: 'Meera');
  await seedProfile(db, id: 'priya', displayName: 'Priya');
  await seedProfile(db, id: 'zoe', displayName: 'Zoe');
  await seedProfile(db, id: 'removed', displayName: 'Removed');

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
  await seedMember(
    db,
    groupId: 'g-eur',
    userId: 'removed',
    leftAt: DateTime.utc(2026, 12, 5),
  );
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

  await seedGroup(
    db,
    id: 'g-porto',
    name: 'Porto Weekend',
    icon: 'food',
    updatedAt: DateTime.utc(2026, 12, 18, 8),
  );
  await seedMember(db, groupId: 'g-porto', userId: 'user-1', role: 'owner');
  await seedMember(db, groupId: 'g-porto', userId: 'bob');
  await seedExpense(
    db,
    id: 'e-tram',
    groupId: 'g-porto',
    description: 'Tram 28 tickets',
    amountMinor: 1800,
    category: 'transport',
    expenseDate: '2026-12-18',
    payers: const <String, int>{'user-1': 1800},
    splits: const <String, int>{'user-1': 900, 'bob': 900},
    updatedAt: DateTime.utc(2026, 12, 18, 9),
  );

  await seedGroup(
    db,
    id: 'g-tokyo',
    name: 'Tokyo 2027',
    currency: 'JPY',
    icon: 'mountain',
    updatedAt: DateTime.utc(2026, 11, 28, 8),
  );
  await seedMember(db, groupId: 'g-tokyo', userId: 'user-1', role: 'owner');
  await seedMember(db, groupId: 'g-tokyo', userId: 'bob');
  await seedMember(db, groupId: 'g-tokyo', userId: 'kenji');
  await seedExpense(
    db,
    id: 'e-ryokan',
    groupId: 'g-tokyo',
    description: 'Ryokan deposit',
    amountMinor: 18000,
    currency: 'JPY',
    category: 'lodging',
    expenseDate: '2026-11-28',
    payers: const <String, int>{'user-1': 18000},
    splits: const <String, int>{'user-1': 9000, 'bob': 9000},
    updatedAt: DateTime.utc(2026, 11, 28, 9),
  );
  await seedExpense(
    db,
    id: 'e-museum',
    groupId: 'g-tokyo',
    description: 'Museum tickets',
    amountMinor: 2000,
    currency: 'JPY',
    category: 'entertainment',
    expenseDate: '2026-11-27',
    payers: const <String, int>{'kenji': 2000},
    splits: const <String, int>{'user-1': 1000, 'kenji': 1000},
    createdBy: 'kenji',
    updatedAt: DateTime.utc(2026, 11, 27, 9),
  );

  await seedGroup(
    db,
    id: 'g-goa',
    name: 'Goa · Nov 2026',
    currency: 'INR',
    color: 3,
    updatedAt: DateTime.utc(2026, 11, 22, 8),
  );
  await seedMember(db, groupId: 'g-goa', userId: 'user-1', role: 'owner');
  await seedMember(db, groupId: 'g-goa', userId: 'meera');
  await seedMember(db, groupId: 'g-goa', userId: 'priya');
  await seedExpense(
    db,
    id: 'e-villa',
    groupId: 'g-goa',
    description: 'Beach villa',
    amountMinor: 120000,
    currency: 'INR',
    category: 'lodging',
    expenseDate: '2026-11-14',
    payers: const <String, int>{'user-1': 120000},
    splits: const <String, int>{
      'user-1': 40000,
      'meera': 40000,
      'priya': 40000,
    },
    updatedAt: DateTime.utc(2026, 11, 14, 9),
  );
  await seedSettlement(
    db,
    id: 's-meera',
    groupId: 'g-goa',
    fromUserId: 'meera',
    toUserId: 'user-1',
    amountMinor: 40000,
    currency: 'INR',
    settlementDate: '2026-11-21',
    updatedAt: DateTime.utc(2026, 11, 21, 9),
  );
  await seedSettlement(
    db,
    id: 's-priya',
    groupId: 'g-goa',
    fromUserId: 'priya',
    toUserId: 'user-1',
    amountMinor: 40000,
    currency: 'INR',
    settlementDate: '2026-11-21',
    updatedAt: DateTime.utc(2026, 11, 21, 10),
  );

  // Left group the signed-in user no longer belongs to.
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
    role: 'owner',
    leftAt: DateTime.utc(2026, 11, 30),
  );
  await seedMember(db, groupId: 'g-left', userId: 'meera');
  await seedMember(db, groupId: 'g-left', userId: 'zoe');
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

  // Deleted group should not contribute names or balances.
  await seedGroup(
    db,
    id: 'g-deleted',
    name: 'Deleted Trip',
    updatedAt: DateTime.utc(2026, 12, 17, 8),
    deleted: true,
  );
  await seedMember(db, groupId: 'g-deleted', userId: 'user-1', role: 'owner');
  await seedMember(db, groupId: 'g-deleted', userId: 'meera');
  await seedExpense(
    db,
    id: 'e-old',
    groupId: 'g-deleted',
    description: 'Old tickets',
    amountMinor: 1000,
    category: 'general',
    expenseDate: '2026-12-17',
    payers: const <String, int>{'user-1': 1000},
    splits: const <String, int>{'meera': 1000},
    updatedAt: DateTime.utc(2026, 12, 17, 9),
  );
}

ProviderContainer _friendsContainer(AppDatabase db, CurrencyCatalog catalog) {
  return ProviderContainer(
    overrides: groupsOverrides(
      db: db,
      catalog: catalog,
      clock: testGroupsClock(),
    ),
  );
}

Future<void> _waitUntil(bool Function() predicate) async {
  for (var attempt = 0; attempt < 300; attempt++) {
    if (predicate()) {
      return;
    }
    await Future<void>.delayed(const Duration(milliseconds: 2));
  }
  fail('Timed out waiting for provider state');
}

Future<void> _pumpFriendsScreen(
  WidgetTester tester, {
  required AppDatabase db,
  required CurrencyCatalog catalog,
  TargetPlatform platform = TargetPlatform.iOS,
  bool reducedMotion = true,
  double textScale = 1,
}) async {
  final container = _friendsContainer(db, catalog);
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
        child: const FriendsScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _pumpFriendDetailScreen(
  WidgetTester tester, {
  required AppDatabase db,
  required CurrencyCatalog catalog,
  required String userId,
  TargetPlatform platform = TargetPlatform.iOS,
  bool reducedMotion = true,
  double textScale = 1,
}) async {
  final container = _friendsContainer(db, catalog);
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
        child: FriendDetailScreen(userId: userId),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

FriendCurrencyBalance _goldenBalance(
  CurrencyCatalog catalog,
  String code,
  int minor,
) {
  final currency = catalog.lookup(code)!;
  return FriendCurrencyBalance(
    currencyCode: code,
    currency: currency,
    netMinor: minor,
    formattedSigned: MoneyFormatter.formatSigned(
      Money(minorUnits: minor, currency: currency),
      locale: 'en_US',
    ),
    formattedAbsolute: MoneyFormatter.format(
      Money(minorUnits: minor.abs(), currency: currency),
      locale: 'en_US',
    ),
  );
}

GroupRowData _goldenGroupRow(
  CurrencyCatalog catalog, {
  required String id,
  required String name,
  required String currencyCode,
  required int netMinor,
  required String balanceFormatted,
  String icon = '',
  int color = 1,
}) {
  final currency = catalog.lookup(currencyCode)!;
  return GroupRowData(
    id: id,
    name: name,
    currencyCode: currencyCode,
    currency: currency,
    icon: icon,
    color: color,
    netMinor: netMinor,
    balanceFormatted: balanceFormatted,
    hasRows: true,
    settled: netMinor == 0,
    memberCount: 3,
    latestActivityLine:
        'You paid $balanceFormatted for Dinner at Time Out Market',
    dateLabel: 'Today',
    metaLine: '$currencyCode · 3 members · Today',
    lastActivityDate: '2026-12-19',
    pending: false,
    updatedAt: DateTime.utc(2026, 12, 19, 8),
  );
}

FriendsData _goldenFriendsData(CurrencyCatalog catalog) {
  return FriendsData(
    friends: <FriendRowData>[
      FriendRowData(
        userId: 'bob',
        displayName: 'Bob',
        avatarColor: 1,
        sharedGroupNames: const <String>[
          'Lisbon Weekend',
          'Porto Weekend',
          'Tokyo 2027',
        ],
        balances: <FriendCurrencyBalance>[
          _goldenBalance(catalog, 'EUR', 3200),
          _goldenBalance(catalog, 'JPY', 9000),
        ],
      ),
      FriendRowData(
        userId: 'kenji',
        displayName: 'Kenji',
        avatarColor: 2,
        sharedGroupNames: const <String>['Tokyo 2027'],
        balances: <FriendCurrencyBalance>[
          _goldenBalance(catalog, 'JPY', -8200),
        ],
      ),
      FriendRowData(
        userId: 'meera',
        displayName: 'Meera',
        avatarColor: 3,
        sharedGroupNames: const <String>['Tokyo 2027', 'Goa · Nov 2026'],
        balances: <FriendCurrencyBalance>[_goldenBalance(catalog, 'JPY', 3800)],
      ),
      FriendRowData(
        userId: 'priya',
        displayName: 'Priya',
        avatarColor: 4,
        sharedGroupNames: const <String>['Flat 12B', 'Goa · Nov 2026'],
        balances: <FriendCurrencyBalance>[_goldenBalance(catalog, 'GBP', 0)],
      ),
    ],
  );
}

FriendDetailData _goldenFriendDetail(
  CurrencyCatalog catalog, {
  bool settled = false,
}) {
  return FriendDetailData(
    userId: settled ? 'priya' : 'bob',
    displayName: settled ? 'Priya' : 'Bob',
    avatarColor: settled ? 4 : 1,
    sharedGroups: <GroupRowData>[
      _goldenGroupRow(
        catalog,
        id: settled ? 'g-goa' : 'g-eur',
        name: settled ? 'Goa · Nov 2026' : 'Lisbon Weekend',
        currencyCode: settled ? 'INR' : 'EUR',
        netMinor: settled ? 0 : 3000,
        balanceFormatted: settled ? '₹0.00' : '€30.00',
        icon: settled ? '' : 'plane',
        color: settled ? 3 : 0,
      ),
    ],
    balances: settled
        ? <FriendCurrencyBalance>[_goldenBalance(catalog, 'INR', 0)]
        : <FriendCurrencyBalance>[
            _goldenBalance(catalog, 'EUR', 3200),
            _goldenBalance(catalog, 'JPY', -3050),
          ],
  );
}

Widget _goldenFriendsHost(FriendsData data) {
  return ProviderScope(
    overrides: <Override>[
      friendsProvider.overrideWithValue(AsyncValue<FriendsData>.data(data)),
    ],
    child: const FriendsScreen(),
  );
}

Widget _goldenFriendDetailHost(FriendDetailData data) {
  return ProviderScope(
    overrides: <Override>[
      friendDetailProvider(data.userId)
          .overrideWithValue(AsyncValue<FriendDetailData>.data(data)),
    ],
    child: FriendDetailScreen(userId: data.userId),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CurrencyCatalog catalog;
  setUpAll(() async {
    catalog = await CurrencyCatalog.fromAsset();
  });

  group('friendsProvider and friendDetailProvider', () {
    test(
      'aggregates pairwise balances per currency without cross-currency sums',
      () async {
        final db = openGroupsTestDb();
        await seedFriendsFixture(db);
        final container = _friendsContainer(db, catalog);
        addTearDown(container.dispose);
        final friendsSub = container.listen(friendsProvider, (_, _) {});
        addTearDown(friendsSub.close);
        final bobSub = container.listen(friendDetailProvider('bob'), (_, _) {});
        addTearDown(bobSub.close);

        final data = await container.read(friendsProvider.future);
        expect(data.friends.map((friend) => friend.userId).toList(), <String>[
          'bob',
          'kenji',
          'meera',
          'priya',
        ]);
        expect(data.isEmpty, isFalse);

        final bob = data.friends.firstWhere((friend) => friend.userId == 'bob');
        expect(bob.displayName, 'Bob');
        expect(bob.sharedGroupNames, <String>[
          'Lisbon Weekend',
          'Porto Weekend',
          'Tokyo 2027',
        ]);
        expect(
          bob.balances.map((balance) => balance.currencyCode).toList(),
          <String>['EUR', 'JPY'],
        );
        expect(bob.balances.map((balance) => balance.netMinor).toList(), <int>[
          2400,
          9000,
        ]);
        expect(
          bob.balances.map((balance) => balance.formattedSigned).toList(),
          <String>['+€24.00', '+¥9,000'],
        );
        expect(
          bob.balances.map((balance) => balance.formattedAbsolute).toList(),
          <String>['€24.00', '¥9,000'],
        );
        expect(bob.openBalances, hasLength(2));
        expect(bob.settled, isFalse);

        final kenji = data.friends.firstWhere(
          (friend) => friend.userId == 'kenji',
        );
        expect(kenji.sharedGroupNames, <String>['Tokyo 2027']);
        expect(kenji.balances.single.netMinor, -1000);
        expect(kenji.balances.single.formattedSigned, '−¥1,000');
        expect(kenji.balances.single.formattedAbsolute, '¥1,000');
        expect(kenji.settled, isFalse);

        final meera = data.friends.firstWhere(
          (friend) => friend.userId == 'meera',
        );
        expect(meera.sharedGroupNames, <String>[
          'Lisbon Weekend',
          'Goa · Nov 2026',
        ]);
        expect(
          meera.balances.map((balance) => balance.currencyCode).toList(),
          <String>['EUR', 'INR'],
        );
        expect(
          meera.balances.map((balance) => balance.netMinor).toList(),
          <int>[1500, 0],
        );
        expect(meera.balances.last.formattedSigned, '₹0.00');
        expect(
          meera.openBalances.map((balance) => balance.currencyCode),
          <String>['EUR'],
        );
        expect(meera.settled, isFalse);

        final priya = data.friends.firstWhere(
          (friend) => friend.userId == 'priya',
        );
        expect(priya.sharedGroupNames, <String>['Goa · Nov 2026']);
        expect(priya.balances.single.currencyCode, 'INR');
        expect(priya.balances.single.netMinor, 0);
        expect(priya.openBalances, isEmpty);
        expect(priya.settled, isTrue);

        // Left groups, deleted groups and departed memberships never surface.
        expect(
          data.friends.map((friend) => friend.userId),
          isNot(containsAll(<String>['zoe', 'removed'])),
        );
        expect(meera.sharedGroupNames, isNot(contains('Barcelona 2025')));
        expect(meera.sharedGroupNames, isNot(contains('Deleted Trip')));

        // Never combine two currencies into a single money figure.
        for (final friend in data.friends) {
          for (final balance in friend.balances) {
            final symbols = <String>[
              '€',
              '£',
              '¥',
              '₹',
            ].where(balance.formattedSigned.contains).length;
            expect(symbols, lessThanOrEqualTo(1));
          }
        }

        final bobDetail = await container.read(
          friendDetailProvider('bob').future,
        );
        expect(bobDetail.displayName, 'Bob');
        expect(bobDetail.sharedGroupCount, 3);
        expect(
          bobDetail.sharedGroups.map((group) => group.id).toList(),
          <String>['g-eur', 'g-porto', 'g-tokyo'],
        );
        expect(
          bobDetail.sharedGroups.map((group) => group.netMinor).toList(),
          <int>[3000, 900, 8000],
        );
        expect(bobDetail.balances.map((balance) => balance.netMinor), <int>[
          2400,
          9000,
        ]);
        expect(bobDetail.hasOpenBalance, isTrue);
      },
    );

    test('detail shows per-currency rows including settled currencies and '
        'all-square empty state', () async {
      final db = openGroupsTestDb();
      await seedFriendsFixture(db);
      final container = _friendsContainer(db, catalog);
      addTearDown(container.dispose);
      final subs = <ProviderSubscription<Object?>>[
        container.listen(friendsProvider, (_, _) {}),
        container.listen(friendDetailProvider('meera'), (_, _) {}),
        container.listen(friendDetailProvider('priya'), (_, _) {}),
        container.listen(friendDetailProvider('zoe'), (_, _) {}),
        container.listen(friendDetailProvider('u-unknown'), (_, _) {}),
      ];
      addTearDown(() {
        for (final sub in subs) {
          sub.close();
        }
      });

      final meera = await container.read(friendDetailProvider('meera').future);
      expect(meera.hasOpenBalance, isTrue);
      expect(meera.balances.map((balance) => balance.currencyCode), <String>[
        'EUR',
        'INR',
      ]);
      expect(meera.balances.last.netMinor, 0);
      expect(meera.sharedGroups.map((group) => group.id), <String>[
        'g-eur',
        'g-goa',
      ]);
      expect(meera.sharedGroups.last.settled, isTrue);

      final priya = await container.read(friendDetailProvider('priya').future);
      expect(priya.hasOpenBalance, isFalse);
      expect(priya.balances.single.netMinor, 0);
      expect(priya.sharedGroups.map((group) => group.id), <String>['g-goa']);

      final zoe = await container.read(friendDetailProvider('zoe').future);
      expect(zoe.displayName, 'Someone');
      expect(zoe.avatarColor, isNull);
      expect(zoe.sharedGroups, isEmpty);
      expect(zoe.balances, isEmpty);
      expect(zoe.hasOpenBalance, isFalse);

      final unknown = await container.read(
        friendDetailProvider('u-unknown').future,
      );
      expect(unknown.displayName, 'Someone');
      expect(unknown.avatarColor, isNull);
      expect(unknown.sharedGroups, isEmpty);
      expect(unknown.balances, isEmpty);
      expect(unknown.hasOpenBalance, isFalse);
    });

    test('reacts when the signed-in user leaves a shared group', () async {
      final db = openGroupsTestDb();
      await seedFriendsFixture(db);
      final container = _friendsContainer(db, catalog);
      addTearDown(container.dispose);
      final sub = container.listen(friendsProvider, (_, _) {});
      addTearDown(sub.close);

      var data = await container.read(friendsProvider.future);
      expect(
        data.friends
            .firstWhere((friend) => friend.userId == 'bob')
            .balances
            .first
            .netMinor,
        2400,
      );

      await db.groupMembersDao.markLeft(
        'g-eur',
        'user-1',
        leftAt: DateTime.utc(2026, 12, 19, 10),
      );
      for (var attempt = 0; attempt < 200; attempt++) {
        data = container.read(friendsProvider).value ?? data;
        final bob = data.friends.firstWhere((friend) => friend.userId == 'bob');
        final meera = data.friends.where((friend) => friend.userId == 'meera');
        if (bob.balances.first.netMinor == 900 && meera.isNotEmpty) {
          if (meera.first.settled) {
            break;
          }
        }
        await Future<void>.delayed(const Duration(milliseconds: 2));
      }

      final bob = data.friends.firstWhere((friend) => friend.userId == 'bob');
      expect(bob.sharedGroupNames, <String>['Porto Weekend', 'Tokyo 2027']);
      expect(bob.balances.first.netMinor, 900);
      final meera = data.friends.firstWhere(
        (friend) => friend.userId == 'meera',
      );
      expect(meera.sharedGroupNames, <String>['Goa · Nov 2026']);
      expect(meera.settled, isTrue);
    });

    test('reacts when a friend departs or is removed', () async {
      final db = openGroupsTestDb();
      await seedFriendsFixture(db);
      final container = _friendsContainer(db, catalog);
      addTearDown(container.dispose);
      final friendsSub = container.listen(friendsProvider, (_, _) {});
      addTearDown(friendsSub.close);
      final bobSub = container.listen(friendDetailProvider('bob'), (_, _) {});
      addTearDown(bobSub.close);
      final meeraSub = container.listen(
        friendDetailProvider('meera'),
        (_, _) {},
      );
      addTearDown(meeraSub.close);

      await container.read(friendsProvider.future);
      await container.read(friendDetailProvider('bob').future);
      await container.read(friendDetailProvider('meera').future);

      await db.groupMembersDao.markLeft(
        'g-eur',
        'bob',
        leftAt: DateTime.utc(2026, 12, 19, 10),
      );
      await _waitUntil(() {
        final friends = container.read(friendsProvider).value;
        final detail = container.read(friendDetailProvider('bob')).value;
        if (friends == null || detail == null) {
          return false;
        }
        final bob = friends.friends.where((f) => f.userId == 'bob').firstOrNull;
        return bob != null &&
            bob.balances.first.netMinor == 900 &&
            detail.sharedGroups.length == 2;
      });
      final bob = container
          .read(friendsProvider)
          .value!
          .friends
          .firstWhere((friend) => friend.userId == 'bob');
      expect(bob.sharedGroupNames, <String>['Porto Weekend', 'Tokyo 2027']);
      expect(bob.balances.first.netMinor, 900);
      final bobDetail = container.read(friendDetailProvider('bob')).value!;
      expect(bobDetail.sharedGroups.map((group) => group.id), <String>[
        'g-porto',
        'g-tokyo',
      ]);

      await db.groupMembersDao.markLeft(
        'g-eur',
        'meera',
        leftAt: DateTime.utc(2026, 12, 19, 11),
      );
      await db.groupMembersDao.markLeft(
        'g-goa',
        'meera',
        leftAt: DateTime.utc(2026, 12, 19, 11),
      );
      await _waitUntil(() {
        final friends = container.read(friendsProvider).value;
        final detail = container.read(friendDetailProvider('meera')).value;
        return friends != null &&
            friends.friends.every((friend) => friend.userId != 'meera') &&
            detail != null &&
            detail.displayName == 'Someone' &&
            detail.sharedGroups.isEmpty;
      });
      final meeraDetail = container.read(friendDetailProvider('meera')).value!;
      expect(meeraDetail.balances, isEmpty);
      expect(meeraDetail.avatarColor, isNull);
    });

    test('reacts when a shared group is soft-deleted', () async {
      final db = openGroupsTestDb();
      await seedFriendsFixture(db);
      final container = _friendsContainer(db, catalog);
      addTearDown(container.dispose);
      final friendsSub = container.listen(friendsProvider, (_, _) {});
      addTearDown(friendsSub.close);
      final bobSub = container.listen(friendDetailProvider('bob'), (_, _) {});
      addTearDown(bobSub.close);

      await container.read(friendsProvider.future);
      await container.read(friendDetailProvider('bob').future);

      await db.groupsDao.softDeleteGroup(
        'g-porto',
        serverVersion: 2,
        updatedAt: DateTime.utc(2026, 12, 19, 10),
      );
      await _waitUntil(() {
        final friends = container.read(friendsProvider).value;
        final detail = container.read(friendDetailProvider('bob')).value;
        if (friends == null || detail == null) {
          return false;
        }
        final bob = friends.friends.where((f) => f.userId == 'bob').firstOrNull;
        return bob != null &&
            bob.balances.first.netMinor == 1500 &&
            detail.sharedGroups.length == 2;
      });
      final bob = container
          .read(friendsProvider)
          .value!
          .friends
          .firstWhere((friend) => friend.userId == 'bob');
      expect(bob.sharedGroupNames, <String>['Lisbon Weekend', 'Tokyo 2027']);
      expect(bob.balances.first.netMinor, 1500);
      final detail = container.read(friendDetailProvider('bob')).value!;
      expect(detail.sharedGroups.map((group) => group.id), <String>[
        'g-eur',
        'g-tokyo',
      ]);
    });

    test(
      'cancels positive and negative same-currency balances across groups',
      () async {
        final db = openGroupsTestDb();
        await seedProfile(db, id: 'user-1', displayName: 'Alice');
        await seedProfile(db, id: 'bob', displayName: 'Bob');
        await seedGroup(
          db,
          id: 'g-garden',
          name: 'Garden',
          updatedAt: DateTime.utc(2026, 12, 19, 8),
        );
        await seedMember(
          db,
          groupId: 'g-garden',
          userId: 'user-1',
          role: 'owner',
        );
        await seedMember(db, groupId: 'g-garden', userId: 'bob');
        await seedExpense(
          db,
          id: 'e-garden',
          groupId: 'g-garden',
          description: 'Garden tools',
          amountMinor: 1000,
          payers: const <String, int>{'user-1': 1000},
          splits: const <String, int>{'bob': 1000},
        );
        await seedGroup(
          db,
          id: 'g-cafe',
          name: 'Cafe',
          updatedAt: DateTime.utc(2026, 12, 18, 8),
        );
        await seedMember(
          db,
          groupId: 'g-cafe',
          userId: 'user-1',
          role: 'owner',
        );
        await seedMember(db, groupId: 'g-cafe', userId: 'bob');
        await seedExpense(
          db,
          id: 'e-cafe',
          groupId: 'g-cafe',
          description: 'Coffee',
          amountMinor: 400,
          expenseDate: '2026-12-18',
          payers: const <String, int>{'bob': 400},
          splits: const <String, int>{'user-1': 400},
        );

        final container = _friendsContainer(db, catalog);
        addTearDown(container.dispose);
        final friendsSub = container.listen(friendsProvider, (_, _) {});
        addTearDown(friendsSub.close);
        final detailSub = container.listen(
          friendDetailProvider('bob'),
          (_, _) {},
        );
        addTearDown(detailSub.close);

        final data = await container.read(friendsProvider.future);
        final bob = data.friends.single;
        expect(bob.sharedGroupNames, <String>['Garden', 'Cafe']);
        expect(bob.balances, hasLength(1));
        expect(bob.balances.single.currencyCode, 'EUR');
        expect(bob.balances.single.netMinor, 600);
        expect(bob.balances.single.formattedSigned, '+€6.00');
        expect(bob.balances.single.formattedAbsolute, '€6.00');

        final detail = await container.read(friendDetailProvider('bob').future);
        expect(detail.hasOpenBalance, isTrue);
        expect(detail.balances.single.netMinor, 600);
        expect(detail.sharedGroups, hasLength(2));
      },
    );

    test(
      'autoDispose friends providers tolerate disposal while catalog loads',
      () async {
        final errors = <Object>[];
        await runZonedGuarded(
          () async {
            final db = openGroupsTestDb();
            final catalogCompleter = Completer<CurrencyCatalog>();
            final container = ProviderContainer(
              overrides: <Override>[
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
            final friendsSub = container.listen(friendsProvider, (_, _) {});
            final detailSub = container.listen(
              friendDetailProvider('bob'),
              (_, _) {},
            );
            await Future<void>.delayed(Duration.zero);
            friendsSub.close();
            detailSub.close();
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
  });

  group('FriendsScreen', () {
    testWidgets('renders header, search, per-currency chips and rows', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedFriendsFixture(db);
      await _pumpFriendsScreen(tester, db: db, catalog: catalog);

      expect(find.byType(FriendsScreen), findsOneWidget);
      expect(find.byKey(const Key('friends-screen')), findsOneWidget);
      expect(find.text('PEOPLE YOU SHARE GROUPS WITH'), findsOneWidget);
      expect(find.text('Friends'), findsOneWidget);
      expect(find.byKey(const Key('friends-search')), findsOneWidget);
      expect(find.text('YOUR FRIENDS · 04'), findsOneWidget);
      expect(find.text('PER CURRENCY'), findsOneWidget);
      expect(find.byKey(const Key('friends-note')), findsOneWidget);
      expect(
        find.text(
          'One chip per currency: positive means they owe you. Tap a '
          'person for their shared groups. To settle up, open the group '
          'the balance belongs to.',
        ),
        findsOneWidget,
      );

      expect(find.text('Bob'), findsOneWidget);
      expect(
        find.text('LISBON WEEKEND · PORTO WEEKEND · TOKYO 2027'),
        findsOneWidget,
      );
      expect(find.text('Kenji'), findsOneWidget);
      expect(find.text('TOKYO 2027'), findsOneWidget);
      expect(find.text('Meera'), findsOneWidget);
      expect(find.text('LISBON WEEKEND · GOA · NOV 2026'), findsOneWidget);
      expect(find.text('Priya'), findsOneWidget);
      expect(find.text('GOA · NOV 2026'), findsOneWidget);

      expect(find.text('+€24.00'), findsOneWidget);
      expect(find.text('+¥9,000'), findsOneWidget);
      expect(find.text('−¥1,000'), findsOneWidget);
      expect(find.text('+€15.00'), findsOneWidget);
      expect(find.text('Settled'), findsOneWidget);
      expect(find.byType(TeiloBalanceChip), findsNWidgets(5));

      final chips = tester
          .widgetList<TeiloBalanceChip>(find.byType(TeiloBalanceChip))
          .toList();
      expect(
        chips.where((chip) => chip.tone == TeiloTone.acid).map((c) => c.text),
        <String>['+€24.00', '+¥9,000', '+€15.00'],
      );
      expect(
        chips.where((chip) => chip.tone == TeiloTone.rose).map((c) => c.text),
        <String>['−¥1,000'],
      );
      expect(
        chips.where((chip) => chip.tone == TeiloTone.code).map((c) => c.text),
        <String>['Settled'],
      );

      // Left, deleted and removed memberships never appear.
      expect(find.text('Barcelona 2025'), findsNothing);
      expect(find.text('Zoe'), findsNothing);
      expect(find.text('Removed'), findsNothing);

      // No cross-currency totals in any text widget.
      final texts = tester
          .widgetList<Text>(find.byType(Text))
          .map((text) => text.data ?? text.textSpan?.toPlainText() ?? '')
          .toList();
      for (final value in texts) {
        final symbols = <String>[
          '€',
          '£',
          '¥',
          '₹',
        ].where(value.contains).length;
        expect(symbols, lessThanOrEqualTo(1), reason: value);
      }

      // No add or settle actions on Friends.
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(find.byType(TeiloCta), findsNothing);
      expect(find.text('Settle up'), findsNothing);
      expect(find.text('Add expense'), findsNothing);
      expect(find.byKey(const Key('group-fab')), findsNothing);
    });

    testWidgets('search filters live, handles no-match and blank queries', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedFriendsFixture(db);
      await _pumpFriendsScreen(tester, db: db, catalog: catalog);

      final field = find.descendant(
        of: find.byKey(const Key('friends-search')),
        matching: find.byType(TextField),
      );
      await tester.enterText(field, '  KEN ');
      await tester.pumpAndSettle();
      expect(find.text('Kenji'), findsOneWidget);
      expect(find.text('Bob'), findsNothing);
      expect(find.text('Meera'), findsNothing);
      expect(find.text('Priya'), findsNothing);
      expect(find.text('YOUR FRIENDS · 04'), findsOneWidget);

      await tester.enterText(field, 'zzz');
      await tester.pumpAndSettle();
      expect(find.text('Nobody matches “zzz”'), findsOneWidget);
      expect(find.byKey(const Key('friends-no-matches')), findsOneWidget);
      expect(find.text('Kenji'), findsNothing);
      expect(find.text('YOUR FRIENDS · 04'), findsNothing);

      await tester.enterText(field, '   ');
      await tester.pumpAndSettle();
      expect(find.text('Bob'), findsOneWidget);
      expect(find.text('Priya'), findsOneWidget);
      expect(find.text('Nobody matches'), findsNothing);
      expect(find.text('YOUR FRIENDS · 04'), findsOneWidget);

      await tester.enterText(field, 'bob');
      await tester.pumpAndSettle();
      expect(find.text('Bob'), findsOneWidget);
      expect(find.byKey(const Key('teilo-search-clear')), findsOneWidget);
      await tester.tap(find.byKey(const Key('teilo-search-clear')));
      await tester.pumpAndSettle();
      expect(find.text('Bob'), findsOneWidget);
      expect(find.text('Priya'), findsOneWidget);
      expect(find.byKey(const Key('teilo-search-clear')), findsNothing);
    });

    testWidgets('empty state shows CTA and opens the New group sheet', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await _pumpFriendsScreen(tester, db: db, catalog: catalog);

      expect(find.text('Friends'), findsOneWidget);
      expect(find.text('NO FRIENDS YET'), findsOneWidget);
      expect(
        find.text(
          'Friends are everyone you share an active group with. Create a '
          'group and invite someone to get started.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('friends-empty-cta')), findsOneWidget);
      expect(find.text('YOUR FRIENDS ·'), findsNothing);
      expect(find.byKey(const Key('friends-note')), findsOneWidget);

      await tester.tap(find.byKey(const Key('friends-empty-cta')));
      await tester.pumpAndSettle();
      expect(find.byType(NewGroupSheet), findsOneWidget);
      expect(find.text('New group'), findsOneWidget);
    });

    testWidgets('rows and money figures expose semantic labels', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedFriendsFixture(db);
      await _pumpFriendsScreen(tester, db: db, catalog: catalog);

      expect(
        find.bySemanticsLabel(
          'Bob, owes you €24.00 in EUR; owes you ¥9,000 in JPY',
        ),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Kenji, you owe ¥1,000 in JPY'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('Priya, settled'), findsOneWidget);
    });

    testWidgets('renders multi-chip rows at 200% text scale without overflow', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedFriendsFixture(db);
      await _pumpFriendsScreen(tester, db: db, catalog: catalog, textScale: 2);
      expect(find.byType(FriendsScreen), findsOneWidget);
      expect(tester.takeException(), isNull);

      final screenWidth = tester.getSize(find.byType(FriendsScreen)).width;
      expect(find.byType(TeiloBalanceChip), findsNWidgets(5));
      final bobChips = find.descendant(
        of: find.byKey(const ValueKey<String>('friend-row-bob')),
        matching: find.byType(TeiloBalanceChip),
      );
      expect(bobChips, findsNWidgets(2));
      final firstChip = tester.getRect(bobChips.at(0));
      final secondChip = tester.getRect(bobChips.at(1));
      expect(firstChip.width, greaterThan(0));
      expect(secondChip.width, greaterThan(0));
      expect(
        firstChip.height,
        greaterThanOrEqualTo(TeiloComponentMetrics.chipHeight),
      );
      expect(
        secondChip.height,
        greaterThanOrEqualTo(TeiloComponentMetrics.chipHeight),
      );
      expect(firstChip.left, greaterThanOrEqualTo(0));
      expect(firstChip.right, lessThanOrEqualTo(screenWidth));
      expect(secondChip.left, greaterThanOrEqualTo(0));
      expect(secondChip.right, lessThanOrEqualTo(screenWidth));
      expect(secondChip.top, greaterThanOrEqualTo(firstChip.bottom));
      final bobRow = tester.getRect(
        find.byKey(const ValueKey<String>('friend-row-bob')),
      );
      final stackHeight = (secondChip.top - firstChip.top) + secondChip.height;
      expect(bobRow.height, greaterThanOrEqualTo(stackHeight));
      expect(secondChip.bottom, lessThanOrEqualTo(bobRow.bottom));
      expect(find.text('+¥9,000'), findsOneWidget);
    });
  });

  group('FriendDetailScreen', () {
    testWidgets('renders profile, per-currency balances and shared groups', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedFriendsFixture(db);
      await _pumpFriendDetailScreen(
        tester,
        db: db,
        catalog: catalog,
        userId: 'bob',
      );

      expect(find.byType(FriendDetailScreen), findsOneWidget);
      expect(find.byKey(const Key('friend-detail-screen')), findsOneWidget);
      expect(find.byKey(const Key('friend-detail-back')), findsOneWidget);
      expect(find.text('FRIEND'), findsOneWidget);
      expect(find.byKey(const Key('friend-detail-profile')), findsOneWidget);
      expect(find.text('Bob'), findsOneWidget);
      expect(find.text('3 SHARED GROUPS'), findsNWidgets(2));
      expect(find.text('PAIRWISE BALANCES'), findsOneWidget);
      expect(find.text('PER CURRENCY'), findsOneWidget);

      expect(
        find.byKey(const ValueKey<String>('friend-balance-row-EUR')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('friend-balance-row-JPY')),
        findsOneWidget,
      );
      expect(find.text('EUR'), findsOneWidget);
      expect(find.text('Euro'), findsOneWidget);
      expect(find.text('OWES YOU'), findsNWidgets(2));
      expect(find.text('+€24.00'), findsOneWidget);
      expect(find.text('JPY'), findsOneWidget);
      expect(find.text('Japanese Yen'), findsOneWidget);
      expect(find.text('+¥9,000'), findsOneWidget);

      expect(find.byKey(const Key('friend-detail-note')), findsOneWidget);
      expect(
        find.text(
          'One row per currency. Nothing is combined across currencies. '
          'To add an expense or settle up, open one of the shared groups.',
        ),
        findsOneWidget,
      );
      expect(find.text('SHARED GROUPS'), findsOneWidget);
      expect(find.text('3 SHARED GROUPS'), findsNWidgets(2));

      expect(find.text('Lisbon Weekend'), findsOneWidget);
      expect(find.text('Porto Weekend'), findsOneWidget);
      expect(find.text('Tokyo 2027'), findsOneWidget);
      expect(find.text('€30.00'), findsOneWidget);
      expect(find.text('€9.00'), findsOneWidget);
      expect(find.text('¥8,000'), findsOneWidget);
      expect(find.text('Barcelona 2025'), findsNothing);

      // No add or settle actions here either.
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(find.byType(TeiloCta), findsNothing);
      expect(find.text('Settle up'), findsNothing);
      expect(find.text('Add expense'), findsNothing);
      expect(find.byType(TeiloKey), findsOneWidget); // back key only

      // Without a router, back safely uses Navigator.maybePop.
      await tester.tap(find.byKey(const Key('friend-detail-back')));
      await tester.pumpAndSettle();
      expect(find.byType(FriendDetailScreen), findsOneWidget);
    });

    testWidgets('negative and settled currency rows render signed states', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedFriendsFixture(db);
      await _pumpFriendDetailScreen(
        tester,
        db: db,
        catalog: catalog,
        userId: 'meera',
      );

      expect(find.text('Meera'), findsOneWidget);
      expect(find.text('2 SHARED GROUPS'), findsNWidgets(2));
      expect(find.text('Euro'), findsOneWidget);
      expect(find.text('OWES YOU'), findsOneWidget);
      expect(find.text('+€15.00'), findsOneWidget);
      expect(find.text('Indian Rupee'), findsOneWidget);
      expect(find.text('SETTLED'), findsOneWidget);
      expect(find.text('₹0.00'), findsOneWidget);
      expect(find.text('Goa · Nov 2026'), findsOneWidget);
      expect(find.text('Barcelona 2025'), findsNothing);

      await _pumpFriendDetailScreen(
        tester,
        db: db,
        catalog: catalog,
        userId: 'kenji',
      );
      expect(find.text('Kenji'), findsOneWidget);
      expect(find.text('Japanese Yen'), findsOneWidget);
      expect(find.text('YOU OWE'), findsOneWidget);
      expect(find.text('−¥1,000'), findsOneWidget);
    });

    testWidgets('all-square friend shows No open balance empty card', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedFriendsFixture(db);
      await _pumpFriendDetailScreen(
        tester,
        db: db,
        catalog: catalog,
        userId: 'priya',
      );

      expect(find.byKey(const Key('friend-detail-empty')), findsOneWidget);
      expect(find.text('NO OPEN BALANCE'), findsOneWidget);
      expect(
        find.text(
          'You are all square with Priya across every shared currency.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('friend-detail-balances')), findsNothing);
      expect(find.text('PAIRWISE BALANCES'), findsOneWidget);
      expect(find.byKey(const Key('friend-detail-note')), findsOneWidget);
      expect(find.text('Goa · Nov 2026'), findsOneWidget);
      expect(find.text('Settled'), findsOneWidget);
    });

    testWidgets('balance rows expose currency, meaning and amount semantics', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedFriendsFixture(db);
      await _pumpFriendDetailScreen(
        tester,
        db: db,
        catalog: catalog,
        userId: 'bob',
      );

      expect(
        find.bySemanticsLabel('EUR, Euro, Owes you, +€24.00'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('JPY, Japanese Yen, Owes you, +¥9,000'),
        findsOneWidget,
      );
    });

    testWidgets('suppresses pending group markers and flash on shared groups', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedFriendsFixture(db);
      await seedPendingGroup(db, groupId: 'g-eur');
      await _pumpFriendDetailScreen(
        tester,
        db: db,
        catalog: catalog,
        userId: 'bob',
      );

      final row = find.byKey(const ValueKey<String>('friend-group-row-g-eur'));
      expect(row, findsOneWidget);
      expect(find.text('Syncing · '), findsNothing);
      expect(
        find.descendant(of: row, matching: find.byType(FlashOnChange)),
        findsNothing,
      );
      expect(
        find.descendant(of: row, matching: find.text('Lisbon Weekend')),
        findsOneWidget,
      );
    });

    testWidgets('renders per-currency rows at 200% text scale', (tester) async {
      final db = openGroupsTestDb();
      await seedFriendsFixture(db);
      await _pumpFriendDetailScreen(
        tester,
        db: db,
        catalog: catalog,
        userId: 'bob',
        textScale: 2,
      );
      expect(find.byType(FriendDetailScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
      final screenWidth = tester.getSize(find.byType(FriendDetailScreen)).width;
      for (final code in <String>['EUR', 'JPY']) {
        final row = tester.getRect(
          find.byKey(ValueKey<String>('friend-balance-row-$code')),
        );
        expect(row.width, greaterThan(0));
        expect(row.left, greaterThanOrEqualTo(0));
        expect(row.right, lessThanOrEqualTo(screenWidth));
      }
      expect(find.text('+€24.00'), findsOneWidget);
      expect(find.text('+¥9,000'), findsOneWidget);
    });
  });

  group('Friends navigation', () {
    testWidgets('tapping a friend opens detail and a shared group', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedFriendsFixture(db);
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedIn('user-1'),
        bootState: const BootState.readyAuthenticated(testAuthUser),
        database: db,
      );

      expect(harness.path, '/groups');
      harness.router.go('/friends');
      await tester.pumpAndSettle();
      expect(harness.path, '/friends');
      expect(find.byType(FriendsScreen), findsOneWidget);
      expect(find.text('Bob'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey<String>('friend-row-bob')));
      await tester.pumpAndSettle();
      expect(harness.path, '/friends/bob');
      expect(find.byType(FriendDetailScreen), findsOneWidget);
      expect(find.text('Bob'), findsOneWidget);

      await tester.tap(find.byKey(const Key('friend-detail-back')));
      await tester.pumpAndSettle();
      expect(harness.path, '/friends');
      expect(find.byType(FriendsScreen), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey<String>('friend-row-bob')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Lisbon Weekend'));
      await tester.tap(
        find.byKey(const ValueKey<String>('friend-group-row-g-eur')),
      );
      await tester.pumpAndSettle();
      expect(harness.path, '/groups/g-eur');
      expect(find.byType(GroupDetailScreen), findsOneWidget);
    });

    testWidgets('deep link to an unknown friend renders a safe empty detail', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedFriendsFixture(db);
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedIn('user-1'),
        bootState: const BootState.readyAuthenticated(testAuthUser),
        database: db,
      );

      harness.router.go('/friends/zoe');
      await tester.pumpAndSettle();
      expect(harness.path, '/friends/zoe');
      expect(find.byType(FriendDetailScreen), findsOneWidget);
      expect(find.byKey(const Key('friend-detail-screen')), findsOneWidget);
      expect(find.text('NO OPEN BALANCE'), findsOneWidget);
      expect(find.text('Someone'), findsOneWidget);
      expect(find.text('0 SHARED GROUPS'), findsNWidgets(2));
      expect(find.text('Zoe'), findsNothing);
      expect(find.text('Barcelona 2025'), findsNothing);
      expect(find.text('Lisbon Weekend'), findsNothing);
      expect(find.text('Goa · Nov 2026'), findsNothing);
      expect(find.textContaining('€'), findsNothing);
      expect(find.textContaining('¥'), findsNothing);
      final avatars = tester.widgetList<TeiloAvatar>(find.byType(TeiloAvatar));
      expect(avatars.single.tone, TeiloTone.dim);
      expect(avatars.single.initials, 'SO');
    });

    testWidgets('deep-linked friend detail back falls back to Friends', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedFriendsFixture(db);
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedIn('user-1'),
        bootState: const BootState.readyAuthenticated(testAuthUser),
        database: db,
      );

      harness.router.go('/friends/bob');
      await tester.pumpAndSettle();
      expect(harness.path, '/friends/bob');
      expect(find.byType(FriendDetailScreen), findsOneWidget);

      await tester.tap(find.byKey(const Key('friend-detail-back')));
      await tester.pumpAndSettle();
      expect(harness.path, '/friends');
      expect(find.byType(FriendsScreen), findsOneWidget);
    });

    testWidgets('stackless friend detail back routes to Friends', (
      tester,
    ) async {
      final router = GoRouter(
        initialLocation: '/friends/bob',
        routes: <RouteBase>[
          GoRoute(
            path: '/friends',
            builder: (context, state) => const FriendsScreen(),
          ),
          GoRoute(
            path: '/friends/:userId',
            builder: (context, state) =>
                FriendDetailScreen(userId: state.pathParameters['userId']!),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            friendsProvider.overrideWithValue(
              const AsyncValue<FriendsData>.data(
                FriendsData(friends: <FriendRowData>[]),
              ),
            ),
            friendDetailProvider('bob').overrideWithValue(
              AsyncValue<FriendDetailData>.data(_goldenFriendDetail(catalog)),
            ),
          ],
          child: MaterialApp.router(
            debugShowCheckedModeBanner: false,
            theme: teiloTheme(),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: const <Locale>[Locale('en')],
            locale: const Locale('en'),
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(FriendDetailScreen), findsOneWidget);
      expect(router.canPop(), isFalse);

      await tester.tap(find.byKey(const Key('friend-detail-back')));
      await tester.pumpAndSettle();
      expect(router.routerDelegate.currentConfiguration.uri.path, '/friends');
      expect(find.byType(FriendsScreen), findsOneWidget);
    });
  });

  group('Friends goldens', () {
    const platforms = <TargetPlatform>[
      TargetPlatform.iOS,
      TargetPlatform.android,
    ];

    goldenTest(
      'friends_content',
      (context) => _goldenFriendsHost(_goldenFriendsData(catalog)),
      platforms: platforms,
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) async {
        await tester.pumpAndSettle();
      },
    );

    goldenTest(
      'friends_content_scale200',
      (context) => _goldenFriendsHost(_goldenFriendsData(catalog)),
      platforms: platforms,
      textScale: 2,
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) async {
        await tester.pumpAndSettle();
      },
    );

    goldenTest(
      'friends_empty',
      (context) =>
          _goldenFriendsHost(const FriendsData(friends: <FriendRowData>[])),
      platforms: platforms,
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) async {
        await tester.pumpAndSettle();
      },
    );

    goldenTest(
      'friends_no_match',
      (context) => _goldenFriendsHost(_goldenFriendsData(catalog)),
      platforms: platforms,
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) async {
        final field = find.descendant(
          of: find.byKey(const Key('friends-search')),
          matching: find.byType(TextField),
        );
        await tester.enterText(field, 'zzz');
        await tester.pumpAndSettle();
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
      },
    );

    goldenTest(
      'friend_detail_content',
      (context) => _goldenFriendDetailHost(_goldenFriendDetail(catalog)),
      platforms: platforms,
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) async {
        await tester.pumpAndSettle();
      },
    );

    goldenTest(
      'friend_detail_content_scale200',
      (context) => _goldenFriendDetailHost(_goldenFriendDetail(catalog)),
      platforms: platforms,
      textScale: 2,
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) async {
        await tester.pumpAndSettle();
      },
    );

    goldenTest(
      'friend_detail_empty',
      (context) =>
          _goldenFriendDetailHost(_goldenFriendDetail(catalog, settled: true)),
      platforms: platforms,
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) async {
        await tester.pumpAndSettle();
      },
    );
  });
}
