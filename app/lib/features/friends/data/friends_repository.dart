import 'dart:async';
import 'dart:collection';
import 'dart:ui' show Locale;

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show StreamProviderFamily;
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/database/providers.dart';
import 'package:teilo/core/ledger/balance_calculator.dart';
import 'package:teilo/core/ledger/group_ledger.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/money/money.dart';
import 'package:teilo/core/money/money_formatter.dart';
import 'package:teilo/core/sync/sync_controller.dart' show syncUserIdProvider;
import 'package:teilo/features/groups/data/groups_repository.dart'
    show
        GroupRowData,
        GroupsList,
        GroupsRepository,
        currencyCatalogProvider,
        groupsRepositoryProvider;
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Pairwise balance for one friend in a single currency.
@immutable
class FriendCurrencyBalance {
  /// Creates a per-currency friend balance.
  const new({
    required this.currencyCode,
    required this.currency,
    required this.netMinor,
    required this.formattedSigned,
    required this.formattedAbsolute,
  });

  /// ISO 4217 currency code for this balance row.
  final String currencyCode;

  /// Resolved currency metadata from the pinned fixture.
  final Currency currency;

  /// Signed minor units; positive means the friend owes you.
  final int netMinor;

  /// Signed formatted amount (`+€32.00`, `−¥3,050`, or `€0.00`).
  final String formattedSigned;

  /// Unsigned formatted magnitude used by accessibility labels.
  final String formattedAbsolute;

  /// Whether the friend owes the signed-in user in this currency.
  bool get owedToYou => netMinor > 0;

  /// Whether the signed-in user owes the friend in this currency.
  bool get youOwe => netMinor < 0;

  /// Whether this currency balances to zero across shared groups.
  bool get settled => netMinor == 0;
}

/// One friend row on the Friends tab.
@immutable
class FriendRowData {
  /// Creates a friend row read model.
  const new({
    required this.userId,
    required this.displayName,
    required this.avatarColor,
    required this.sharedGroupNames,
    required this.balances,
  });

  /// Friend user id.
  final String userId;

  /// Display name from the cached profile, or the localized fallback.
  final String displayName;

  /// Deterministic avatar colour index from the profile, when known.
  final int? avatarColor;

  /// Active shared group names in Groups home order.
  final List<String> sharedGroupNames;

  /// Per-currency balances in first-encountered currency order.
  final List<FriendCurrencyBalance> balances;

  /// Non-zero currency balances shown as chips.
  List<FriendCurrencyBalance> get openBalances {
    return List<FriendCurrencyBalance>.unmodifiable(
      balances.where((balance) => balance.netMinor != 0),
    );
  }

  /// Whether every shared currency balance nets to zero.
  bool get settled => balances.every((balance) => balance.netMinor == 0);
}

/// Friends tab snapshot with sorted friend rows.
@immutable
class FriendsData {
  /// Creates a Friends tab snapshot.
  const new({required this.friends});

  /// Friend rows sorted by live currency count then display name.
  final List<FriendRowData> friends;

  /// Whether the signed-in user shares no active group with anyone.
  bool get isEmpty => friends.isEmpty;
}

/// Friend detail read model with pairwise balances and shared groups.
@immutable
class FriendDetailData {
  /// Creates a friend detail read model.
  const new({
    required this.userId,
    required this.displayName,
    required this.avatarColor,
    required this.sharedGroups,
    required this.balances,
  });

  /// Friend user id.
  final String userId;

  /// Display name from the cached profile, or the localized fallback.
  final String displayName;

  /// Deterministic avatar colour index from the profile, when known.
  final int? avatarColor;

  /// Active shared groups in Groups home open-then-settled order.
  final List<GroupRowData> sharedGroups;

  /// Per-currency balances across all active shared groups.
  final List<FriendCurrencyBalance> balances;

  /// Whether at least one currency balance is non-zero.
  bool get hasOpenBalance {
    return balances.any((balance) => balance.netMinor != 0);
  }

  /// Number of active shared groups.
  int get sharedGroupCount => sharedGroups.length;
}

/// Provides the Friends read repository wired to Drift and group read models.
final Provider<FriendsRepository> friendsRepositoryProvider =
    Provider.autoDispose<FriendsRepository>((ref) {
      return FriendsRepository(
        db: ref.watch(appDatabaseProvider),
        userId: ref.watch(syncUserIdProvider),
        groupsRepository: ref.watch(groupsRepositoryProvider),
      );
    });

/// Watches the Friends tab read model across shared active groups.
final StreamProvider<FriendsData> friendsProvider =
    StreamProvider.autoDispose<FriendsData>((ref) async* {
      final repository = ref.watch(friendsRepositoryProvider);
      final catalog = await ref.watch(currencyCatalogProvider.future);
      if (!ref.mounted) {
        return;
      }
      yield* repository.watchFriends(catalog);
    });

/// Watches the Friend detail read model for one user id.
final StreamProviderFamily<FriendDetailData, String> friendDetailProvider =
    StreamProvider.autoDispose.family<FriendDetailData, String>((
      ref,
      userId,
    ) async* {
      final repository = ref.watch(friendsRepositoryProvider);
      final catalog = await ref.watch(currencyCatalogProvider.future);
      if (!ref.mounted) {
        return;
      }
      yield* repository.watchFriendDetail(userId, catalog);
    });

/// Local-only watchers for per-currency pairwise friend balances.
class FriendsRepository {
  /// Creates a repository over Drift and the shared group read repository.
  new({
    required this._db,
    required this._userId,
    required this._groupsRepository,
  });

  final AppDatabase _db;
  final String _userId;
  final GroupsRepository _groupsRepository;

  /// Watches the sorted Friends tab snapshot.
  Stream<FriendsData> watchFriends(CurrencyCatalog catalog) {
    return _watchSnapshot(catalog).map((snapshot) => snapshot.friends);
  }

  /// Watches the Friend detail model for [userId].
  Stream<FriendDetailData> watchFriendDetail(
    String userId,
    CurrencyCatalog catalog,
  ) {
    return _watchSnapshot(catalog)
        .map((snapshot) => snapshot.detailFor(userId));
  }

  Stream<_FriendsSnapshot> _watchSnapshot(CurrencyCatalog catalog) {
    final groupsStream = _groupsRepository.watchGroupsList(catalog);
    final membersStream = _db.select(_db.groupMembers).watch();
    final profilesStream = _db.profilesDao.watchProfiles();
    final expensesStream = (_db.select(
      _db.expenses,
    )..where((row) => row.deleted.equals(false))).watch();
    final payersStream = _db.select(_db.expensePayers).watch();
    final splitsStream = _db.select(_db.expenseSplits).watch();
    final settlementsStream = (_db.select(
      _db.settlements,
    )..where((row) => row.deleted.equals(false))).watch();

    return _combineLatest<_FriendsSnapshot>(
      <Stream<Object?>>[
        groupsStream,
        membersStream,
        profilesStream,
        expensesStream,
        payersStream,
        splitsStream,
        settlementsStream,
      ],
      (values) => _buildSnapshot(
        catalog: catalog,
        groupsList: values[0]! as GroupsList,
        memberships: values[1]! as List<GroupMember>,
        profiles: values[2]! as List<Profile>,
        expenses: values[3]! as List<Expense>,
        payers: values[4]! as List<ExpensePayer>,
        splits: values[5]! as List<ExpenseSplit>,
        settlements: values[6]! as List<Settlement>,
      ),
    );
  }

  _FriendsSnapshot _buildSnapshot({
    required CurrencyCatalog catalog,
    required GroupsList groupsList,
    required List<GroupMember> memberships,
    required List<Profile> profiles,
    required List<Expense> expenses,
    required List<ExpensePayer> payers,
    required List<ExpenseSplit> splits,
    required List<Settlement> settlements,
  }) {
    final l10n = lookupAppLocalizations(const Locale('en'));
    final groupRows = <GroupRowData>[
      ...groupsList.openGroups,
      ...groupsList.settledGroups,
    ];
    final profilesById = <String, Profile>{
      for (final profile in profiles)
        if (!profile.deleted) profile.id: profile,
    };

    final membersByGroup = <String, List<GroupMember>>{};
    for (final membership in memberships) {
      if (membership.leftAt != null) {
        continue;
      }
      membersByGroup
          .putIfAbsent(membership.groupId, () => <GroupMember>[])
          .add(membership);
    }
    for (final members in membersByGroup.values) {
      members.sort((first, second) {
        final byJoined = first.joinedAt.compareTo(second.joinedAt);
        if (byJoined != 0) {
          return byJoined;
        }
        return first.userId.compareTo(second.userId);
      });
    }

    final liveExpenses = <Expense>[
      for (final expense in expenses)
        if (!expense.deleted) expense,
    ];
    final expenseIds = <String>{for (final expense in liveExpenses) expense.id};
    final payersByExpense = <String, Map<String, int>>{};
    for (final payer in payers) {
      if (!expenseIds.contains(payer.expenseId)) {
        continue;
      }
      payersByExpense.putIfAbsent(
        payer.expenseId,
        () => <String, int>{},
      )[payer.userId] = payer.amountMinor;
    }
    final splitsByExpense = <String, Map<String, int>>{};
    for (final split in splits) {
      if (!expenseIds.contains(split.expenseId)) {
        continue;
      }
      splitsByExpense.putIfAbsent(
        split.expenseId,
        () => <String, int>{},
      )[split.userId] = split.amountMinor;
    }
    final expensesByGroup = <String, List<Expense>>{};
    for (final expense in liveExpenses) {
      expensesByGroup
          .putIfAbsent(expense.groupId, () => <Expense>[])
          .add(expense);
    }
    final settlementsByGroup = <String, List<Settlement>>{};
    for (final settlement in settlements) {
      if (settlement.deleted) {
        continue;
      }
      settlementsByGroup
          .putIfAbsent(settlement.groupId, () => <Settlement>[])
          .add(settlement);
    }

    final accumulators = <String, _FriendAccumulator>{};
    for (final groupRow in groupRows) {
      final activeMembers =
          membersByGroup[groupRow.id] ?? const <GroupMember>[];
      final activeIds = <String>[
        for (final member in activeMembers) member.userId,
      ];
      final groupExpenses = expensesByGroup[groupRow.id] ?? const <Expense>[];
      final groupSettlements =
          settlementsByGroup[groupRow.id] ?? const <Settlement>[];
      final ledger = GroupLedger(
        members: activeIds,
        expenses: <ExpenseLedgerRow>[
          for (final expense in groupExpenses)
            ExpenseLedgerRow(
              payers: payersByExpense[expense.id] ?? const <String, int>{},
              splits: splitsByExpense[expense.id] ?? const <String, int>{},
            ),
        ],
        settlements: <SettlementRow>[
          for (final settlement in groupSettlements)
            SettlementRow(
              from: settlement.fromUserId,
              to: settlement.toUserId,
              amountMinor: settlement.amountMinor,
            ),
        ],
        currentUserId: _userId,
      );
      final currency = _resolveCurrency(catalog, groupRow.currencyCode);
      for (final member in activeMembers) {
        if (member.userId == _userId) {
          continue;
        }
        final key = PairKey(_userId, member.userId);
        final edge = ledger.pairwiseEdges[key] ?? 0;
        final friendOwesYou = key.a == member.userId ? edge : -edge;
        final accumulator =
            accumulators.putIfAbsent(
                member.userId,
                () => _FriendAccumulator(
                  userId: member.userId,
                  profile: profilesById[member.userId],
                ),
              )
              ..sharedGroupIds.add(groupRow.id)
              ..sharedGroupNames.add(groupRow.name)
              ..currencyOrder.add(groupRow.currencyCode)
              ..currencyByCode.putIfAbsent(
                groupRow.currencyCode,
                () => currency,
              );
        accumulator.balanceMinorByCurrency[groupRow.currencyCode] =
            (accumulator.balanceMinorByCurrency[groupRow.currencyCode] ?? 0) +
            friendOwesYou;
      }
    }

    final friends = <FriendRowData>[];
    final details = <String, FriendDetailData>{};
    for (final accumulator in accumulators.values) {
      final balances = <FriendCurrencyBalance>[
        for (final code in accumulator.currencyOrder)
          _balanceFor(
            code: code,
            currency: accumulator.currencyByCode[code]!,
            netMinor: accumulator.balanceMinorByCurrency[code] ?? 0,
          ),
      ];
      final profile = accumulator.profile;
      final displayName = profile != null && profile.displayName.isNotEmpty
          ? profile.displayName
          : l10n.groupsUnknownMember;
      final friend = FriendRowData(
        userId: accumulator.userId,
        displayName: displayName,
        avatarColor: profile?.avatarColor,
        sharedGroupNames: List<String>.unmodifiable(
          accumulator.sharedGroupNames,
        ),
        balances: List<FriendCurrencyBalance>.unmodifiable(balances),
      );
      friends.add(friend);
      details[friend.userId] = FriendDetailData(
        userId: friend.userId,
        displayName: friend.displayName,
        avatarColor: friend.avatarColor,
        sharedGroups: List<GroupRowData>.unmodifiable(<GroupRowData>[
          for (final row in groupRows)
            if (accumulator.sharedGroupIds.contains(row.id)) row,
        ]),
        balances: friend.balances,
      );
    }
    friends.sort((first, second) {
      final firstLive = first.balances
          .where((balance) => balance.netMinor != 0)
          .length;
      final secondLive = second.balances
          .where((balance) => balance.netMinor != 0)
          .length;
      final byLive = secondLive.compareTo(firstLive);
      if (byLive != 0) {
        return byLive;
      }
      final byName = first.displayName.toLowerCase().compareTo(
        second.displayName.toLowerCase(),
      );
      if (byName != 0) {
        return byName;
      }
      final byExact = first.displayName.compareTo(second.displayName);
      if (byExact != 0) {
        return byExact;
      }
      return first.userId.compareTo(second.userId);
    });

    return _FriendsSnapshot(
      friends: FriendsData(friends: List<FriendRowData>.unmodifiable(friends)),
      details: Map<String, FriendDetailData>.unmodifiable(details),
      profilesById: Map<String, Profile>.unmodifiable(profilesById),
      unknownName: l10n.groupsUnknownMember,
    );
  }

  FriendCurrencyBalance _balanceFor({
    required String code,
    required Currency currency,
    required int netMinor,
  }) {
    final signed = Money(minorUnits: netMinor, currency: currency);
    return FriendCurrencyBalance(
      currencyCode: code,
      currency: currency,
      netMinor: netMinor,
      formattedSigned: MoneyFormatter.formatSigned(signed, locale: 'en_US'),
      formattedAbsolute: MoneyFormatter.format(
        Money(minorUnits: netMinor.abs(), currency: currency),
        locale: 'en_US',
      ),
    );
  }
}

Currency _resolveCurrency(CurrencyCatalog catalog, String code) {
  return catalog.lookup(code) ??
      Currency(code: code, name: code, symbol: code, exponent: 2);
}

class _FriendAccumulator {
  new({required this.userId, required this.profile});

  final String userId;
  final Profile? profile;
  final LinkedHashSet<String> sharedGroupIds = LinkedHashSet<String>();
  final List<String> sharedGroupNames = <String>[];
  final LinkedHashSet<String> currencyOrder = LinkedHashSet<String>();
  final Map<String, Currency> currencyByCode = <String, Currency>{};
  final Map<String, int> balanceMinorByCurrency = <String, int>{};
}

class _FriendsSnapshot {
  const new({
    required this.friends,
    required this.details,
    required this.profilesById,
    required this.unknownName,
  });

  final FriendsData friends;
  final Map<String, FriendDetailData> details;
  final Map<String, Profile> profilesById;
  final String unknownName;

  FriendDetailData detailFor(String userId) {
    final existing = details[userId];
    if (existing != null) {
      return existing;
    }
    final profile = profilesById[userId];
    final displayName = profile != null && profile.displayName.isNotEmpty
        ? profile.displayName
        : unknownName;
    return FriendDetailData(
      userId: userId,
      displayName: displayName,
      avatarColor: profile?.avatarColor,
      sharedGroups: const <GroupRowData>[],
      balances: const <FriendCurrencyBalance>[],
    );
  }
}

Stream<T> _combineLatest<T>(
  List<Stream<Object?>> streams,
  T Function(List<Object?> values) combine,
) {
  late StreamController<T> controller;
  final latest = List<Object?>.filled(streams.length, null);
  final hasValue = List<bool>.filled(streams.length, false);
  final subscriptions = <StreamSubscription<Object?>>[];
  var doneCount = 0;

  controller = StreamController<T>(
    onListen: () {
      for (var index = 0; index < streams.length; index++) {
        subscriptions.add(
          streams[index].listen(
            (value) {
              latest[index] = value;
              hasValue[index] = true;
              if (hasValue.every((ready) => ready)) {
                controller.add(combine(List<Object?>.of(latest)));
              }
            },
            onError: controller.addError,
            onDone: () {
              doneCount++;
              if (doneCount == streams.length) {
                unawaited(controller.close());
              }
            },
          ),
        );
      }
    },
    onCancel: () async {
      for (final subscription in subscriptions) {
        await subscription.cancel();
      }
    },
  );
  return controller.stream;
}
