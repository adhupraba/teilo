import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ledger domain sources never use floating point APIs', () {
    final root = Directory('lib/core/ledger');
    expect(root.existsSync(), isTrue);
    final sources = root
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'))
        .toList();
    expect(sources, isNotEmpty);

    final forbidden = <String, RegExp>{
      'double keyword': RegExp(r'\bdouble\b'),
      'toDouble': RegExp(r'\btoDouble\b'),
      'double.parse': RegExp(r'\bdouble\s*\.\s*parse\b'),
      'num.parse': RegExp(r'\bnum\s*\.\s*parse\b'),
      'parseDouble': RegExp(r'\bparseDouble\b'),
    };

    for (final file in sources) {
      final source = file.readAsStringSync();
      for (final entry in forbidden.entries) {
        expect(
          entry.value.hasMatch(source),
          isFalse,
          reason: '${file.path} contains forbidden ${entry.key}',
        );
      }
    }
  });
}
