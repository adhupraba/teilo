/// One forbidden colour, duration, curve or radius literal in a Dart source.
class TokenLiteralHit {
  /// Creates a hit for [pattern] found on 1-based [line].
  const new({required this.pattern, required this.line, required this.text});

  /// Human-readable name of the forbidden pattern that matched.
  final String pattern;

  /// 1-based line number in the scanned source.
  final int line;

  /// Trimmed source line containing the hit.
  final String text;

  @override
  String toString() => '$pattern (line $line): $text';
}

final List<({String name, RegExp pattern})> _forbiddenPatterns =
    <({String name, RegExp pattern})>[
      (name: 'Color(0x', pattern: RegExp(r'\bColor\s*\(\s*0x')),
      (name: 'Color.fromARGB', pattern: RegExp(r'\bColor\.fromARGB\b')),
      (name: 'Color.fromRGBO', pattern: RegExp(r'\bColor\.fromRGBO?\b')),
      (name: 'Color.from', pattern: RegExp(r'\bColor\.from\b')),
      (name: 'Colors.', pattern: RegExp(r'\bColors\.')),
      (name: 'Duration(', pattern: RegExp(r'\bDuration\s*\(')),
      (name: 'Duration.zero', pattern: RegExp(r'\bDuration\.zero\b')),
      (name: 'Cubic(', pattern: RegExp(r'\bCubic\s*\(')),
      (name: 'Curves.', pattern: RegExp(r'\bCurves\.')),
      (name: 'Radius.circular', pattern: RegExp(r'\bRadius\.circular\b')),
      (
        name: 'BorderRadius.circular',
        pattern: RegExp(r'\bBorderRadius\.circular\b'),
      ),
    ];

/// Returns every forbidden literal found in [source].
///
/// The check mirrors the repository token-literal lint: colours, durations,
/// curves and radii must come from `lib/design/tokens/` (or
/// `lib/design/motion/`) instead of being constructed inline.
List<TokenLiteralHit> scanSourceForLiterals(String source) {
  final hits = <TokenLiteralHit>[];
  final lines = source.split('\n');
  for (var index = 0; index < lines.length; index++) {
    final line = lines[index];
    for (final forbidden in _forbiddenPatterns) {
      if (forbidden.pattern.hasMatch(line)) {
        hits.add(
          TokenLiteralHit(
            pattern: forbidden.name,
            line: index + 1,
            text: line.trim(),
          ),
        );
      }
    }
  }
  return hits;
}

/// Whether a package-relative [path] is subject to the token-literal lint.
///
/// Only Dart files under `lib/` are scanned, excluding the token and motion
/// token directories plus generated `*.g.dart` and `*.freezed.dart` files.
bool isTokenLiteralLintScannedPath(String path) {
  final normalized = path.replaceAll(RegExp(r'\\'), '/');
  if (!normalized.startsWith('lib/') || !normalized.endsWith('.dart')) {
    return false;
  }
  if (normalized.startsWith('lib/design/tokens/') ||
      normalized.startsWith('lib/design/motion/')) {
    return false;
  }
  if (normalized.endsWith('.g.dart') || normalized.endsWith('.freezed.dart')) {
    return false;
  }
  return true;
}
