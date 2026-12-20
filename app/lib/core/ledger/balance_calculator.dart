/// Unordered user pair whose endpoints are sorted lexicographically.
class PairKey {
  /// Creates a canonical pair with [a] less than or equal to [b].
  new(String first, String second)
    : a = first.compareTo(second) <= 0 ? first : second,
      b = first.compareTo(second) <= 0 ? second : first;

  /// Lexicographically smaller user id.
  final String a;

  /// Lexicographically larger user id.
  final String b;

  @override
  // PairKey is immutable; value equality covers both user ids.
  // ignore: avoid_equals_and_hash_code_on_mutable_classes
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is PairKey && other.a == a && other.b == b;
  }

  @override
  // PairKey is immutable; hashCode matches value equality.
  // ignore: avoid_equals_and_hash_code_on_mutable_classes
  int get hashCode => Object.hash(a, b);
}

/// Minimal validated expense data needed for balances.
class ExpenseLedgerRow {
  /// Creates an expense ledger row from [payers] and [splits] in minor units.
  const new({required this.payers, required this.splits});

  /// Amount paid by each user id.
  final Map<String, int> payers;

  /// Amount owed by each user id.
  final Map<String, int> splits;
}

/// Settlement payment from one user to another in minor units.
class SettlementRow {
  /// Creates a settlement row for [amountMinor] paid [from] [to].
  const new({required this.from, required this.to, required this.amountMinor});

  /// Paying user id.
  final String from;

  /// Receiving user id.
  final String to;

  /// Paid amount in minor units.
  final int amountMinor;
}

/// Pure deterministic calculation of pairwise obligations and member nets.
abstract final class BalanceCalculator {
  /// Computes canonical net pairwise obligations for [members] and every user
  /// referenced by [expenses] or [settlements].
  ///
  /// Including departed ledger participants keeps expense edges allocated
  /// consistently while settlements still apply. For each expense, split
  /// members and payers are walked in ascending user id order; the nested loop
  /// moves `min(remaining split, remaining payer)` from split member to payer.
  /// The diagonal consumes matching amounts without creating an edge. Each
  /// settlement subtracts its amount from the directed `from -> to` edge.
  ///
  /// Every unordered pair is keyed by [PairKey] with `a < b`; a positive value
  /// means `a` owes `b` and a negative value means `b` owes `a`. Zero pairs
  /// are omitted.
  static Map<PairKey, int> pairwiseEdges({
    required List<String> members,
    required List<ExpenseLedgerRow> expenses,
    required List<SettlementRow> settlements,
  }) {
    final participants = <String>{...members};
    for (final expense in expenses) {
      participants
        ..addAll(expense.payers.keys)
        ..addAll(expense.splits.keys);
    }
    for (final settlement in settlements) {
      participants
        ..add(settlement.from)
        ..add(settlement.to);
    }
    final sorted = participants.toList()..sort();

    final net = <PairKey, int>{};
    for (final expense in expenses) {
      final remainingOwed = <String, int>{
        for (final id in sorted) id: expense.splits[id] ?? 0,
      };
      final remainingPaid = <String, int>{
        for (final id in sorted) id: expense.payers[id] ?? 0,
      };
      for (final splitMember in sorted) {
        for (final payer in sorted) {
          var move = remainingOwed[splitMember]!;
          if (remainingPaid[payer]! < move) {
            move = remainingPaid[payer]!;
          }
          if (move > 0) {
            remainingOwed[splitMember] = remainingOwed[splitMember]! - move;
            remainingPaid[payer] = remainingPaid[payer]! - move;
            _addEdge(net, splitMember, payer, move);
          }
        }
      }
    }
    for (final settlement in settlements) {
      _addEdge(net, settlement.from, settlement.to, -settlement.amountMinor);
    }
    net.removeWhere((_, amount) => amount == 0);
    return net;
  }

  /// Computes `net(member) = inflows - outflows` from [pairwiseEdges].
  ///
  /// Positive values mean the member is owed; negative values mean they owe.
  /// Optional [members] are included with a zero net when absent from edges.
  static Map<String, int> netByMember(
    Map<PairKey, int> pairwiseEdges, {
    Iterable<String> members = const <String>[],
  }) {
    final net = <String, int>{for (final id in members) id: 0};
    for (final entry in pairwiseEdges.entries) {
      final key = entry.key;
      final amount = entry.value;
      net[key.a] = (net[key.a] ?? 0) - amount;
      net[key.b] = (net[key.b] ?? 0) + amount;
    }
    return net;
  }

  /// Whether [member] has no nonzero pairwise edge with any other user.
  static bool pairwiseZeroFor(String member, Map<PairKey, int> pairwiseEdges) {
    for (final entry in pairwiseEdges.entries) {
      final key = entry.key;
      if ((key.a == member || key.b == member) && entry.value != 0) {
        return false;
      }
    }
    return true;
  }

  static void _addEdge(
    Map<PairKey, int> net,
    String from,
    String to,
    int amount,
  ) {
    if (from == to) {
      return;
    }
    if (from.compareTo(to) < 0) {
      final key = PairKey(from, to);
      net[key] = (net[key] ?? 0) + amount;
      return;
    }
    final key = PairKey(to, from);
    net[key] = (net[key] ?? 0) - amount;
  }
}
