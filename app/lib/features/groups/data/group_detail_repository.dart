import 'dart:async';

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show NotifierProviderFamily;
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/database/providers.dart';
import 'package:teilo/core/ledger/balance_calculator.dart';
import 'package:teilo/core/ledger/group_ledger.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/sync/sync_applier.dart';
import 'package:teilo/core/sync/sync_controller.dart';
import 'package:teilo/features/groups/data/groups_repository.dart'
    show currencyCatalogProvider;
import 'package:teilo/l10n/generated/app_localizations.dart';

export '../../expenses/data/expenses_repository.dart'
    show
        ExpenseDaySection,
        GroupExpenseRowData,
        filterExpenseRows,
        groupExpenseRowsByLocalDay,
        groupExpensesProvider;

/// Watches the pending outbox snapshot used for row pending markers.
final StreamProvider<PendingOutboxSnapshot> pendingOutboxProvider =
    StreamProvider.autoDispose<PendingOutboxSnapshot>((ref) {
      final db = ref.watch(appDatabaseProvider);
      return db.outboxDao.watchAll().map(PendingOutboxSnapshot.fromRows);
    });

/// Group detail read model with ledger balances, members and profiles.
@immutable
class GroupDetailData {
  /// Creates a group detail read model.
  const new({
    required this.group,
    required this.members,
    required this.ownMembership,
    required this.profiles,
    required this.currency,
    required this.ledger,
    required this.netMinor,
    required this.peopleWhoOweYou,
    required this.hasRows,
    required this.currentUserId,
  });

  /// Group row.
  final Group group;

  /// Signed-in viewer user id.
  final String currentUserId;

  /// Members shown in the header, including the left viewer for left groups.
  final List<GroupMember> members;

  /// Signed-in user's membership row, including a left row when present.
  final GroupMember? ownMembership;

  /// Cached profiles keyed by user id.
  final Map<String, Profile> profiles;

  /// Resolved group currency metadata.
  final Currency currency;

  /// Group ledger over active members, expenses and settlements.
  final GroupLedger ledger;

  /// Signed-in user's net balance in group minor units.
  final int netMinor;

  /// Number of other members with a direct positive obligation to the viewer.
  final int peopleWhoOweYou;

  /// Whether the group has any expense or settlement rows.
  final bool hasRows;

  /// Whether the signed-in user has an active (not left) membership row.
  bool get isActiveMember =>
      ownMembership != null && ownMembership!.leftAt == null;

  /// Whether the group is read-only because the user left or is absent.
  bool get left => !isActiveMember;

  /// Signed-in user's membership role when active, otherwise `member`.
  String get role => isActiveMember ? ownMembership!.role : 'member';

  /// Whether the signed-in user owns the group.
  bool get isOwner => isActiveMember && role == 'owner';

  /// Number of members shown in the header.
  int get memberCount => members.length;
}

/// Loading/error/ready state for the group detail read model.
@immutable
class GroupDetailState {
  /// Creates a group detail state.
  const new({this.data, this.loading = false, this.error = false});

  /// Ready group detail data, or `null` while unknown or loading.
  final GroupDetailData? data;

  /// Whether an unknown group snapshot refresh is in flight.
  final bool loading;

  /// Whether an unknown group snapshot refresh failed.
  final bool error;

  /// Whether the unknown group snapshot is loading.
  bool get isLoading => data == null && loading;

  /// Whether the unknown group snapshot failed and can be retried.
  bool get isError => data == null && error;
}

/// Resolves a member display name with viewer and unknown fallbacks.
String resolveMemberName({
  required String userId,
  required String currentUserId,
  required Map<String, Profile> profiles,
  required AppLocalizations l10n,
  bool lower = false,
}) {
  if (userId == currentUserId) {
    return lower ? l10n.groupsYouLowerName : l10n.groupsYouName;
  }
  final profile = profiles[userId];
  if (profile != null && profile.displayName.isNotEmpty) {
    return profile.displayName;
  }
  return l10n.groupsUnknownMember;
}

/// Read-only watchers backing the group detail screen.
class GroupDetailRepository {
  /// Creates a repository over the database for a user.
  new({required this._db, required this._userId});

  final AppDatabase _db;
  final String _userId;

  /// Watches a single non-deleted group.
  Stream<Group?> watchGroup(String groupId) =>
      _db.groupsDao.watchGroup(groupId);

  /// Watches active members of [groupId].
  Stream<List<GroupMember>> watchMembers(String groupId) {
    return _db.groupMembersDao.watchMembers(groupId);
  }

  /// Watches all membership rows of [groupId], including left rows.
  Stream<List<GroupMember>> watchAllMemberships(String groupId) {
    return _db.groupMembersDao.watchAllMemberships(groupId);
  }

  /// Watches non-deleted profiles.
  Stream<List<Profile>> watchProfiles() => _db.profilesDao.watchProfiles();

  /// Watches non-deleted expenses of [groupId].
  Stream<List<Expense>> watchExpenses(String groupId) {
    return _db.expensesDao.watchExpenses(groupId);
  }

  /// Watches all cached expense payers.
  Stream<List<ExpensePayer>> watchPayers() {
    return _db.select(_db.expensePayers).watch();
  }

  /// Watches all cached expense splits.
  Stream<List<ExpenseSplit>> watchSplits() {
    return _db.select(_db.expenseSplits).watch();
  }

  /// Watches non-deleted settlements of [groupId].
  Stream<List<Settlement>> watchSettlements(String groupId) {
    return _db.settlementsDao.watchSettlements(groupId);
  }

  /// Watches non-deleted comments of [groupId].
  Stream<List<Comment>> watchComments(String groupId) {
    return _db.commentsDao.watchComments(groupId);
  }

  /// Watches activity entries of [groupId].
  Stream<List<Activity>> watchActivities(String groupId) {
    return _db.activitiesDao.watchActivities(groupId);
  }

  /// Watches the combined group detail read model for [groupId].
  Stream<GroupDetailData?> watchDetail(
    String groupId,
    CurrencyCatalog catalog,
  ) {
    return _combineLatest<GroupDetailData?>(
      <Stream<Object?>>[
        watchGroup(groupId),
        watchAllMemberships(groupId),
        watchProfiles(),
        watchExpenses(groupId),
        watchPayers(),
        watchSplits(),
        watchSettlements(groupId),
      ],
      (values) {
        return _buildDetail(
          groupId: groupId,
          catalog: catalog,
          group: values[0] as Group?,
          memberships: values[1]! as List<GroupMember>,
          profiles: values[2]! as List<Profile>,
          expenses: values[3]! as List<Expense>,
          payers: values[4]! as List<ExpensePayer>,
          splits: values[5]! as List<ExpenseSplit>,
          settlements: values[6]! as List<Settlement>,
        );
      },
    );
  }

  GroupDetailData? _buildDetail({
    required String groupId,
    required CurrencyCatalog catalog,
    required Group? group,
    required List<GroupMember> memberships,
    required List<Profile> profiles,
    required List<Expense> expenses,
    required List<ExpensePayer> payers,
    required List<ExpenseSplit> splits,
    required List<Settlement> settlements,
  }) {
    if (group == null) {
      return null;
    }
    final activeMembers = memberships
        .where((member) => member.leftAt == null)
        .toList();
    GroupMember? ownMembership;
    for (final membership in memberships) {
      if (membership.userId == _userId) {
        ownMembership = membership;
        break;
      }
    }
    final displayMembers = <GroupMember>[...activeMembers];
    if (ownMembership != null &&
        ownMembership.leftAt != null &&
        !displayMembers.any((member) => member.userId == _userId)) {
      displayMembers.add(ownMembership);
    }
    displayMembers.sort((first, second) {
      if (first.userId == _userId && second.userId != _userId) {
        return -1;
      }
      if (second.userId == _userId && first.userId != _userId) {
        return 1;
      }
      final byJoined = first.joinedAt.compareTo(second.joinedAt);
      if (byJoined != 0) {
        return byJoined;
      }
      return first.userId.compareTo(second.userId);
    });

    final profilesById = <String, Profile>{
      for (final profile in profiles)
        if (!profile.deleted) profile.id: profile,
    };
    final expenseIds = expenses.map((expense) => expense.id).toSet();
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

    final ledger = GroupLedger(
      members: displayMembers.map((member) => member.userId).toList(),
      expenses: <ExpenseLedgerRow>[
        for (final expense in expenses)
          ExpenseLedgerRow(
            payers: payersByExpense[expense.id] ?? const <String, int>{},
            splits: splitsByExpense[expense.id] ?? const <String, int>{},
          ),
      ],
      settlements: <SettlementRow>[
        for (final settlement in settlements)
          SettlementRow(
            from: settlement.fromUserId,
            to: settlement.toUserId,
            amountMinor: settlement.amountMinor,
          ),
      ],
      currentUserId: _userId,
    );
    final netMinor = ledger.standWhere(_userId);
    var peopleWhoOweYou = 0;
    for (final entry in ledger.pairwiseEdges.entries) {
      final key = entry.key;
      final amount = entry.value;
      if (key.b == _userId && amount > 0) {
        peopleWhoOweYou++;
      } else if (key.a == _userId && amount < 0) {
        peopleWhoOweYou++;
      }
    }
    final currency =
        catalog.lookup(group.currency) ??
        Currency(
          code: group.currency,
          name: group.currency,
          symbol: group.currency,
          exponent: 2,
        );
    return GroupDetailData(
      group: group,
      members: List<GroupMember>.unmodifiable(displayMembers),
      ownMembership: ownMembership,
      profiles: Map<String, Profile>.unmodifiable(profilesById),
      currency: currency,
      ledger: ledger,
      netMinor: netMinor,
      peopleWhoOweYou: peopleWhoOweYou,
      hasRows: expenses.isNotEmpty || settlements.isNotEmpty,
      currentUserId: _userId,
    );
  }
}

/// Provider for the group detail read repository.
final Provider<GroupDetailRepository> groupDetailRepositoryProvider =
    Provider.autoDispose<GroupDetailRepository>((ref) {
      return GroupDetailRepository(
        db: ref.watch(appDatabaseProvider),
        userId: ref.watch(syncUserIdProvider),
      );
    });

/// Provides the group detail read state for a group id.
final NotifierProviderFamily<GroupDetailController, GroupDetailState, String>
groupDetailProvider = NotifierProvider.autoDispose
    .family<GroupDetailController, GroupDetailState, String>(
      GroupDetailController.new,
    );

/// Loads group detail state and refreshes unknown groups via snapshots.
class GroupDetailController extends Notifier<GroupDetailState> {
  /// Creates a controller for [groupId].
  new(this.groupId);

  /// Group identifier from the route.
  final String groupId;

  StreamSubscription<GroupDetailData?>? _subscription;
  GroupDetailData? _latest;
  bool _refreshing = false;
  bool _attempted = false;

  @override
  GroupDetailState build() {
    final catalog = ref.watch(currencyCatalogProvider).value;
    _latest = null;
    _refreshing = false;
    _attempted = false;
    final previous = _subscription;
    _subscription = null;
    if (previous != null) {
      unawaited(previous.cancel());
    }
    if (catalog == null) {
      return const GroupDetailState(loading: true);
    }
    final repository = ref.watch(groupDetailRepositoryProvider);
    final subscription = repository
        .watchDetail(groupId, catalog)
        .listen(
          (data) {
            if (!ref.mounted) {
              return;
            }
            _latest = data;
            if (data != null) {
              _attempted = false;
              state = GroupDetailState(data: data);
              return;
            }
            if (!_attempted && !_refreshing) {
              state = const GroupDetailState(loading: true);
              unawaited(_refresh());
              return;
            }
            state = GroupDetailState(loading: _refreshing, error: state.error);
          },
          onError: (Object error, StackTrace stackTrace) {
            if (!ref.mounted) {
              return;
            }
            state = const GroupDetailState(error: true);
          },
        );
    _subscription = subscription;
    ref.onDispose(() {
      unawaited(subscription.cancel());
    });
    return const GroupDetailState(loading: true);
  }

  Future<void> _refresh() async {
    if (_refreshing) {
      return;
    }
    _refreshing = true;
    _attempted = true;
    try {
      await ref.read(groupSnapshotRefresherProvider).refresh(groupId);
    } on Object {
      if (ref.mounted) {
        state = GroupDetailState(data: _latest, error: _latest == null);
      }
    } finally {
      _refreshing = false;
      if (ref.mounted && _latest == null && !state.error) {
        state = const GroupDetailState(error: true);
      }
    }
  }

  /// Retries loading an unknown group snapshot.
  Future<void> retry() async {
    if (_refreshing) {
      return;
    }
    _attempted = false;
    state = const GroupDetailState(loading: true);
    await _refresh();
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
