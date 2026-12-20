import 'dart:async';

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show StreamProviderFamily;
import 'package:intl/intl.dart';
import 'package:teilo/core/api/models/models.dart'
    show CreateSettlementRequest, UpdateSettlementRequest;
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/database/providers.dart';
import 'package:teilo/core/ledger/balance_calculator.dart';
import 'package:teilo/core/ledger/debt_simplifier.dart';
import 'package:teilo/core/ledger/group_ledger.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/sync/mutation_writer.dart';
import 'package:teilo/core/sync/outbox.dart';
import 'package:teilo/core/sync/sync_controller.dart';
import 'package:teilo/core/time/clock.dart';
import 'package:teilo/features/groups/data/groups_repository.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';
import 'package:uuid/uuid.dart';

const Uuid _uuid = Uuid();

/// One member's paid total and signed net in a group.
@immutable
class BalanceNetRow {
  /// Creates a net row for [userId].
  const new({
    required this.userId,
    required this.paidMinor,
    required this.netMinor,
  });

  /// Member user id.
  final String userId;

  /// Total paid out of pocket in group minor units.
  final int paidMinor;

  /// Signed net balance in group minor units; positive gets money back.
  final int netMinor;
}

/// Balances tab and Settle up read model for one group.
@immutable
class BalancesData {
  /// Creates balances data.
  const new({
    required this.group,
    required this.currency,
    required this.currentUserId,
    required this.memberIds,
    required this.profiles,
    required this.left,
    required this.simplify,
    required this.netRows,
    required this.spentByYouMinor,
    required this.totalSpentMinor,
    required this.expenseCount,
    required this.simplifiedPlan,
    required this.directPlan,
    required this.plan,
  });

  /// Group row.
  final Group group;

  /// Resolved group currency metadata.
  final Currency currency;

  /// Signed-in viewer user id.
  final String currentUserId;

  /// Display member ids (active members plus a left viewer when present).
  final List<String> memberIds;

  /// Cached non-deleted profiles keyed by user id.
  final Map<String, Profile> profiles;

  /// Whether the viewer left or is absent from the group.
  final bool left;

  /// Whether the group currently simplifies debts.
  final bool simplify;

  /// Net rows sorted by net descending.
  final List<BalanceNetRow> netRows;

  /// Viewer's total paid out of pocket in group minor units.
  final int spentByYouMinor;

  /// Total of all non-deleted expenses in group minor units.
  final int totalSpentMinor;

  /// Number of non-deleted expenses in the group.
  final int expenseCount;

  /// Simplified plan (greedy largest debtor/creditor matching).
  final List<Transfer> simplifiedPlan;

  /// Direct pairwise IOU plan.
  final List<Transfer> directPlan;

  /// Active plan according to [simplify].
  final List<Transfer> plan;

  /// Whether the group has any non-deleted expense or settlement rows.
  bool get hasRows => expenseCount > 0 || plan.isNotEmpty;
}

/// One recorded settlement row with its pending outbox marker.
@immutable
class PaymentRowData {
  /// Creates a payment row read model.
  const new({required this.settlement, required this.pending});

  /// Underlying settlement row.
  final Settlement settlement;

  /// Whether an outbox entry is still pending for this settlement.
  final bool pending;
}

/// Watches a group's simplify-debts flag.
final StreamProviderFamily<bool, String> simplifyProvider = StreamProvider
    .autoDispose
    .family<bool, String>((ref, groupId) {
      return ref.watch(settleRepositoryProvider).watchSimplify(groupId);
    });

/// Watches computed balances, paid totals and settlement plan for a group.
final StreamProviderFamily<BalancesData?, String> balancesProvider =
    StreamProvider.autoDispose.family<BalancesData?, String>((
      ref,
      groupId,
    ) async* {
      final catalog = await ref.watch(currencyCatalogProvider.future);
      if (!ref.mounted) {
        return;
      }
      yield* ref
          .watch(settleRepositoryProvider)
          .watchBalances(groupId, catalog);
    });

/// Watches recorded settlements of a group newest first with pending markers.
final StreamProviderFamily<List<PaymentRowData>, String> paymentsProvider =
    StreamProvider.autoDispose.family<List<PaymentRowData>, String>((
      ref,
      groupId,
    ) {
      return ref.watch(settleRepositoryProvider).watchPayments(groupId);
    });

/// Recently recorded or edited settlement ids awaiting a row flash.
final NotifierProvider<PaymentFlashController, Set<String>>
paymentFlashProvider = NotifierProvider<PaymentFlashController, Set<String>>(
  PaymentFlashController.new,
);

/// Stores settlement ids that Payments should flash once on mount.
class PaymentFlashController extends Notifier<Set<String>> {
  @override
  Set<String> build() => const <String>{};

  /// Replaces the pending flash ids with [ids].
  void flash(Iterable<String> ids) {
    state = Set<String>.unmodifiable(ids);
  }

  /// Clears pending flash ids after Payments consumes them.
  void clear() {
    if (state.isNotEmpty) {
      state = const <String>{};
    }
  }
}

/// Provider for the local-first settle repository.
final Provider<SettleRepository> settleRepositoryProvider =
    Provider.autoDispose<SettleRepository>((ref) {
      return SettleRepository(
        db: ref.watch(appDatabaseProvider),
        userId: ref.watch(syncUserIdProvider),
        writer: ref.watch(mutationWriterProvider),
        groupsRepository: ref.watch(groupsRepositoryProvider),
        clock: ref.watch(groupsClockProvider),
      );
    });

/// Local-first reads and mutations for balances, plans and settlements.
class SettleRepository {
  /// Creates a repository over the database, mutation writer and clock.
  new({
    required this._db,
    required this._userId,
    required this._writer,
    required this._groupsRepository,
    required this._clock,
  });

  final AppDatabase _db;
  final String _userId;
  final MutationWriter _writer;
  final GroupsRepository _groupsRepository;
  final TeiloClock _clock;

  /// Watches whether [groupId] simplifies debts.
  Stream<bool> watchSimplify(String groupId) {
    return _db.groupsDao
        .watchGroup(groupId)
        .map((group) => group?.simplifyDebts ?? true);
  }

  /// Watches balances, paid totals and plans for [groupId].
  Stream<BalancesData?> watchBalances(String groupId, CurrencyCatalog catalog) {
    return _combineLatest<BalancesData?>(
      <Stream<Object?>>[
        _db.groupsDao.watchGroup(groupId),
        _db.groupMembersDao.watchAllMemberships(groupId),
        _db.profilesDao.watchProfiles(),
        _db.expensesDao.watchExpenses(groupId),
        _db.select(_db.expensePayers).watch(),
        _db.select(_db.expenseSplits).watch(),
        _db.settlementsDao.watchSettlements(groupId),
      ],
      (values) {
        return _buildBalances(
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

  /// Watches recorded settlements for [groupId] newest first.
  Stream<List<PaymentRowData>> watchPayments(String groupId) {
    return _combineLatest<List<PaymentRowData>>(
      <Stream<Object?>>[
        _db.settlementsDao.watchSettlements(groupId),
        _db.outboxDao.watchAll(),
      ],
      (values) {
        final settlements = values[0]! as List<Settlement>;
        final outbox = values[1]! as List<OutboxData>;
        final pendingIds = <String>{
          for (final row in outbox)
            if (row.entityType == OutboxEntityTypes.settlement) row.entityId,
        };
        final rows =
            <PaymentRowData>[
              for (final settlement in settlements)
                if (!settlement.deleted)
                  PaymentRowData(
                    settlement: settlement,
                    pending: pendingIds.contains(settlement.id),
                  ),
            ]..sort((first, second) {
              final byDate = second.settlement.settlementDate.compareTo(
                first.settlement.settlementDate,
              );
              if (byDate != 0) {
                return byDate;
              }
              final byUpdated = second.settlement.updatedAt.compareTo(
                first.settlement.updatedAt,
              );
              if (byUpdated != 0) {
                return byUpdated;
              }
              return second.settlement.id.compareTo(first.settlement.id);
            });
        return List<PaymentRowData>.unmodifiable(rows);
      },
    );
  }

  BalancesData? _buildBalances({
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
    final activeMemberships = memberships
        .where((member) => member.leftAt == null)
        .toList();
    GroupMember? ownMembership;
    for (final membership in memberships) {
      if (membership.userId == _userId) {
        ownMembership = membership;
        break;
      }
    }
    final displayMembers = <GroupMember>[...activeMemberships];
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

    final memberIds = displayMembers.map((member) => member.userId).toList();
    final ledger = GroupLedger(
      members: memberIds,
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

    final indexByMember = <String, int>{
      for (var index = 0; index < memberIds.length; index++)
        memberIds[index]: index,
    };
    final paidByMember = <String, int>{for (final id in memberIds) id: 0};
    var totalSpentMinor = 0;
    for (final expense in expenses) {
      totalSpentMinor += expense.amountMinor;
      final expensePayers = payersByExpense[expense.id];
      if (expensePayers == null) {
        continue;
      }
      for (final entry in expensePayers.entries) {
        if (paidByMember.containsKey(entry.key)) {
          paidByMember[entry.key] = paidByMember[entry.key]! + entry.value;
        }
      }
    }
    final netRows =
        <BalanceNetRow>[
          for (final id in memberIds)
            BalanceNetRow(
              userId: id,
              paidMinor: paidByMember[id] ?? 0,
              netMinor: ledger.standWhere(id),
            ),
        ]..sort((first, second) {
          final byNet = second.netMinor.compareTo(first.netMinor);
          if (byNet != 0) {
            return byNet;
          }
          return (indexByMember[first.userId] ?? 0).compareTo(
            indexByMember[second.userId] ?? 0,
          );
        });

    final currency =
        catalog.lookup(group.currency) ??
        Currency(
          code: group.currency,
          name: group.currency,
          symbol: group.currency,
          exponent: 2,
        );
    final net = ledger.net;
    final simplifiedPlan = DebtSimplifier.simplify(net);
    final directPlan = DebtSimplifier.directTransfers(ledger.pairwiseEdges);
    final left = ownMembership == null || ownMembership.leftAt != null;
    return BalancesData(
      group: group,
      currency: currency,
      currentUserId: _userId,
      memberIds: List<String>.unmodifiable(memberIds),
      profiles: Map<String, Profile>.unmodifiable(profilesById),
      left: left,
      simplify: group.simplifyDebts,
      netRows: List<BalanceNetRow>.unmodifiable(netRows),
      spentByYouMinor: paidByMember[_userId] ?? 0,
      totalSpentMinor: totalSpentMinor,
      expenseCount: expenses.length,
      simplifiedPlan: List<Transfer>.unmodifiable(simplifiedPlan),
      directPlan: List<Transfer>.unmodifiable(directPlan),
      plan: List<Transfer>.unmodifiable(
        group.simplifyDebts ? simplifiedPlan : directPlan,
      ),
    );
  }

  /// Persists the group's simplify-debts flag locally and queues an update.
  Future<void> setSimplify(String groupId, bool simplify) {
    return _groupsRepository.setSimplify(groupId, simplify);
  }

  /// Records every transfer in [plan] in one Drift transaction.
  Future<List<String>> recordAll(String groupId, List<Transfer> plan) async {
    if (plan.isEmpty) {
      return const <String>[];
    }
    final today = todayLocalDate(_clock);
    final requests = <CreateSettlementRequest>[
      for (final transfer in plan)
        CreateSettlementRequest(
          id: _uuid.v7(),
          groupId: groupId,
          fromUserId: transfer.from,
          toUserId: transfer.to,
          amountMinor: transfer.amountMinor,
          settlementDate: today,
        ),
    ];
    await _writer.createSettlements(requests);
    return <String>[for (final request in requests) request.id];
  }

  /// Records one suggested lane transfer for today's local date.
  Future<String> recordOne(String groupId, Transfer transfer) {
    return recordCustom(
      groupId: groupId,
      fromUserId: transfer.from,
      toUserId: transfer.to,
      amountMinor: transfer.amountMinor,
      settlementDate: todayLocalDate(_clock),
    );
  }

  /// Records a custom payment for [groupId] and returns its new id.
  Future<String> recordCustom({
    required String groupId,
    required String fromUserId,
    required String toUserId,
    required int amountMinor,
    required String settlementDate,
    String? note,
  }) async {
    _validatePayment(
      fromUserId: fromUserId,
      toUserId: toUserId,
      amountMinor: amountMinor,
    );
    final id = _uuid.v7();
    await _writer.createSettlement(
      CreateSettlementRequest(
        id: id,
        groupId: groupId,
        fromUserId: fromUserId,
        toUserId: toUserId,
        amountMinor: amountMinor,
        settlementDate: settlementDate,
        note: _normalizeNote(note),
      ),
    );
    return id;
  }

  /// Updates [id] locally with a version-gated request.
  Future<void> updateSettlement({
    required String id,
    required String groupId,
    required String fromUserId,
    required String toUserId,
    required int amountMinor,
    required String settlementDate,
    required String? note,
    required int baseVersion,
  }) async {
    _validatePayment(
      fromUserId: fromUserId,
      toUserId: toUserId,
      amountMinor: amountMinor,
    );
    await _writer.updateSettlement(
      id,
      UpdateSettlementRequest(
        groupId: groupId,
        fromUserId: fromUserId,
        toUserId: toUserId,
        amountMinor: amountMinor,
        settlementDate: settlementDate,
        note: _normalizeNote(note),
        baseVersion: baseVersion,
      ),
    );
  }

  /// Soft-deletes settlement [id] locally and queues a delete.
  Future<void> deleteSettlement(String id, int baseVersion) {
    return _writer.deleteSettlement(id, baseVersion);
  }
}

void _validatePayment({
  required String fromUserId,
  required String toUserId,
  required int amountMinor,
}) {
  if (fromUserId == toUserId) {
    throw ArgumentError.value(toUserId, 'toUserId', 'must differ from sender');
  }
  if (amountMinor <= 0) {
    throw ArgumentError.value(amountMinor, 'amountMinor', 'must be positive');
  }
}

String? _normalizeNote(String? note) {
  final trimmed = note?.trim();
  if (trimmed == null || trimmed.isEmpty) {
    return null;
  }
  return trimmed;
}

/// Formats [value] as a local `YYYY-MM-DD` calendar date.
String formatLocalDate(DateTime value) {
  final local = value.toLocal();
  final year = local.year.toString().padLeft(4, '0');
  final month = local.month.toString().padLeft(2, '0');
  final day = local.day.toString().padLeft(2, '0');
  return '$year-$month-$day';
}

/// Today's local calendar date as `YYYY-MM-DD` from [clock].
String todayLocalDate(TeiloClock clock) => formatLocalDate(clock.now());

/// Yesterday's local calendar date as `YYYY-MM-DD` from [clock].
String yesterdayLocalDate(TeiloClock clock) {
  final now = clock.now().toLocal();
  final yesterday = DateTime(now.year, now.month, now.day - 1);
  return formatLocalDate(yesterday);
}

/// Short local date label (`Today`, `Yesterday`, `19 Dec`) for [rawDate].
String paymentDateLabel({
  required String rawDate,
  required DateTime now,
  required AppLocalizations l10n,
}) {
  final parsed = DateTime.tryParse(rawDate);
  if (parsed == null) {
    return rawDate;
  }
  final localNow = now.toLocal();
  final today = DateTime(localNow.year, localNow.month, localNow.day);
  final date = DateTime(parsed.year, parsed.month, parsed.day);
  final diff = today.difference(date).inDays;
  if (diff == 0) {
    return l10n.dateToday;
  }
  if (diff == 1) {
    return l10n.dateYesterday;
  }
  return DateFormat('d MMM', 'en_US').format(date);
}

/// Formats [minorUnits] as a plain decimal input string for [currency].
String moneyInputFor(int minorUnits, Currency currency) {
  if (currency.exponent == 0) {
    return minorUnits.abs().toString();
  }
  final digits = minorUnits.abs().toString().padLeft(
    currency.exponent + 1,
    '0',
  );
  final split = digits.length - currency.exponent;
  return '${digits.substring(0, split)}.'
      '${digits.substring(split)}';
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
