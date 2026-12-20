import 'package:flutter_test/flutter_test.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/money/money.dart';

void main() {
  const eur = Currency(code: 'EUR', name: 'Euro', symbol: '€', exponent: 2);
  const usd = Currency(
    code: 'USD',
    name: 'US Dollar',
    symbol: r'$',
    exponent: 2,
  );
  const jpy = Currency(
    code: 'JPY',
    name: 'Japanese Yen',
    symbol: '¥',
    exponent: 0,
  );

  group('Money', () {
    test('stores integer minor units plus currency and sign helpers', () {
      const zero = Money(minorUnits: 0, currency: eur);
      const positive = Money(minorUnits: 1250, currency: eur);
      const negative = Money(minorUnits: -1, currency: jpy);

      expect(zero.minorUnits, 0);
      expect(zero.currency, eur);
      expect(zero.isZero, isTrue);
      expect(zero.isPositive, isFalse);
      expect(zero.isNegative, isFalse);
      expect(positive.isZero, isFalse);
      expect(positive.isPositive, isTrue);
      expect(positive.isNegative, isFalse);
      expect(negative.isZero, isFalse);
      expect(negative.isPositive, isFalse);
      expect(negative.isNegative, isTrue);
    });

    test('adds, subtracts and negates in the same currency', () {
      const left = Money(minorUnits: 1000, currency: eur);
      const right = Money(minorUnits: 250, currency: eur);

      expect((left + right).minorUnits, 1250);
      expect((left + right).currency, eur);
      expect((left - right).minorUnits, 750);
      expect((left - right).currency, eur);
      expect((-left).minorUnits, -1000);
      expect((-left).currency, eur);
      final negated = -left;
      expect((-negated).minorUnits, 1000);
      expect(-(const Money(minorUnits: 0, currency: eur)).minorUnits, 0);
    });

    test('compares values and orders within one currency', () {
      const low = Money(minorUnits: -5, currency: eur);
      const same = Money(minorUnits: 0, currency: eur);
      const high = Money(minorUnits: 999, currency: eur);

      expect(low.compareTo(same), lessThan(0));
      expect(same.compareTo(same), 0);
      expect(high.compareTo(same), greaterThan(0));
      expect(low < same, isTrue);
      expect(low <= same, isTrue);
      expect(low <= low, isTrue);
      expect(high > same, isTrue);
      expect(high >= same, isTrue);
      expect(high >= high, isTrue);
      expect(same < high, isTrue);
      expect(same > low, isTrue);
    });

    test('supports value equality, hashCode and toString', () {
      const left = Money(minorUnits: 1000, currency: eur);
      const same = Money(minorUnits: 1000, currency: eur);
      const differentAmount = Money(minorUnits: 1001, currency: eur);
      const differentCurrency = Money(minorUnits: 1000, currency: usd);

      expect(left, same);
      expect(left.hashCode, same.hashCode);
      expect(left == same, isTrue);
      expect(left == differentAmount, isFalse);
      expect(left == differentCurrency, isFalse);
      const Object notMoney = 1000;
      expect(left == notMoney, isFalse);
      expect(left.toString(), 'Money(1000 EUR)');
    });

    test('throws CurrencyMismatchError for every cross-currency operation', () {
      const eurMoney = Money(minorUnits: 1000, currency: eur);
      const usdMoney = Money(minorUnits: 1000, currency: usd);

      void expectMismatch(void Function() action, String reason) {
        expect(
          action,
          throwsA(
            isA<CurrencyMismatchError>()
                .having((error) => error.left, 'left', eur)
                .having((error) => error.right, 'right', usd),
          ),
          reason: reason,
        );
      }

      expectMismatch(() => eurMoney + usdMoney, 'add');
      expectMismatch(() => eurMoney - usdMoney, 'subtract');
      expectMismatch(() => eurMoney.compareTo(usdMoney), 'compareTo');
      expectMismatch(() => eurMoney < usdMoney, '<');
      expectMismatch(() => eurMoney <= usdMoney, '<=');
      expectMismatch(() => eurMoney > usdMoney, '>');
      expectMismatch(() => eurMoney >= usdMoney, '>=');

      final error = CurrencyMismatchError(eur, usd);
      expect(error.left, eur);
      expect(error.right, usd);
      expect(error.toString(), 'CurrencyMismatchError: EUR and USD');
    });
  });
}
