import 'dart:convert';
import 'dart:io';

/// A decoded top-level JSON object fixture.
typedef FixtureMap = Map<String, dynamic>;

/// Package-relative path of the synced split-vector fixture.
const String splitVectorsFixturePath =
    'test/fixtures/ledger/split-vectors.json';

/// Package-relative path of the synced currencies asset fixture.
const String currenciesFixturePath = 'assets/fixtures/currencies.json';

/// Loads the synced split-vector fixture as a decoded JSON object.
Future<FixtureMap> loadSplitVectorsFixture() {
  return loadJsonFixture(splitVectorsFixturePath);
}

/// Loads the synced currencies fixture as a decoded JSON object.
Future<FixtureMap> loadCurrenciesFixture() {
  return loadJsonFixture(currenciesFixturePath);
}

/// Reads and decodes a JSON object fixture at [path], relative to the app
/// package root (the working directory during `flutter test`).
///
/// Missing files surface as [FileSystemException]; non-object JSON throws
/// [FormatException].
Future<FixtureMap> loadJsonFixture(String path) async {
  final source = await File(path).readAsString();
  final decoded = jsonDecode(source);
  if (decoded is! Map<String, dynamic>) {
    throw FormatException('Expected a JSON object fixture at $path');
  }
  return decoded;
}
