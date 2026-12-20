import 'dart:convert';

import 'package:flutter/services.dart';

/// Immutable metadata for one ISO 4217 currency from the pinned fixture.
class Currency {
  /// Creates a currency entry.
  const new({
    required this.code,
    required this.name,
    required this.symbol,
    required this.exponent,
  });

  /// Three-letter ISO 4217 code.
  final String code;

  /// Display name from the currency fixture.
  final String name;

  /// Display symbol from the currency fixture.
  final String symbol;

  /// Number of decimal digits used when displaying and parsing amounts.
  final int exponent;

  @override
  // Currency metadata is immutable; value equality covers every field.
  // ignore: avoid_equals_and_hash_code_on_mutable_classes
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is Currency &&
            other.code == code &&
            other.name == name &&
            other.symbol == symbol &&
            other.exponent == exponent;
  }

  @override
  // Currency metadata is immutable; hashCode matches value equality.
  // ignore: avoid_equals_and_hash_code_on_mutable_classes
  int get hashCode => Object.hash(code, name, symbol, exponent);

  @override
  String toString() => 'Currency($code, exponent $exponent)';
}

/// Immutable catalog of currencies loaded from the bundled fixture.
class CurrencyCatalog {
  // Private constructor; instances come from [CurrencyCatalog.load].
  // ignore: unnecessary_type_name_in_constructor
  CurrencyCatalog._(this.cldrVersion, Map<String, Currency> byCode)
    : _byCode = Map.unmodifiable(byCode),
      _currencies = List.unmodifiable(byCode.values);

  /// Parses a currency fixture JSON document.
  ///
  /// Throws [FormatException] when the document does not match the fixture
  /// schema.
  // Named factory keeps [CurrencyCatalog.load] as the public entry point.
  // ignore: unnecessary_type_name_in_constructor
  factory CurrencyCatalog.load(String json) {
    final dynamic decoded;
    try {
      decoded = jsonDecode(json);
    } on FormatException catch (error) {
      throw FormatException('Invalid currency fixture JSON: ${error.message}');
    }
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Currency fixture must be a JSON object');
    }
    final cldrVersion = decoded['cldr_version'];
    if (cldrVersion is! String || cldrVersion.isEmpty) {
      throw const FormatException(
        'Currency fixture requires a non-empty cldr_version string',
      );
    }
    final rawCurrencies = decoded['currencies'];
    if (rawCurrencies is! List<dynamic>) {
      throw const FormatException(
        'Currency fixture requires a currencies list',
      );
    }
    if (rawCurrencies.isEmpty) {
      throw const FormatException('Currency fixture has no currencies');
    }

    final byCode = <String, Currency>{};
    for (final raw in rawCurrencies) {
      if (raw is! Map<String, dynamic>) {
        throw const FormatException('Currency entry must be a JSON object');
      }
      final code = raw['code'];
      final name = raw['name'];
      final symbol = raw['symbol'];
      final exponent = raw['exponent'];
      if (code is! String ||
          code.isEmpty ||
          name is! String ||
          name.isEmpty ||
          symbol is! String ||
          symbol.isEmpty ||
          exponent is! int ||
          exponent < 0 ||
          exponent > 4) {
        throw FormatException('Invalid currency entry: $raw');
      }
      if (byCode.containsKey(code)) {
        throw FormatException('Duplicate currency code: $code');
      }
      byCode[code] = Currency(
        code: code,
        name: name,
        symbol: symbol,
        exponent: exponent,
      );
    }
    return CurrencyCatalog._(cldrVersion, byCode);
  }

  /// Asset path of the pinned currency fixture.
  static const String assetPath = 'assets/fixtures/currencies.json';

  /// CLDR version recorded in the fixture.
  final String cldrVersion;

  final Map<String, Currency> _byCode;
  final List<Currency> _currencies;

  /// All currencies in fixture order as an immutable list.
  List<Currency> get currencies => _currencies;

  /// Number of loaded currencies.
  int get length => _currencies.length;

  /// Returns the currency with [code], or null when it is unknown.
  Currency? lookup(String code) => _byCode[code];

  /// Loads the pinned currency fixture from bundled assets.
  static Future<CurrencyCatalog> fromAsset() async {
    final raw = await rootBundle.loadString(assetPath);
    return CurrencyCatalog.load(raw);
  }
}
