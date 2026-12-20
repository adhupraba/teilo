import 'package:teilo/core/ledger/balance_calculator.dart';
import 'package:teilo/core/ledger/debt_simplifier.dart';

/// One participant's canonical share of an expense.
class ParticipantShare {
  /// Creates a share for [userId] of [amountMinor].
  const new({required this.userId, required this.amountMinor});

  /// Participant user id.
  final String userId;

  /// Canonical share in minor units.
  final int amountMinor;

  @override
  // ParticipantShare is immutable; value equality covers every field.
  // ignore: avoid_equals_and_hash_code_on_mutable_classes
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is ParticipantShare &&
            other.userId == userId &&
            other.amountMinor == amountMinor;
  }

  @override
  // ParticipantShare is immutable; hashCode matches value equality.
  // ignore: avoid_equals_and_hash_code_on_mutable_classes
  int get hashCode => Object.hash(userId, amountMinor);
}

/// Immutable view model over a group's ledger rows for UI presentation.
class GroupLedger {
  /// Creates a group ledger view over [members], [expenses] and [settlements].
  ///
  /// [currentUserId] identifies the viewer for [yourEffect]; it may be null for
  /// shared/read-only views that only query per-member values explicitly.
  new({
    required List<String> members,
    required List<ExpenseLedgerRow> expenses,
    List<SettlementRow> settlements = const [],
    this.currentUserId,
  }) : members = List.unmodifiable(members),
       expenses = List.unmodifiable(expenses),
       settlements = List.unmodifiable(settlements);

  /// Active member user ids.
  final List<String> members;

  /// Expense ledger rows in the group.
  final List<ExpenseLedgerRow> expenses;

  /// Settlement ledger rows in the group.
  final List<SettlementRow> settlements;

  /// Viewer user id used by [yourEffect], or null when anonymous.
  final String? currentUserId;

  /// Canonical pairwise edges for the ledger.
  late final Map<PairKey, int> pairwiseEdges = BalanceCalculator.pairwiseEdges(
    members: members,
    expenses: expenses,
    settlements: settlements,
  );

  /// Net balance per member (and any departed ledger participant with edges).
  ///
  /// Positive values mean the member is owed; negative values mean they owe.
  late final Map<String, int> net = BalanceCalculator.netByMember(
    pairwiseEdges,
    members: members,
  );

  /// Alias of [net] naming the per-member balances exposed to the UI.
  Map<String, int> get balances => net;

  /// Returns the settlement [Transfer] plan in simplified or direct form.
  ///
  /// When [simplify] is true, [DebtSimplifier.simplify] greedily matches nets;
  /// otherwise [DebtSimplifier.directTransfers] returns pairwise IOUs.
  List<Transfer> plan(bool simplify) {
    return simplify
        ? DebtSimplifier.simplify(net)
        : DebtSimplifier.directTransfers(pairwiseEdges);
  }

  /// Returns [member]'s net: positive is owed, negative owes, 0 is square.
  int standWhere(String member) => net[member] ?? 0;

  /// Returns the viewer's effect on [expense]: paid minus share in minor units.
  ///
  /// Uses [userId] when provided, otherwise [currentUserId]. Returns zero when
  /// no viewer is known.
  int yourEffect(ExpenseLedgerRow expense, {String? userId}) {
    final viewer = userId ?? currentUserId;
    if (viewer == null) {
      return 0;
    }
    return (expense.payers[viewer] ?? 0) - (expense.splits[viewer] ?? 0);
  }

  /// Returns [expense]'s participant shares sorted by ascending user id.
  List<ParticipantShare> participantShares(ExpenseLedgerRow expense) {
    final userIds = expense.splits.keys.toList()..sort();
    return [
      for (final userId in userIds)
        ParticipantShare(userId: userId, amountMinor: expense.splits[userId]!),
    ];
  }
}
