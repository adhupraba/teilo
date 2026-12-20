import 'package:flutter_test/flutter_test.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/money/money.dart';
import 'package:teilo/core/money/money_formatter.dart';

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

  Money money(int minorUnits, Currency currency) {
    return Money(minorUnits: minorUnits, currency: currency);
  }

  group('MoneyFormatter.format', () {
    test('formats the fixture currencies with exponent and placement', () {
      final cases = <(Money, String)>[
        (money(5229, eur), '€52.29'),
        (money(123456, eur), '€1,234.56'),
        (money(3030, gbp), '£30.30'),
        (money(120000, inr), '₹1,200.00'),
        (money(4400, jpy), '¥4,400'),
        (money(500, jpy), '¥500'),
        (money(0, jpy), '¥0'),
        (money(12345, kwd), 'KWD 12.345'),
        (money(1, clf), 'CLF 0.0001'),
        (money(123456, clf), 'CLF 12.3456'),
        (money(123456, usd), r'$1,234.56'),
        (money(1, usd), r'$0.01'),
        (money(5, eur), '€0.05'),
        (money(0, eur), '€0.00'),
      ];

      for (final (value, expected) in cases) {
        expect(
          MoneyFormatter.format(value, locale: 'en_US'),
          expected,
          reason: value.toString(),
        );
      }
    });

    test('uses U+2212 for negative amounts and never signed zero', () {
      expect(
        MoneyFormatter.format(money(-1500, eur), locale: 'en_US'),
        '−€15.00',
      );
      expect(MoneyFormatter.format(money(-1, usd), locale: 'en_US'), r'−$0.01');
      expect(
        MoneyFormatter.format(money(-12345, kwd), locale: 'en_US'),
        '−KWD 12.345',
      );
      expect(MoneyFormatter.format(money(0, eur), locale: 'en_US'), '€0.00');
      expect(MoneyFormatter.format(money(-400, jpy), locale: 'en_US'), '−¥400');
    });

    test('honors locale grouping and symbol placement', () {
      expect(
        MoneyFormatter.format(money(123456, eur), locale: 'de_DE'),
        '1.234,56\u00a0€',
      );
      expect(
        MoneyFormatter.format(money(-123456, eur), locale: 'de_DE'),
        '−1.234,56\u00a0€',
      );
      expect(
        MoneyFormatter.format(money(123456, usd), locale: 'fr_FR'),
        '1\u202f234,56\u00a0\$',
      );
      expect(
        MoneyFormatter.format(money(12345600, inr), locale: 'en_IN'),
        '₹1,23,456.00',
      );
      expect(
        MoneyFormatter.format(money(12345, kwd), locale: 'de_DE'),
        '12,345\u00a0KWD',
      );
    });

    test('uses the current locale when locale is omitted', () {
      expect(MoneyFormatter.format(money(123456, usd)), r'$1,234.56');
    });
  });

  group('MoneyFormatter.formatSigned', () {
    test('prefixes plus for positive and U+2212 for negative', () {
      expect(
        MoneyFormatter.formatSigned(money(3000, eur), locale: 'en_US'),
        '+€30.00',
      );
      expect(
        MoneyFormatter.formatSigned(money(-1500, eur), locale: 'en_US'),
        '−€15.00',
      );
      expect(
        MoneyFormatter.formatSigned(money(4400, jpy), locale: 'en_US'),
        '+¥4,400',
      );
      expect(
        MoneyFormatter.formatSigned(money(12345, kwd), locale: 'en_US'),
        '+KWD 12.345',
      );
      expect(
        MoneyFormatter.formatSigned(money(-12345, kwd), locale: 'en_US'),
        '−KWD 12.345',
      );
      expect(
        MoneyFormatter.formatSigned(money(123456, eur), locale: 'de_DE'),
        '+1.234,56\u00a0€',
      );
      expect(
        MoneyFormatter.formatSigned(money(-123456, eur), locale: 'de_DE'),
        '−1.234,56\u00a0€',
      );
    });

    test('keeps zero neutral without a sign', () {
      expect(
        MoneyFormatter.formatSigned(money(0, eur), locale: 'en_US'),
        '€0.00',
      );
      expect(MoneyFormatter.formatSigned(money(0, jpy), locale: 'en_US'), '¥0');
    });
  });
}
