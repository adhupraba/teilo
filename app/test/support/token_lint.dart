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

final List<({String name, RegExp pattern})> _alphaPatterns =
    <({String name, RegExp pattern})>[
      (
        name: 'withValues(alpha: literal)',
        pattern: RegExp(r'\bwithValues\s*\(\s*alpha:[^,)]*\d'),
      ),
      (
        name: 'withOpacity(literal)',
        pattern: RegExp(r'\bwithOpacity\s*\([^)]*\d'),
      ),
      (name: 'withAlpha(literal)', pattern: RegExp(r'\bwithAlpha\s*\([^)]*\d')),
    ];

const List<String> _geometryProperties = <String>[
  'width',
  'height',
  'minWidth',
  'minHeight',
  'maxWidth',
  'maxHeight',
  'widthFactor',
  'heightFactor',
  'dimension',
  'fontSize',
  'letterSpacing',
  'blurRadius',
  'spreadRadius',
  'blurSigma',
  'strokeWidth',
  'borderWidth',
  'radius',
  'borderRadius',
  'padding',
  'margin',
  'left',
  'top',
  'right',
  'bottom',
  'spacing',
  'runSpacing',
  'size',
  'opacity',
  'scale',
  'scaleX',
  'scaleY',
  'offset',
  'begin',
  'end',
  'indent',
  'elevation',
  'thickness',
];

final RegExp _geometryPropertyPattern = RegExp(
  '\\b(${_geometryProperties.join('|')})\\s*:',
);

final RegExp _geometryCallPattern = RegExp(
  r'\b(?:TeiloBorders\.(?:all|top|bottom)|EdgeInsets\.(?:all|symmetric|only|fromLTRB)|'
  r'Offset|Alignment|TextStyle|SizedBox|BorderRadius\.(?:all|only|vertical|horizontal)|'
  r'Border\.all|Radius\.elliptical|DrawCheck)\s*\(',
);

final RegExp _numberPattern = RegExp(
  r'(?<![A-Za-z0-9_.])-?(?:\d+\.\d+|\.\d+|\d+)(?![A-Za-z0-9_])',
);

String _stripStringsAndComments(String line) {
  final buffer = StringBuffer();
  var quote = '';
  var escaped = false;
  var inLineComment = false;
  for (var i = 0; i < line.length; i++) {
    final char = line[i];
    if (inLineComment) {
      break;
    }
    if (quote.isNotEmpty) {
      if (escaped) {
        escaped = false;
      } else if (char == r'\\') {
        escaped = true;
      } else if (char == quote) {
        quote = '';
        buffer.write(char);
      }
      continue;
    }
    if (char == '/' && i + 1 < line.length && line[i + 1] == '/') {
      inLineComment = true;
      continue;
    }
    if (char == "'" || char == '"') {
      quote = char;
      buffer.write(char);
      continue;
    }
    buffer.write(char);
  }
  return buffer.toString();
}

bool _hasRawGeometryNumber(String expression) {
  for (final match in _numberPattern.allMatches(expression)) {
    final value = double.tryParse(match.group(0)!);
    if (value == null) {
      continue;
    }
    if (value != 0 && value != 1) {
      return true;
    }
  }
  return false;
}

String _balancedCallBody(String source, int openIndex) {
  var depth = 0;
  for (var i = openIndex; i < source.length; i++) {
    final char = source[i];
    if (char == '(') {
      depth++;
    } else if (char == ')') {
      depth--;
      if (depth == 0) {
        return source.substring(openIndex + 1, i);
      }
    }
  }
  return source.substring(openIndex + 1);
}

String _propertyExpression(String source, int colonIndex) {
  var depth = 0;
  for (var i = colonIndex + 1; i < source.length; i++) {
    final char = source[i];
    if (char == '(' || char == '[' || char == '{') {
      depth++;
    } else if (char == ')' || char == ']' || char == '}') {
      if (depth == 0) {
        return source.substring(colonIndex + 1, i);
      }
      depth--;
    } else if (depth == 0 && (char == ',' || char == ';')) {
      return source.substring(colonIndex + 1, i);
    }
  }
  return source.substring(colonIndex + 1);
}

/// Returns every forbidden literal found in [source].
///
/// The check mirrors the repository token-literal lint: colours, durations,
/// curves and radii must come from `lib/design/tokens/` (or
/// `lib/design/motion/`) instead of being constructed inline. Derived raw
/// alpha numbers and raw geometry/typography length literals (other than 0/1)
/// are also rejected.
List<TokenLiteralHit> scanSourceForLiterals(String source) {
  final hits = <TokenLiteralHit>[];
  final lines = source.split('\n');
  for (var index = 0; index < lines.length; index++) {
    final rawLine = lines[index];
    final stripped = _stripStringsAndComments(rawLine);
    final lineHits = <String>{};
    for (final forbidden in _forbiddenPatterns) {
      if (forbidden.pattern.hasMatch(rawLine)) {
        lineHits.add(forbidden.name);
      }
    }
    for (final alpha in _alphaPatterns) {
      if (alpha.pattern.hasMatch(stripped)) {
        lineHits.add(alpha.name);
      }
    }
    for (final match in _geometryPropertyPattern.allMatches(stripped)) {
      final expression = _propertyExpression(stripped, match.end - 1);
      if (_hasRawGeometryNumber(expression)) {
        lineHits.add('raw geometry/typography literal');
      }
    }
    for (final match in _geometryCallPattern.allMatches(stripped)) {
      final openIndex = stripped.indexOf('(', match.start);
      final body = _balancedCallBody(stripped, openIndex);
      if (_hasRawGeometryNumber(body)) {
        lineHits.add('raw geometry call literal');
      }
    }
    for (final name in lineHits) {
      hits.add(
        TokenLiteralHit(pattern: name, line: index + 1, text: rawLine.trim()),
      );
    }
  }
  return hits;
}

/// Whether a package-relative [path] is subject to the token-literal lint.
///
/// Only Dart files under `lib/` are scanned, excluding the token and motion
/// token directories, operational timing constants under `lib/core/time/`
/// plus generated `*.g.dart` and `*.freezed.dart` files.
bool isTokenLiteralLintScannedPath(String path) {
  final normalized = path.replaceAll(RegExp(r'\\'), '/');
  if (!normalized.startsWith('lib/') || !normalized.endsWith('.dart')) {
    return false;
  }
  if (normalized.startsWith('lib/design/tokens/') ||
      normalized.startsWith('lib/design/motion/') ||
      normalized.startsWith('lib/core/time/')) {
    return false;
  }
  if (normalized.endsWith('.g.dart') || normalized.endsWith('.freezed.dart')) {
    return false;
  }
  return true;
}
