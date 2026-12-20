import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../support/token_lint.dart';

void main() {
  group('scanSourceForLiterals', () {
    test('accepts empty and token-only source', () {
      expect(scanSourceForLiterals(''), isEmpty);
      expect(
        scanSourceForLiterals(
          'const colour = TeiloColors.paper;\n'
          'const motion = TeiloMotion.quick;\n',
        ),
        isEmpty,
      );
    });

    test('reports every forbidden literal constructor', () {
      const source = '''
final a = Color(0xFF000000);
final b = Color.fromARGB(255, 0, 0, 0);
final c = Color.fromRGBO(1, 2, 3, 1);
final d = Colors.white;
final e = Duration(milliseconds: 5);
final f = Duration.zero;
final g = Cubic(0.1, 0.2, 0.3, 0.4);
final h = Curves.easeInOut;
final i = Radius.circular(7);
final j = BorderRadius.circular(7);
''';
      final hits = scanSourceForLiterals(source);

      expect(
        hits.map((hit) => hit.line).toSet(),
        containsAll(<int>[1, 2, 3, 4, 5, 6, 7, 8, 9, 10]),
      );
      expect(
        hits.map((hit) => hit.pattern).toSet(),
        containsAll(<String>[
          'Color(0x',
          'Color.fromARGB',
          'Color.fromRGBO',
          'Colors.',
          'Duration(',
          'Duration.zero',
          'Cubic(',
          'Curves.',
          'Radius.circular',
          'BorderRadius.circular',
        ]),
      );
    });

    test('reports derived raw alpha and raw geometry literals', () {
      const source = '''
final a = TeiloColors.paper.withValues(alpha: 0.5);
final b = TeiloColors.paper.withOpacity(0.4);
final c = SizedBox(width: 12, height: TeiloSizes.key);
const d = EdgeInsets.all(4);
const e = TeiloBorders.all(18);
final f = TextStyle(fontSize: 14);
const g = Offset(0, 18);
const ok = SizedBox(width: 0, height: 1);
final okAlpha = TeiloColors.paper.withValues(alpha: TeiloAlphas.paperTint);
''';
      final hits = scanSourceForLiterals(source);
      expect(hits.map((hit) => hit.line).toSet(), <int>{1, 2, 3, 4, 5, 6, 7});
      expect(
        hits.map((hit) => hit.pattern).toSet(),
        containsAll(<String>[
          'withValues(alpha: literal)',
          'withOpacity(literal)',
          'raw geometry/typography literal',
          'raw geometry call literal',
        ]),
      );
    });
  });

  group('isTokenLiteralLintScannedPath', () {
    test('scans lib sources but excludes tokens, motion, operational time and '
        'generated code', () {
      expect(
        isTokenLiteralLintScannedPath('lib/features/home/row.dart'),
        isTrue,
      );
      expect(isTokenLiteralLintScannedPath('lib/app/app.dart'), isTrue);
      expect(
        isTokenLiteralLintScannedPath('lib/core/api/api_client.dart'),
        isTrue,
      );
      expect(
        isTokenLiteralLintScannedPath('lib/design/tokens/teilo_colors.dart'),
        isFalse,
      );
      expect(
        isTokenLiteralLintScannedPath('lib/design/motion/flash.dart'),
        isFalse,
      );
      expect(
        isTokenLiteralLintScannedPath('lib/core/time/operational_timings.dart'),
        isFalse,
      );
      expect(isTokenLiteralLintScannedPath('lib/core/model.g.dart'), isFalse);
      expect(
        isTokenLiteralLintScannedPath('lib/core/model.freezed.dart'),
        isFalse,
      );
      expect(isTokenLiteralLintScannedPath('test/app_boot_test.dart'), isFalse);
    });
  });

  group('repository lib lint', () {
    test('has no forbidden literals outside token directories', () {
      final libDirectory = Directory('lib');
      expect(libDirectory.existsSync(), isTrue);

      final offenders = <String>[];
      var scanned = 0;
      for (final entity in libDirectory.listSync(
        recursive: true,
        followLinks: false,
      )) {
        if (entity is! File) {
          continue;
        }
        final relative = entity.path.replaceAll(RegExp(r'\\'), '/');
        if (!isTokenLiteralLintScannedPath(relative)) {
          continue;
        }
        scanned++;
        final source = entity.readAsStringSync();
        for (final hit in scanSourceForLiterals(source)) {
          offenders.add('$relative:${hit.line} ${hit.pattern} - ${hit.text}');
        }
      }

      expect(scanned, greaterThan(0));
      expect(offenders, isEmpty, reason: offenders.join('\n'));
    });
  });
}
