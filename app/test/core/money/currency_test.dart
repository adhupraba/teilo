import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:teilo/core/money/currency.dart';

import '../../support/fixtures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Currency', () {
    const currency = Currency(
      code: 'EUR',
      name: 'Euro',
      symbol: '€',
      exponent: 2,
    );

    test('exposes metadata and immutable value semantics', () {
      final copy = Currency(
        code: currency.code,
        name: currency.name,
        symbol: currency.symbol,
        exponent: currency.exponent,
      );
      final other = Currency(
        code: currency.code,
        name: currency.name,
        symbol: currency.symbol,
        exponent: 1,
      );

      expect(currency.code, 'EUR');
      expect(currency.name, 'Euro');
      expect(currency.symbol, '€');
      expect(currency.exponent, 2);
      expect(copy, isNot(same(currency)));
      expect(currency, copy);
      expect(currency == copy, isTrue);
      expect(currency, currency);
      const Object notCurrency = 'EUR';
      expect(currency == notCurrency, isFalse);
      expect(currency == other, isFalse);
      expect(copy.hashCode, currency.hashCode);
      expect(currency.toString(), 'Currency(EUR, exponent 2)');
    });
  });

  group('CurrencyCatalog', () {
    late String fixtureJson;
    late CurrencyCatalog catalog;

    setUpAll(() {
      fixtureJson = File(currenciesFixturePath).readAsStringSync();
      catalog = CurrencyCatalog.load(fixtureJson);
    });

    test('loads the pinned fixture into an immutable lookup table', () {
      expect(catalog.cldrVersion, '49.0.0');
      expect(catalog.length, 178);
      expect(catalog.currencies, hasLength(178));
      expect(
        catalog.lookup('EUR'),
        const Currency(code: 'EUR', name: 'Euro', symbol: '€', exponent: 2),
      );
      expect(
        catalog.lookup('USD'),
        const Currency(
          code: 'USD',
          name: 'US Dollar',
          symbol: r'$',
          exponent: 2,
        ),
      );
      expect(catalog.lookup('JPY')!.exponent, 0);
      expect(catalog.lookup('KWD')!.exponent, 3);
      expect(catalog.lookup('CLF')!.exponent, 4);
      expect(catalog.lookup('ZZZ'), isNull);
      expect(catalog.lookup('eur'), isNull);

      expect(
        () => catalog.currencies.add(
          const Currency(code: 'X', name: 'X', symbol: 'X', exponent: 0),
        ),
        throwsUnsupportedError,
      );
      expect(catalog.lookup('EUR'), isNotNull);
    });

    test('load accepts a minimal valid fixture and preserves order', () {
      const raw = '''
      {
        "cldr_version": "test-1",
        "currencies": [
          {"code": "TST", "name": "Test", "symbol": "T", "exponent": 3},
          {"code": "TS2", "name": "Second", "symbol": "2", "exponent": 0}
        ]
      }
      ''';
      final loaded = CurrencyCatalog.load(raw);

      expect(loaded.cldrVersion, 'test-1');
      expect(loaded.length, 2);
      expect(loaded.currencies.map((currency) => currency.code), <String>[
        'TST',
        'TS2',
      ]);
      expect(loaded.lookup('TST')!.exponent, 3);
    });

    test('fromAsset loads the bundled currency fixture', () async {
      expect(CurrencyCatalog.assetPath, 'assets/fixtures/currencies.json');
      final asset = await CurrencyCatalog.fromAsset();
      expect(asset.length, catalog.length);
      expect(asset.cldrVersion, catalog.cldrVersion);
      expect(asset.lookup('INR')!.symbol, '₹');
      expect(asset.lookup('EUR'), catalog.lookup('EUR'));
      expect(asset.lookup('CLF')!.exponent, 4);
    });

    test('rejects malformed fixtures with FormatException', () {
      final cases = <String, String>{
        'malformed JSON': '{',
        'non-object root': '[]',
        'missing cldr version':
            '{"currencies":[{"code":"A","name":"A",'
            '"symbol":"A","exponent":0}]}',
        'empty cldr version':
            '{"cldr_version":"","currencies":[{"code":"A","name":"A",'
            '"symbol":"A","exponent":0}]}',
        'non-string cldr version':
            '{"cldr_version":1,"currencies":[{"code":"A","name":"A",'
            '"symbol":"A","exponent":0}]}',
        'missing currencies': '{"cldr_version":"v"}',
        'non-list currencies': '{"cldr_version":"v","currencies":{}}',
        'empty currencies': '{"cldr_version":"v","currencies":[]}',
        'non-object currency': '{"cldr_version":"v","currencies":["A"]}',
        'missing code':
            '{"cldr_version":"v","currencies":'
            '[{"name":"A","symbol":"A","exponent":0}]}',
        'empty code':
            '{"cldr_version":"v","currencies":'
            '[{"code":"","name":"A","symbol":"A","exponent":0}]}',
        'non-string code':
            '{"cldr_version":"v","currencies":'
            '[{"code":1,"name":"A","symbol":"A","exponent":0}]}',
        'missing name':
            '{"cldr_version":"v","currencies":'
            '[{"code":"A","symbol":"A","exponent":0}]}',
        'empty symbol':
            '{"cldr_version":"v","currencies":'
            '[{"code":"A","name":"A","symbol":"","exponent":0}]}',
        'negative exponent':
            '{"cldr_version":"v","currencies":'
            '[{"code":"A","name":"A","symbol":"A","exponent":-1}]}',
        'large exponent':
            '{"cldr_version":"v","currencies":'
            '[{"code":"A","name":"A","symbol":"A","exponent":5}]}',
        'non-integer exponent':
            '{"cldr_version":"v","currencies":'
            '[{"code":"A","name":"A","symbol":"A","exponent":2.5}]}',
        'duplicate code':
            '{"cldr_version":"v","currencies":['
            '{"code":"A","name":"A","symbol":"A","exponent":0},'
            '{"code":"A","name":"B","symbol":"B","exponent":2}]}',
      };
      for (final entry in cases.entries) {
        expect(
          () => CurrencyCatalog.load(entry.value),
          throwsFormatException,
          reason: entry.key,
        );
      }
    });
  });
}
