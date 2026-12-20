import 'package:intl/intl.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/money/money.dart';

/// Reasons a [MoneyParser.parse] call can fail.
enum MoneyParseReason {
  /// Input was empty or contained only whitespace and formatting marks.
  empty,

  /// Input was malformed, negative-zero, or zero.
  invalid,

  /// Fraction digits exceeded the currency exponent.
  tooManyDecimals,

  /// Input carried a negative sign.
  negative,

  /// Amount exceeded the absolute minor-unit limit.
  overflow,
}

/// Error thrown when [MoneyParser.parse] rejects an input string.
class MoneyParseException implements Exception {
  /// Creates a parse exception with [reason], [input], and [message].
  const new(this.reason, this.input, this.message);

  /// Machine-readable rejection reason.
  final MoneyParseReason reason;

  /// Original input string.
  final String input;

  /// Human-readable explanation.
  final String message;

  @override
  String toString() => 'MoneyParseException(${reason.name}): $message';
}

/// Parses decimal amount strings into exact integer-minor-unit [Money] values.
abstract final class MoneyParser {
  /// Largest accepted absolute minor-unit amount (999,999,999,999).
  static const int maxMinorUnits = 999999999999;

  static final RegExp _leadingFormatting = RegExp(
    r'^[\s\u00A0\u202F\u200E\u200F]+',
  );
  static final RegExp _trailingFormatting = RegExp(
    r'[\s\u00A0\u202F\u200E\u200F]+$',
  );

  /// Parses [input] in [currency] using optional [locale] separators.
  ///
  /// Accepts optional currency symbols or codes at the edges, locale decimal
  /// and grouping separators, and an optional leading plus sign. Rejects
  /// empty input, negatives, zero, malformed grouping, excess fraction
  /// digits, and amounts above [maxMinorUnits].
  static Money parse(String input, Currency currency, {String? locale}) {
    final format = NumberFormat.decimalPattern(locale);
    final symbols = format.symbols;
    final decimalSeparator = symbols.DECIMAL_SEP;
    final groupSeparator = symbols.GROUP_SEP;

    var text = _trimEdgeFormatting(input);
    if (text.isEmpty) {
      throw MoneyParseException(
        MoneyParseReason.empty,
        input,
        'Amount is required',
      );
    }

    final firstSign = _consumeSign(text);
    if (firstSign.negative) {
      throw MoneyParseException(
        MoneyParseReason.negative,
        input,
        'Amount must not be negative',
      );
    }
    var sawSign = firstSign.hasSign;
    text = firstSign.rest;

    text = _trimEdgeFormatting(text);
    text = _stripCurrencyAffixes(text, currency);
    text = _trimEdgeFormatting(text);

    final secondSign = _consumeSign(text);
    if (secondSign.negative) {
      throw MoneyParseException(
        MoneyParseReason.negative,
        input,
        'Amount must not be negative',
      );
    }
    if (secondSign.hasSign) {
      if (sawSign) {
        throw MoneyParseException(
          MoneyParseReason.invalid,
          input,
          'Amount has multiple signs',
        );
      }
      sawSign = true;
      text = _trimEdgeFormatting(secondSign.rest);
    }
    if (text.isEmpty) {
      throw MoneyParseException(
        MoneyParseReason.invalid,
        input,
        'Amount must contain digits',
      );
    }

    final parts = text.split(decimalSeparator);
    if (parts.length > 2) {
      throw MoneyParseException(
        MoneyParseReason.invalid,
        input,
        'Amount has multiple decimal separators',
      );
    }
    final integerInput = parts[0];
    final fractionInput = parts.length == 2 ? parts[1] : null;
    if (integerInput.isEmpty) {
      throw MoneyParseException(
        MoneyParseReason.invalid,
        input,
        'Amount needs whole-unit digits',
      );
    }
    if (fractionInput != null) {
      if (fractionInput.isEmpty) {
        throw MoneyParseException(
          MoneyParseReason.invalid,
          input,
          'Amount needs decimal digits',
        );
      }
      if (!_isAsciiDigits(fractionInput)) {
        throw MoneyParseException(
          MoneyParseReason.invalid,
          input,
          'Amount has invalid decimal digits',
        );
      }
      if (fractionInput.length > currency.exponent) {
        throw MoneyParseException(
          MoneyParseReason.tooManyDecimals,
          input,
          'Amount allows at most ${currency.exponent} decimal places',
        );
      }
    }

    final integerDigits = _parseIntegerDigits(
      integerInput,
      groupSeparator,
      format,
    );
    if (integerDigits == null) {
      throw MoneyParseException(
        MoneyParseReason.invalid,
        input,
        'Amount has invalid digits or grouping',
      );
    }

    final fractionDigits = (fractionInput ?? '').padRight(
      currency.exponent,
      '0',
    );
    final combined = '$integerDigits$fractionDigits';
    final normalized = _stripLeadingZeros(combined);
    if (normalized == '0') {
      throw MoneyParseException(
        MoneyParseReason.invalid,
        input,
        'Amount must be greater than zero',
      );
    }
    if (normalized.length > 12) {
      throw MoneyParseException(
        MoneyParseReason.overflow,
        input,
        'Amount exceeds $maxMinorUnits minor units',
      );
    }
    return Money(minorUnits: int.parse(normalized), currency: currency);
  }

  static ({String rest, bool negative, bool hasSign}) _consumeSign(
    String value,
  ) {
    if (value.startsWith('-') || value.startsWith('\u2212')) {
      return (rest: value.substring(1), negative: true, hasSign: true);
    }
    if (value.startsWith('+')) {
      return (rest: value.substring(1), negative: false, hasSign: true);
    }
    return (rest: value, negative: false, hasSign: false);
  }

  static String _trimEdgeFormatting(String value) {
    return value
        .replaceFirst(_leadingFormatting, '')
        .replaceFirst(_trailingFormatting, '');
  }

  static String _stripCurrencyAffixes(String value, Currency currency) {
    var text = _stripAffix(value, currency.symbol);
    if (currency.code != currency.symbol) {
      text = _stripAffix(text, currency.code);
    }
    return text;
  }

  static String _stripAffix(String value, String affix) {
    if (value.startsWith(affix)) {
      return value.substring(affix.length);
    }
    if (value.endsWith(affix)) {
      return value.substring(0, value.length - affix.length);
    }
    return value;
  }

  static String? _parseIntegerDigits(
    String integerInput,
    String groupSeparator,
    NumberFormat format,
  ) {
    final String digits;
    if (groupSeparator.isNotEmpty && integerInput.contains(groupSeparator)) {
      final segments = integerInput.split(groupSeparator);
      for (final segment in segments) {
        if (segment.isEmpty || !_isAsciiDigits(segment)) {
          return null;
        }
      }
      digits = segments.join();
      final numeric = int.tryParse(digits);
      if (numeric != null && format.format(numeric) != integerInput) {
        return null;
      }
    } else {
      if (!_isAsciiDigits(integerInput)) {
        return null;
      }
      digits = integerInput;
    }
    if (digits.length > 1 && digits.startsWith('0')) {
      return null;
    }
    return digits;
  }

  static bool _isAsciiDigits(String value) {
    for (final codeUnit in value.codeUnits) {
      if (codeUnit < 0x30 || codeUnit > 0x39) {
        return false;
      }
    }
    return true;
  }

  static String _stripLeadingZeros(String digits) {
    var index = 0;
    while (index < digits.length - 1 && digits.codeUnitAt(index) == 0x30) {
      index++;
    }
    return digits.substring(index);
  }
}
