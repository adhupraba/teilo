import 'package:intl/intl.dart';
import 'package:teilo/core/money/money.dart';

/// Formats [Money] values from integer minor units using locale rules.
abstract final class MoneyFormatter {
  /// Unicode minus sign used for negative amounts.
  static const String minusSign = '\u2212';

  /// Plus sign used for positive signed amounts.
  static const String plusSign = '+';

  /// Formats [money] with grouping, decimal separator, and currency symbol.
  ///
  /// Zero is always rendered without a sign. Negative amounts use [minusSign].
  static String format(Money money, {String? locale}) {
    final negative = money.minorUnits < 0;
    final decimalFormat = NumberFormat.decimalPattern(locale);
    final currencyFormat = NumberFormat.currency(
      locale: locale,
      symbol: money.currency.symbol,
      decimalDigits: money.currency.exponent,
    );
    final body = _formatMagnitude(
      money.minorUnits.abs(),
      money.currency.exponent,
      decimalFormat,
    );
    if (negative) {
      final prefix = _negate(_withSymbolSpacing(currencyFormat.negativePrefix));
      return '$prefix$body${currencyFormat.negativeSuffix}';
    }
    final prefix = _withSymbolSpacing(currencyFormat.positivePrefix);
    return '$prefix$body${currencyFormat.positiveSuffix}';
  }

  /// Formats [money] with an explicit sign for non-zero values.
  ///
  /// Positive amounts use [plusSign], negative amounts use [minusSign], and
  /// zero stays neutral without any sign.
  static String formatSigned(Money money, {String? locale}) {
    if (!money.isPositive) {
      return format(money, locale: locale);
    }
    final decimalFormat = NumberFormat.decimalPattern(locale);
    final currencyFormat = NumberFormat.currency(
      locale: locale,
      symbol: money.currency.symbol,
      decimalDigits: money.currency.exponent,
    );
    final body = _formatMagnitude(
      money.minorUnits,
      money.currency.exponent,
      decimalFormat,
    );
    final prefix = _withSymbolSpacing(currencyFormat.positivePrefix);
    return '$plusSign$prefix$body${currencyFormat.positiveSuffix}';
  }

  static String _formatMagnitude(
    int magnitude,
    int exponent,
    NumberFormat decimalFormat,
  ) {
    final digits = magnitude.toString();
    final String integerDigits;
    final String fractionDigits;
    if (exponent == 0) {
      integerDigits = digits;
      fractionDigits = '';
    } else if (digits.length <= exponent) {
      integerDigits = '0';
      fractionDigits = digits.padLeft(exponent, '0');
    } else {
      final split = digits.length - exponent;
      integerDigits = digits.substring(0, split);
      fractionDigits = digits.substring(split);
    }
    final grouped = decimalFormat.format(int.parse(integerDigits));
    if (exponent == 0) {
      return grouped;
    }
    return '$grouped${decimalFormat.symbols.DECIMAL_SEP}$fractionDigits';
  }

  static String _withSymbolSpacing(String prefix) {
    if (_endsWithLetter(prefix)) {
      return '$prefix ';
    }
    return prefix;
  }

  static String _negate(String prefix) {
    return prefix.replaceAll('-', minusSign);
  }

  static bool _endsWithLetter(String value) {
    if (value.isEmpty) {
      return false;
    }
    final rune = value.runes.last;
    return (rune >= 0x41 && rune <= 0x5A) || (rune >= 0x61 && rune <= 0x7A);
  }
}
