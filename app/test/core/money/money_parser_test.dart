import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/money/money.dart';
import 'package:teilo/core/money/money_formatter.dart';
import 'package:teilo/core/money/money_parser.dart';

void main() {
  const usd = Currency(
    code: 'USD',
    name: 'US Dollar',
    symbol: r'$',
    exponent: 2,
  );
  const eur = Currency(code: 'EUR', name: 'Euro', symbol: '€', exponent: 2);
  const gbp = Currency(
    code: 'GBP',
    name: 'British Pound',
    symbol: '£',
    exponent: 2,
  );
  const inr = Currency(
    code: 'INR',
    name: 'Indian Rupee',
    symbol: '₹',
    exponent: 2,
  );
  const jpy = Currency(
    code: 'JPY',
    name: 'Japanese Yen',
    symbol: '¥',
    exponent: 0,
  );
  const kwd = Currency(
    code: 'KWD',
    name: 'Kuwaiti Dinar',
    symbol: 'KWD',
    exponent: 3,
  );
  const clf = Currency(
    code: 'CLF',
    name: 'Chilean Unit of Account (UF)',
    symbol: 'CLF',
    exponent: 4,
  );

  void expectReason(
    String input,
    Currency currency,
    MoneyParseReason reason, {
    String? locale,
  }) {
    expect(
      () => MoneyParser.parse(input, currency, locale: locale),
      throwsA(
        isA<MoneyParseException>().having(
          (error) => error.reason,
          'reason',
          reason,
        ),
      ),
      reason: 'input "$input"',
    );
  }

  group('MoneyParser.parse', () {
    test('accepts decimal and grouped inputs per currency exponent', () {
      final cases = <(String, Currency, int, String?)>[
        ('1234.5', eur, 123450, 'en_US'),
        ('1,234.56', eur, 123456, 'en_US'),
        ('1234.56', eur, 123456, 'en_US'),
        ('1234', eur, 123400, 'en_US'),
        ('€1,234.56', eur, 123456, 'en_US'),
        (r'$1,234.56', usd, 123456, 'en_US'),
        ('USD 12.34', usd, 1234, 'en_US'),
        ('£30.30', gbp, 3030, 'en_US'),
        ('₹1,200.00', inr, 120000, 'en_US'),
        ('500', jpy, 500, 'en_US'),
        ('¥4,400', jpy, 4400, 'en_US'),
        ('0.0001', clf, 1, 'en_US'),
        ('CLF 12.3456', clf, 123456, 'en_US'),
        ('1.0000', clf, 10000, 'en_US'),
        ('1234.5', kwd, 1234500, 'en_US'),
        ('1,234.56', kwd, 1234560, 'en_US'),
        ('12.345', kwd, 12345, 'en_US'),
        ('KWD 12.345', kwd, 12345, 'en_US'),
        ('1,234.56', usd, 123456, 'en_US'),
        ('  1,234.56  ', eur, 123456, 'en_US'),
        ('+12.34', eur, 1234, 'en_US'),
        ('+€12.34', eur, 1234, 'en_US'),
        ('€+12.34', eur, 1234, 'en_US'),
        ('1.234,56', eur, 123456, 'de_DE'),
        ('1.234,56\u00a0€', eur, 123456, 'de_DE'),
        ('1234,56', eur, 123456, 'de_DE'),
        ('1,23,456.78', inr, 12345678, 'en_IN'),
        ('1\u202f234,56', eur, 123456, 'fr_FR'),
        ('9,999,999,999.99', usd, 999999999999, 'en_US'),
        ('999999999999', jpy, 999999999999, 'en_US'),
      ];

      for (final (input, currency, expectedMinor, locale) in cases) {
        final parsed = MoneyParser.parse(input, currency, locale: locale);
        expect(
          parsed,
          Money(minorUnits: expectedMinor, currency: currency),
          reason: 'input "$input" locale $locale',
        );
      }
    });

    test('rejects empty and whitespace-only input', () {
      expectReason('', eur, MoneyParseReason.empty);
      expectReason('   ', eur, MoneyParseReason.empty);
      expectReason('\u00a0\u202f', eur, MoneyParseReason.empty);
      expectReason('\u200f', eur, MoneyParseReason.empty);
    });

    test('rejects negative input', () {
      expectReason('-1.00', eur, MoneyParseReason.negative);
      expectReason('−1.00', eur, MoneyParseReason.negative);
      expectReason(r'$-1.00', usd, MoneyParseReason.negative);
      expectReason('KWD -1.000', kwd, MoneyParseReason.negative);
      expectReason('-0.00', eur, MoneyParseReason.negative);
      expectReason(r'$-', usd, MoneyParseReason.negative);
    });

    test('rejects more decimals than the currency exponent allows', () {
      expectReason('1.234', eur, MoneyParseReason.tooManyDecimals);
      expectReason('500.1', jpy, MoneyParseReason.tooManyDecimals);
      expectReason('500.00', jpy, MoneyParseReason.tooManyDecimals);
      expectReason('1.2345', kwd, MoneyParseReason.tooManyDecimals);
      expectReason('0.00001', clf, MoneyParseReason.tooManyDecimals);
    });

    test('rejects zero and leading-zero forms as invalid', () {
      expectReason('0', eur, MoneyParseReason.invalid);
      expectReason('0.00', eur, MoneyParseReason.invalid);
      expectReason('0,000', kwd, MoneyParseReason.invalid);
      expectReason('0.000', kwd, MoneyParseReason.invalid);
      expectReason('0', jpy, MoneyParseReason.invalid);
      expectReason('00.50', eur, MoneyParseReason.invalid);
      expectReason('0,00', eur, MoneyParseReason.invalid, locale: 'de_DE');
    });

    test('rejects amounts over the absolute minor-unit limit', () {
      expectReason('1000000000000', jpy, MoneyParseReason.overflow);
      expectReason('10,000,000,000.00', usd, MoneyParseReason.overflow);
      expectReason('1000000000000.00', usd, MoneyParseReason.overflow);
      expectReason('1000000000000', kwd, MoneyParseReason.overflow);
    });

    test('rejects malformed numeric input as invalid', () {
      final invalidInputs = <String, Currency>{
        'abc': eur,
        '1.2.3': eur,
        '1,23.45': eur,
        '1,,234': eur,
        ',123': eur,
        '123,': eur,
        '1.': eur,
        '.5': eur,
        '12a': eur,
        '1.2a': eur,
        '€': eur,
        '+': eur,
        '12,34': eur,
        '1234,56': eur,
        '1,234,56': eur,
        '1 234': eur,
        '++12': eur,
        '12-3': eur,
        '1.234,56': eur,
      };
      for (final entry in invalidInputs.entries) {
        expectReason(entry.key, entry.value, MoneyParseReason.invalid);
      }
    });

    test('accepts locale decimal separator and grouping edge cases', () {
      final deInvalid = <String>['1,2,3', '12.34,56'];
      for (final input in deInvalid) {
        expectReason(input, eur, MoneyParseReason.invalid, locale: 'de_DE');
      }
    });

    test('exposes exception metadata and stable toString', () {
      const error = MoneyParseException(
        MoneyParseReason.invalid,
        'abc',
        'not a number',
      );
      expect(error.reason, MoneyParseReason.invalid);
      expect(error.input, 'abc');
      expect(error.message, 'not a number');
      expect(error.toString(), 'MoneyParseException(invalid): not a number');
    });
  });

  group('MoneyParser format round-trip', () {
    test('seeded random integers survive format then parse', () {
      final random = Random(20261219);
      const currencies = <Currency>[usd, eur, gbp, inr, jpy, kwd, clf];
      const locales = <String>['en_US', 'de_DE', 'en_IN', 'fr_FR'];

      for (final currency in currencies) {
        for (final locale in locales) {
          for (var index = 0; index < 25; index++) {
            final minor =
                random.nextInt(1000000) * 1000000 + random.nextInt(1000000);
            final value = minor == 0 ? 1 : minor;
            final money = Money(minorUnits: value, currency: currency);
            final formatted = MoneyFormatter.format(money, locale: locale);
            expect(
              MoneyParser.parse(formatted, currency, locale: locale),
              money,
              reason: '$formatted ($locale)',
            );
          }
        }
      }
    });

    test('boundary values survive format then parse', () {
      const values = <int>[1, 9, 10, 99, 100, 999, 1000, 999999999999];
      for (final currency in <Currency>[usd, eur, jpy, kwd, clf]) {
        for (final locale in <String>['en_US', 'de_DE', 'en_US']) {
          for (final value in values) {
            final money = Money(minorUnits: value, currency: currency);
            final formatted = MoneyFormatter.format(money, locale: locale);
            expect(
              MoneyParser.parse(formatted, currency, locale: locale),
              money,
            );
          }
        }
      }
    });
  });
}
