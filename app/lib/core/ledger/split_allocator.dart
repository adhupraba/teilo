/// Largest accepted expense or settlement total in minor units.
const int maxSplitTotal = 999999999999;

/// Largest accepted allocation weight (also the maximum share count).
const int maxSplitWeight = 1000000;

/// Largest accepted percentage input in basis points (100%).
const int maxSplitPercent = 10000;

/// Error thrown when split input is structurally invalid.
class InvalidSplit implements Exception {
  /// Creates an invalid split error with a human-readable [message].
  const new(this.message);

  /// Human-readable explanation of the invalid input.
  final String message;

  @override
  String toString() => 'InvalidSplit: $message';
}

/// Error thrown when declared split amounts differ from the canonical result.
class AllocationMismatch implements Exception {
  /// Creates an allocation mismatch error with a human-readable [message].
  const new(this.message);

  /// Human-readable explanation of the mismatch.
  final String message;

  @override
  String toString() => 'AllocationMismatch: $message';
}

/// One participant's non-negative integer weight for allocation.
class Weight {
  /// Creates an allocation weight for [userId].
  const new({required this.userId, required this.weight});

  /// Participant user id.
  final String userId;

  /// Non-negative integer weight.
  final int weight;
}

/// Selects how an expense is divided among participants.
enum SplitMode {
  /// Equal weights for every participant.
  equal,

  /// Declared exact minor amounts summing to the total.
  exact,

  /// Basis-point weights summing to 10,000.
  percent,

  /// Arbitrary share counts with a positive sum.
  shares,
}

/// One participant's declared amount and optional weight input.
class SplitInput {
  /// Creates split input for [userId].
  const new({required this.userId, required this.amountMinor, this.inputValue});

  /// Participant user id.
  final String userId;

  /// Declared share in minor units.
  final int amountMinor;

  /// Basis points or share units, depending on the split mode.
  final int? inputValue;
}

/// Pure integer largest-remainder split allocation and canonical validation.
abstract final class SplitAllocator {
  /// Divides [total] minor units among [weights] using largest remainders.
  ///
  /// Remainder ties are broken by ascending [Weight.userId]. Every participant
  /// appears in the returned map, including zero-weight participants. Throws
  /// [InvalidSplit] for out-of-range values, duplicates or missing positive
  /// weights. Multiplication uses exact integer arithmetic to avoid overflow.
  static Map<String, int> allocate(int total, List<Weight> weights) {
    _validateAllocate(total, weights);

    final weightSum = weights.fold<BigInt>(
      BigInt.zero,
      (sum, weight) => sum + BigInt.from(weight.weight),
    );
    final shares = <({String userId, int base, BigInt remainder})>[];
    var allocated = 0;
    for (final weight in weights) {
      final product = BigInt.from(total) * BigInt.from(weight.weight);
      final base = (product ~/ weightSum).toInt();
      allocated += base;
      shares.add((
        userId: weight.userId,
        base: base,
        remainder: product.remainder(weightSum),
      ));
    }

    final remaining = total - allocated;
    shares.sort((left, right) {
      final byRemainder = right.remainder.compareTo(left.remainder);
      if (byRemainder != 0) {
        return byRemainder;
      }
      return left.userId.compareTo(right.userId);
    });

    final amounts = <String, int>{};
    for (var index = 0; index < shares.length; index++) {
      final share = shares[index];
      amounts[share.userId] = share.base + (index < remaining ? 1 : 0);
    }

    final sortedIds = weights.map((weight) => weight.userId).toList()..sort();
    return <String, int>{
      for (final userId in sortedIds) userId: amounts[userId]!,
    };
  }

  /// Validates split [mode] inputs against [total] and returns canonical
  /// amounts per participant.
  ///
  /// Equal, percent and shares splits recompute the largest-remainder
  /// allocation and require the declared [SplitInput.amountMinor] values to
  /// match. Exact splits accept non-negative declared amounts that sum to
  /// [total]. Throws [InvalidSplit] for malformed input and
  /// [AllocationMismatch] when declared values do not match.
  static Map<String, int> canonicalSplit(
    SplitMode mode,
    int total,
    List<SplitInput> inputs,
  ) {
    if (total < 0 || total > maxSplitTotal) {
      throw const InvalidSplit('total out of range');
    }
    if (inputs.isEmpty) {
      throw const InvalidSplit('no participants');
    }
    final seen = <String>{};
    final declared = <String, int>{};
    for (final input in inputs) {
      if (!seen.add(input.userId)) {
        throw const InvalidSplit('duplicate user');
      }
      declared[input.userId] = input.amountMinor;
    }

    switch (mode) {
      case SplitMode.equal:
        final weights = <Weight>[];
        for (final input in inputs) {
          if (input.inputValue != null) {
            throw const InvalidSplit('equal split must not set input_value');
          }
          weights.add(Weight(userId: input.userId, weight: 1));
        }
        return _recompute(total, weights, declared);

      case SplitMode.percent:
        final weights = <Weight>[];
        var sum = 0;
        for (final input in inputs) {
          final value = input.inputValue;
          if (value == null) {
            throw const InvalidSplit('percent split requires input_value');
          }
          if (value < 0 || value > maxSplitPercent) {
            throw const InvalidSplit('percent input_value out of range');
          }
          sum += value;
          weights.add(Weight(userId: input.userId, weight: value));
        }
        if (sum != maxSplitPercent) {
          throw const InvalidSplit('percent input_value sum must equal 10000');
        }
        return _recompute(total, weights, declared);

      case SplitMode.shares:
        final weights = <Weight>[];
        var sum = 0;
        for (final input in inputs) {
          final value = input.inputValue;
          if (value == null) {
            throw const InvalidSplit('shares split requires input_value');
          }
          if (value < 0 || value > maxSplitWeight) {
            throw const InvalidSplit('share input_value out of range');
          }
          sum += value;
          weights.add(Weight(userId: input.userId, weight: value));
        }
        if (sum <= 0) {
          throw const InvalidSplit('shares input_value sum must be positive');
        }
        return _recompute(total, weights, declared);

      case SplitMode.exact:
        final output = <String, int>{};
        var sum = 0;
        for (final input in inputs) {
          if (input.inputValue != null) {
            throw const InvalidSplit('exact split must not set input_value');
          }
          if (input.amountMinor < 0) {
            throw const InvalidSplit('exact amount must be non-negative');
          }
          if (input.amountMinor > total - sum) {
            throw const AllocationMismatch('exact amounts exceed total');
          }
          sum += input.amountMinor;
          output[input.userId] = input.amountMinor;
        }
        if (sum != total) {
          throw const AllocationMismatch('exact amounts do not sum to total');
        }
        return output;
    }
  }

  static void _validateAllocate(int total, List<Weight> weights) {
    if (total < 0 || total > maxSplitTotal) {
      throw const InvalidSplit('total out of range');
    }
    if (weights.isEmpty) {
      throw const InvalidSplit('no weights');
    }
    final seen = <String>{};
    var anyPositive = false;
    for (final weight in weights) {
      if (!seen.add(weight.userId)) {
        throw const InvalidSplit('duplicate user');
      }
      if (weight.weight < 0 || weight.weight > maxSplitWeight) {
        throw const InvalidSplit('weight out of range');
      }
      if (weight.weight > 0) {
        anyPositive = true;
      }
    }
    if (!anyPositive) {
      throw const InvalidSplit('no positive weight');
    }
  }

  static Map<String, int> _recompute(
    int total,
    List<Weight> weights,
    Map<String, int> declared,
  ) {
    final canonical = allocate(total, weights);
    for (final entry in canonical.entries) {
      if (declared[entry.key] != entry.value) {
        throw const AllocationMismatch(
          'declared amounts differ from canonical allocation',
        );
      }
    }
    return canonical;
  }
}
