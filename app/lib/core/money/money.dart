import 'package:teilo/core/money/currency.dart';

/// Error thrown when an operation mixes two different currencies.
class CurrencyMismatchError extends Error {
  /// Creates a mismatch error for [left] and [right].
  new(this.left, this.right);

  /// Left-hand currency of the failed operation.
  final Currency left;

  /// Right-hand currency of the failed operation.
  final Currency right;

  @override
  String toString() {
    return 'CurrencyMismatchError: ${left.code} and ${right.code}';
  }
}

/// Exact monetary value stored as integer minor units in one currency.
class Money implements Comparable<Money> {
  /// Creates a monetary value from [minorUnits] and [currency].
  const new({required this.minorUnits, required this.currency});

  /// Signed amount in the currency's minor units.
  final int minorUnits;

  /// Currency metadata for [minorUnits].
  final Currency currency;

  /// Whether this amount is zero.
  bool get isZero => minorUnits == 0;

  /// Whether this amount is greater than zero.
  bool get isPositive => minorUnits > 0;

  /// Whether this amount is less than zero.
  bool get isNegative => minorUnits < 0;

  /// Adds [other] to this amount.
  ///
  /// Throws [CurrencyMismatchError] when the currencies differ.
  Money operator +(Money other) {
    _requireSameCurrency(other);
    return Money(minorUnits: minorUnits + other.minorUnits, currency: currency);
  }

  /// Subtracts [other] from this amount.
  ///
  /// Throws [CurrencyMismatchError] when the currencies differ.
  Money operator -(Money other) {
    _requireSameCurrency(other);
    return Money(minorUnits: minorUnits - other.minorUnits, currency: currency);
  }

  /// Negates this amount.
  Money operator -() => Money(minorUnits: -minorUnits, currency: currency);

  /// Whether this amount is less than [other].
  bool operator <(Money other) {
    _requireSameCurrency(other);
    return minorUnits < other.minorUnits;
  }

  /// Whether this amount is less than or equal to [other].
  bool operator <=(Money other) {
    _requireSameCurrency(other);
    return minorUnits <= other.minorUnits;
  }

  /// Whether this amount is greater than [other].
  bool operator >(Money other) {
    _requireSameCurrency(other);
    return minorUnits > other.minorUnits;
  }

  /// Whether this amount is greater than or equal to [other].
  bool operator >=(Money other) {
    _requireSameCurrency(other);
    return minorUnits >= other.minorUnits;
  }

  @override
  int compareTo(Money other) {
    _requireSameCurrency(other);
    return minorUnits.compareTo(other.minorUnits);
  }

  void _requireSameCurrency(Money other) {
    if (currency != other.currency) {
      throw CurrencyMismatchError(currency, other.currency);
    }
  }

  @override
  // Money is immutable; value equality covers amount and currency.
  // ignore: avoid_equals_and_hash_code_on_mutable_classes
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is Money &&
            other.minorUnits == minorUnits &&
            other.currency == currency;
  }

  @override
  // Money is immutable; hashCode matches value equality.
  // ignore: avoid_equals_and_hash_code_on_mutable_classes
  int get hashCode => Object.hash(minorUnits, currency);

  @override
  String toString() => 'Money($minorUnits ${currency.code})';
}
