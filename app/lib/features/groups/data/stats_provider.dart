import 'dart:async';

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show StreamProviderFamily;
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/database/providers.dart';
import 'package:teilo/core/ledger/balance_calculator.dart'
    show ExpenseLedgerRow;
import 'package:teilo/core/ledger/group_ledger.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/sync/sync_controller.dart' show syncUserIdProvider;
import 'package:teilo/features/groups/data/groups_repository.dart'
    show currencyCatalogProvider;

/// Canonical category display order used for deterministic stat tie-breaking.
const List<String> _categoryOrder = <String>[
  'general',
  'food_drink',
  'groceries',
  'transport',
  'lodging',
  'entertainment',
  'shopping',
  'utilities',
  'health',
  'travel',
  'fees',
  'other',
];

/// One category total in the Group stats read model.
@immutable
class GroupStatsCategoryTotal {
  /// Creates a category total for [category].
  const new({
    required this.category,
    required this.amountMinor,
    required this.percent,
    required this.barFraction,
  });

  /// Canonical server category key (`food_drink`, `groceries`, ...).
  final String category;

  /// Category total in group minor units.
  final int amountMinor;

  /// Rounded percentage of the group's total spending.
  final int percent;

  /// Bar fill fraction relative to the largest category (`0..1`).
  final double barFraction;
}

/// One active member's out-of-pocket total in the Group stats read model.
@immutable
class GroupStatsPaidByTotal {
  /// Creates a paid-by total for [userId].
  const new({
    required this.userId,
    required this.amountMinor,
    required this.percent,
    required this.barFraction,
  });

  /// Active member user id.
  final String userId;

  /// Total paid out of pocket in group minor units, summing all payers.
  final int amountMinor;

  /// Rounded percentage of the group's total spending.
  final int percent;

  /// Bar fill fraction relative to the largest payer (`0..1`).
  final double barFraction;
}

/// Locally computed Group stats read model for one group.
@immutable
class GroupStatsData {
  /// Creates a Group stats read model.
  const new({
    required this.group,
    required this.currency,
    required this.currentUserId,
    required this.profiles,
    required this.memberIds,
    required this.expenseCount,
    required this.totalMinor,
    required this.yourShareMinor,
    required this.yourSharePercent,
    required this.categories,
    required this.paidBy,
  });

  /// Group row.
  final Group group;

  /// Resolved group currency metadata.
  final Currency currency;

  /// Signed-in viewer user id.
  final String currentUserId;

  /// Cached non-deleted profiles keyed by user id.
  final Map<String, Profile> profiles;

  /// Active member ids in display order (viewer first when active).
  final List<String> memberIds;

  /// Number of non-deleted expenses in the group.
  final int expenseCount;

  /// Total of all non-deleted expenses in group minor units.
  final int totalMinor;

  /// Sum of the viewer's split amounts in group minor units.
  final int yourShareMinor;

  /// Rounded percentage of total spending represented by the viewer's share.
  final int yourSharePercent;

  /// Non-zero category totals sorted descending by amount.
  final List<GroupStatsCategoryTotal> categories;

  /// Active members' out-of-pocket totals sorted descending by amount.
  final List<GroupStatsPaidByTotal> paidBy;

  /// Whether the group has at least one non-deleted expense.
  bool get hasExpenses => expenseCount > 0;
}

/// Provider for the local-only Group stats read repository.
final Provider<StatsRepository> statsRepositoryProvider =
    Provider.autoDispose<StatsRepository>((ref) {
      return StatsRepository(
        ref.watch(appDatabaseProvider),
        ref.watch(syncUserIdProvider),
      );
    });

/// Watches computed Group stats for one group id.
final StreamProviderFamily<GroupStatsData?, String> groupStatsProvider =
    StreamProvider.autoDispose.family<GroupStatsData?, String>((
      ref,
      groupId,
    ) async* {
      final catalog = await ref.watch(currencyCatalogProvider.future);
      if (!ref.mounted) {
        return;
      }
      yield* ref.watch(statsRepositoryProvider).watchStats(groupId, catalog);
    });

/// Local-only reads for the Group stats screen (no network or settlements).
class StatsRepository {
  /// Creates a repository over the database and viewer id.
  new(this._db, this._userId);

  final AppDatabase _db;
  final String _userId;

  /// Watches the computed Group stats read model for [groupId].
  Stream<GroupStatsData?> watchStats(String groupId, CurrencyCatalog catalog) {
    return _combineLatest<GroupStatsData?>(
      <Stream<Object?>>[
        _db.groupsDao.watchGroup(groupId),
        _db.groupMembersDao.watchAllMemberships(groupId),
        _db.profilesDao.watchProfiles(),
        _db.expensesDao.watchExpenses(groupId),
        _db.select(_db.expensePayers).watch(),
        _db.select(_db.expenseSplits).watch(),
      ],
      (values) {
        return _buildStats(
          catalog: catalog,
          currentUserId: _userId,
          group: values[0] as Group?,
          memberships: values[1]! as List<GroupMember>,
          profiles: values[2]! as List<Profile>,
          expenses: values[3]! as List<Expense>,
          payers: values[4]! as List<ExpensePayer>,
          splits: values[5]! as List<ExpenseSplit>,
        );
      },
    );
  }

  GroupStatsData? _buildStats({
    required CurrencyCatalog catalog,
    required String currentUserId,
    required Group? group,
    required List<GroupMember> memberships,
    required List<Profile> profiles,
    required List<Expense> expenses,
    required List<ExpensePayer> payers,
    required List<ExpenseSplit> splits,
  }) {
    if (group == null) {
      return null;
    }
    final activeMembers =
        memberships.where((member) => member.leftAt == null).toList()..sort((
          first,
          second,
        ) {
          if (first.userId == currentUserId && second.userId != currentUserId) {
            return -1;
          }
          if (second.userId == currentUserId && first.userId != currentUserId) {
            return 1;
          }
          final byJoined = first.joinedAt.compareTo(second.joinedAt);
          if (byJoined != 0) {
            return byJoined;
          }
          return first.userId.compareTo(second.userId);
        });
    final memberIds = <String>[
      for (final member in activeMembers) member.userId,
    ];
    final profilesById = <String, Profile>{
      for (final profile in profiles)
        if (!profile.deleted) profile.id: profile,
    };
    final currency =
        catalog.lookup(group.currency) ??
        Currency(
          code: group.currency,
          name: group.currency,
          symbol: group.currency,
          exponent: 2,
        );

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

    // Share the ledger row representation with balances/detail so payer and
    // split maps are interpreted identically before aggregating stats.
    final ledger = GroupLedger(
      members: memberIds,
      expenses: <ExpenseLedgerRow>[
        for (final expense in liveExpenses)
          ExpenseLedgerRow(
            payers: payersByExpense[expense.id] ?? const <String, int>{},
            splits: splitsByExpense[expense.id] ?? const <String, int>{},
          ),
      ],
      currentUserId: currentUserId,
    );

    var totalMinor = 0;
    var yourShareMinor = 0;
    final categoryTotals = <String, int>{};
    final paidTotals = <String, int>{
      for (final memberId in memberIds) memberId: 0,
    };
    for (var index = 0; index < liveExpenses.length; index++) {
      final expense = liveExpenses[index];
      final row = ledger.expenses[index];
      totalMinor += expense.amountMinor;
      yourShareMinor += row.splits[currentUserId] ?? 0;
      if (expense.amountMinor > 0) {
        final category = _normalizeCategory(expense.category);
        categoryTotals[category] =
            (categoryTotals[category] ?? 0) + expense.amountMinor;
      }
      for (final entry in row.payers.entries) {
        if (!paidTotals.containsKey(entry.key) || entry.value <= 0) {
          continue;
        }
        paidTotals[entry.key] = paidTotals[entry.key]! + entry.value;
      }
    }

    final categoryEntries =
        categoryTotals.entries.where((entry) => entry.value > 0).toList()
          ..sort((first, second) {
            final byAmount = second.value.compareTo(first.value);
            if (byAmount != 0) {
              return byAmount;
            }
            return _categoryOrder
                .indexOf(first.key)
                .compareTo(_categoryOrder.indexOf(second.key));
          });
    final categoryMax = categoryEntries.isEmpty
        ? 0
        : categoryEntries.first.value;

    final memberOrder = <String, int>{
      for (var index = 0; index < memberIds.length; index++)
        memberIds[index]: index,
    };
    final paidEntries = memberIds.toList()
      ..sort((first, second) {
        final byAmount = paidTotals[second]!.compareTo(paidTotals[first]!);
        if (byAmount != 0) {
          return byAmount;
        }
        return memberOrder[first]!.compareTo(memberOrder[second]!);
      });
    final paidMax = paidEntries.isEmpty ? 0 : paidTotals[paidEntries.first]!;

    return GroupStatsData(
      group: group,
      currency: currency,
      currentUserId: currentUserId,
      profiles: Map<String, Profile>.unmodifiable(profilesById),
      memberIds: List<String>.unmodifiable(memberIds),
      expenseCount: liveExpenses.length,
      totalMinor: totalMinor,
      yourShareMinor: yourShareMinor,
      yourSharePercent: _statsPercent(yourShareMinor, totalMinor),
      categories: List<GroupStatsCategoryTotal>.unmodifiable(
        <GroupStatsCategoryTotal>[
          for (final entry in categoryEntries)
            GroupStatsCategoryTotal(
              category: entry.key,
              amountMinor: entry.value,
              percent: _statsPercent(entry.value, totalMinor),
              barFraction: _statsBarFraction(entry.value, categoryMax),
            ),
        ],
      ),
      paidBy: List<GroupStatsPaidByTotal>.unmodifiable(<GroupStatsPaidByTotal>[
        for (final userId in paidEntries)
          GroupStatsPaidByTotal(
            userId: userId,
            amountMinor: paidTotals[userId]!,
            percent: _statsPercent(paidTotals[userId]!, totalMinor),
            barFraction: _statsBarFraction(paidTotals[userId]!, paidMax),
          ),
      ]),
    );
  }
}

String _normalizeCategory(String raw) {
  final normalized = raw.trim().toLowerCase();
  return switch (normalized) {
    'food' || 'food_drink' => 'food_drink',
    'general' => 'general',
    'groceries' => 'groceries',
    'transport' => 'transport',
    'lodging' => 'lodging',
    'entertainment' => 'entertainment',
    'shopping' => 'shopping',
    'utilities' => 'utilities',
    'health' => 'health',
    'travel' => 'travel',
    'fees' => 'fees',
    _ => 'other',
  };
}

int _statsPercent(int value, int total) {
  if (value <= 0 || total <= 0) {
    return 0;
  }
  return (value * 100 + total ~/ 2) ~/ total;
}

double _statsBarFraction(int value, int max) {
  if (value <= 0 || max <= 0) {
    return 0;
  }
  final fraction = value / max;
  if (fraction.isNaN || fraction.isInfinite) {
    return 0;
  }
  return fraction.clamp(0, 1).toDouble();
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
