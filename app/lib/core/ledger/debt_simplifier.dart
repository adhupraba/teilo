import 'package:teilo/core/ledger/balance_calculator.dart';

/// A directed payment suggestion or direct IOU between two users.
class Transfer {
  /// Creates a transfer of [amountMinor] from [from] to [to].
  const new({required this.from, required this.to, required this.amountMinor});

  /// Debtor user id paying the transfer.
  final String from;

  /// Creditor user id receiving the transfer.
  final String to;

  /// Positive transfer amount in minor units.
  final int amountMinor;

  @override
  // Transfer is immutable; value equality covers every field.
  // ignore: avoid_equals_and_hash_code_on_mutable_classes
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is Transfer &&
            other.from == from &&
            other.to == to &&
            other.amountMinor == amountMinor;
  }

  @override
  // Transfer is immutable; hashCode matches value equality.
  // ignore: avoid_equals_and_hash_code_on_mutable_classes
  int get hashCode => Object.hash(from, to, amountMinor);
}

/// Pure deterministic debt simplification and direct pairwise conversion.
abstract final class DebtSimplifier {
  /// Greedily matches the largest debtor with the largest creditor.
  ///
  /// [net] values are inflows minus outflows: negative users owe, positive
  /// users are owed and zero entries are ignored. Ties on either side choose
  /// the lexicographically smallest user id. Each step emits one [Transfer] for
  /// `min(debt, credit)`, so the result is deterministic and has at most
  /// `n - 1` transfers for `n` non-zero participants.
  static List<Transfer> simplify(Map<String, int> net) {
    final balances = <String, int>{
      for (final entry in net.entries)
        if (entry.value != 0) entry.key: entry.value,
    };
    final transfers = <Transfer>[];
    while (true) {
      String? debtorId;
      var debt = 0;
      String? creditorId;
      var credit = 0;
      for (final entry in balances.entries) {
        final value = entry.value;
        if (value < 0) {
          if (debtorId == null ||
              value < debt ||
              (value == debt && entry.key.compareTo(debtorId) < 0)) {
            debtorId = entry.key;
            debt = value;
          }
        } else if (value > 0) {
          if (creditorId == null ||
              value > credit ||
              (value == credit && entry.key.compareTo(creditorId) < 0)) {
            creditorId = entry.key;
            credit = value;
          }
        }
      }
      if (debtorId == null || creditorId == null) {
        break;
      }
      final amount = -debt < credit ? -debt : credit;
      transfers.add(
        Transfer(from: debtorId, to: creditorId, amountMinor: amount),
      );
      balances[debtorId] = debt + amount;
      balances[creditorId] = credit - amount;
    }
    return transfers;
  }

  /// Converts canonical [pairwiseEdges] into directed [Transfer]s.
  ///
  /// Positive edges mean `a` owes `b`; negative edges reverse the direction.
  /// Zero edges are skipped and results are sorted by pair endpoints.
  static List<Transfer> directTransfers(Map<PairKey, int> pairwiseEdges) {
    final keys = pairwiseEdges.keys.toList()
      ..sort((left, right) {
        final byA = left.a.compareTo(right.a);
        if (byA != 0) {
          return byA;
        }
        return left.b.compareTo(right.b);
      });
    final transfers = <Transfer>[];
    for (final key in keys) {
      final amount = pairwiseEdges[key]!;
      if (amount == 0) {
        continue;
      }
      if (amount > 0) {
        transfers.add(Transfer(from: key.a, to: key.b, amountMinor: amount));
      } else {
        transfers.add(Transfer(from: key.b, to: key.a, amountMinor: -amount));
      }
    }
    return transfers;
  }
}
