import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Locale;

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/source/line_info.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teilo/core/sync/conflict.dart';
import 'package:teilo/features/common/presentation/notice_copy.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

import 'copy_fixture.dart';

/// Technical literal allowlist keys are `<relative-path>::<literal>`.
///
/// Every entry must carry an explicit non-UI reason. Keep this list empty by
/// default; only non-UI/debug/technical constants belong here.
const Map<String, String> hardcodedLiteralAllowlist = <String, String>{
  'lib/design/components/teilo_amount_keypad.dart::delete':
      'Internal keypad key id; the visible/semantic label comes from '
      'l10n.keypadDelete.',
};

const Set<String> _userFacingNamedParams = <String>{
  'label',
  'semanticLabel',
  'semanticValue',
  'increasedValue',
  'decreasedValue',
  'onTapHint',
  'onLongPressHint',
  'tooltip',
  'tooltipMessage',
  'message',
  'title',
  'subtitle',
  'body',
  'text',
  'helperText',
  'errorText',
  'hintText',
  'labelText',
  'placeholder',
  'cancelLabel',
  'doneLabel',
  'dismissLabel',
  'dismissSemanticLabel',
  'clearSemanticLabel',
  'decSemanticLabel',
  'incSemanticLabel',
  'onBusyLabel',
  'kicker',
  'lede',
  'meta',
  'description',
  'note',
  'heading',
  'caption',
  'hint',
  'prefixText',
  'suffixText',
  'counterText',
  'actionLabel',
  'emptyLabel',
  'confirmLabel',
  'content',
};

const Map<String, int> _userFacingPositionalArity = <String, int>{
  'Text': 1,
  'SelectableText': 1,
  'TeiloKey': 1,
  'TeiloCta': 1,
  'TeiloTextButton': 1,
  'TeiloField': 1,
  'TeiloOfflineStrip': 1,
  'TeiloNoticeToast': 1,
  'TeiloEmptyCard': 2,
  'AuthNote': 1,
  'AuthErrorCard': 1,
};

final RegExp _hasLetter = RegExp('[A-Za-z]');
final RegExp _l10nDeclaration = RegExp(
  r'AppLocalizations\??\s+([A-Za-z_][A-Za-z0-9_]*)',
);

/// One detected hardcoded user-facing string literal.
class _HardcodedLiteral {
  const new({
    required this.path,
    required this.line,
    required this.literal,
    required this.call,
    required this.param,
  });

  final String path;
  final int line;
  final String literal;
  final String call;
  final String param;

  @override
  String toString() {
    return '$path:$line $call($param: $literal)';
  }
}

/// Collects string-like initializers for simple variables and constants in a
/// compilation unit so UI calls passing them can be checked.
class _DeclaredStringCollector extends RecursiveAstVisitor<void> {
  new(this.declared, this.nonLiteralNames);

  final Map<String, Set<String>> declared;
  final Set<String> nonLiteralNames;

  @override
  void visitVariableDeclaration(VariableDeclaration node) {
    final initializer = node.initializer;
    if (initializer != null) {
      final name = node.name.lexeme;
      final text = _singleLiteralText(initializer, declared, nonLiteralNames);
      if (text == null) {
        if (initializer is! SimpleIdentifier) {
          nonLiteralNames.add(name);
        }
      } else {
        declared.putIfAbsent(name, () => <String>{}).add(text);
      }
    }
    super.visitVariableDeclaration(node);
  }
}

/// Extracts literal text from a single expression, or `null` when the
/// expression does not carry a statically known string fragment.
String? _singleLiteralText(
  Expression expression,
  Map<String, Set<String>> declared,
  Set<String> nonLiteralNames,
) {
  if (expression is SimpleStringLiteral) {
    return expression.value;
  }
  if (expression is StringInterpolation) {
    final buffer = StringBuffer();
    for (final element in expression.elements) {
      if (element is InterpolationString) {
        buffer.write(element.value);
      }
    }
    return buffer.toString();
  }
  if (expression is AdjacentStrings) {
    final buffer = StringBuffer();
    for (final string in expression.strings) {
      final text = _singleLiteralText(string, declared, nonLiteralNames);
      if (text != null) {
        buffer.write(text);
      }
    }
    return buffer.toString();
  }
  if (expression is ParenthesizedExpression) {
    return _singleLiteralText(expression.expression, declared, nonLiteralNames);
  }
  if (expression is BinaryExpression && expression.operator.lexeme == '+') {
    final left = _singleLiteralText(
      expression.leftOperand,
      declared,
      nonLiteralNames,
    );
    final right = _singleLiteralText(
      expression.rightOperand,
      declared,
      nonLiteralNames,
    );
    if (left == null && right == null) {
      return null;
    }
    return '${left ?? ''}${right ?? ''}';
  }
  if (expression is SimpleIdentifier) {
    final name = expression.name;
    if (nonLiteralNames.contains(name)) {
      return null;
    }
    final values = declared[name];
    if (values != null && values.length == 1) {
      return values.single;
    }
  }
  return null;
}

/// Returns all static string fragments reachable from [expression], unwrapping
/// ternaries, concatenation, parentheses, identifiers and collection literals.
List<String> _literalTexts(
  Expression expression,
  Map<String, Set<String>> declared,
  Set<String> nonLiteralNames,
) {
  if (expression is ParenthesizedExpression) {
    return _literalTexts(expression.expression, declared, nonLiteralNames);
  }
  if (expression is ConditionalExpression) {
    return <String>[
      ..._literalTexts(expression.thenExpression, declared, nonLiteralNames),
      ..._literalTexts(expression.elseExpression, declared, nonLiteralNames),
    ];
  }
  if (expression is ListLiteral) {
    return <String>[
      for (final element in expression.elements)
        if (element is Expression)
          ..._literalTexts(element, declared, nonLiteralNames),
    ];
  }
  if (expression is SetOrMapLiteral) {
    return <String>[
      for (final element in expression.elements)
        ...switch (element) {
          Expression() => _literalTexts(element, declared, nonLiteralNames),
          MapLiteralEntry() => <String>[
            ..._literalTexts(element.key, declared, nonLiteralNames),
            ..._literalTexts(element.value, declared, nonLiteralNames),
          ],
          _ => const <String>[],
        },
    ];
  }
  if (expression is IndexExpression && expression.target != null) {
    return _literalTexts(expression.target!, declared, nonLiteralNames);
  }
  if (expression is SimpleIdentifier) {
    final name = expression.name;
    if (!nonLiteralNames.contains(name)) {
      final values = declared[name];
      if (values != null && values.isNotEmpty) {
        return values.toList(growable: false);
      }
    }
  }
  final single = _singleLiteralText(expression, declared, nonLiteralNames);
  return single == null ? const <String>[] : <String>[single];
}

/// Collects user-facing calls and l10n key accesses from one compilation unit.
class _SourceScanner extends RecursiveAstVisitor<void> {
  new({
    required this.path,
    required this.lineInfo,
    required this.l10nNames,
    required this.declaredStrings,
    required this.nonLiteralNames,
  });

  final String path;
  final LineInfo lineInfo;
  final Set<String> l10nNames;
  final Map<String, Set<String>> declaredStrings;
  final Set<String> nonLiteralNames;
  final List<_HardcodedLiteral> violations = <_HardcodedLiteral>[];
  final Set<String> usedKeys = <String>{};
  final Set<String> allowedKeysSeen = <String>{};

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    final typeName = node.constructorName.type.name.lexeme;
    final constructorName = node.constructorName.name?.name;
    final callName = constructorName == null
        ? typeName
        : '$typeName.$constructorName';
    _inspectArguments(
      callName: callName,
      typeName: typeName,
      arguments: node.argumentList.arguments,
      offset: node.offset,
    );
    super.visitInstanceCreationExpression(node);
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    final method = node.methodName.name;
    if (_isL10nTarget(node.target?.toSource() ?? '')) {
      usedKeys.add(method);
    }
    _inspectArguments(
      callName: method,
      typeName: method,
      arguments: node.argumentList.arguments,
      offset: node.offset,
    );
    super.visitMethodInvocation(node);
  }

  bool _isUserFacingNamedParam(String callName, String name) {
    if (_userFacingNamedParams.contains(name)) {
      return true;
    }
    return callName == 'Semantics' && name == 'value';
  }

  void _inspectArguments({
    required String callName,
    required String typeName,
    required List<Argument> arguments,
    required int offset,
  }) {
    var positional = 0;
    for (final argument in arguments) {
      if (argument is NamedArgument) {
        final name = argument.name.lexeme;
        if (_isUserFacingNamedParam(callName, name)) {
          _checkExpression(
            argument.argumentExpression,
            callName: callName,
            param: name,
            offset: offset,
          );
        }
      } else {
        final expression = argument.argumentExpression;
        final arity = _userFacingPositionalArity[typeName];
        if (arity != null && positional < arity) {
          _checkExpression(
            expression,
            callName: callName,
            param: 'arg$positional',
            offset: offset,
          );
        }
        positional++;
      }
    }
  }

  void _checkExpression(
    Expression expression, {
    required String callName,
    required String param,
    required int offset,
  }) {
    for (final literal in _literalTexts(
      expression,
      declaredStrings,
      nonLiteralNames,
    )) {
      if (!_hasLetter.hasMatch(literal)) {
        continue;
      }
      final allowKey = '$path::$literal';
      if (hardcodedLiteralAllowlist.containsKey(allowKey)) {
        allowedKeysSeen.add(allowKey);
        continue;
      }
      violations.add(
        _HardcodedLiteral(
          path: path,
          line: lineInfo.getLocation(offset).lineNumber,
          literal: literal,
          call: callName,
          param: param,
        ),
      );
    }
  }

  bool _isL10nTarget(String source) {
    if (l10nNames.contains(source)) {
      return true;
    }
    if (source.startsWith('this.')) {
      final member = source.substring('this.'.length);
      if (l10nNames.contains(member)) {
        return true;
      }
    }
    return source.contains('AppLocalizations.of(') ||
        source.contains('lookupAppLocalizations(');
  }

  @override
  void visitPrefixedIdentifier(PrefixedIdentifier node) {
    if (l10nNames.contains(node.prefix.name)) {
      usedKeys.add(node.identifier.name);
    }
    super.visitPrefixedIdentifier(node);
  }

  @override
  void visitPropertyAccess(PropertyAccess node) {
    if (_isL10nTarget(node.target?.toSource() ?? '')) {
      usedKeys.add(node.propertyName.name);
    }
    super.visitPropertyAccess(node);
  }
}

class _IcuValidation {
  final Set<String> placeholders = <String>{};
  final List<String> errors = <String>[];
  bool hasPlural = false;
}

class _IcuParser {
  new(this.source);

  final String source;
  int _index = 0;

  _IcuValidation parse() {
    final result = _IcuValidation();
    _parseMessage(result, stopAtBrace: false);
    if (_index < source.length) {
      result.errors.add('Unexpected trailing input at $_index');
    }
    return result;
  }

  void _parseMessage(_IcuValidation result, {required bool stopAtBrace}) {
    while (_index < source.length) {
      final char = source[_index];
      if (char == '{') {
        _parseArgument(result);
      } else if (char == '}') {
        if (stopAtBrace) {
          _index++;
          return;
        }
        result.errors.add('Unmatched } at $_index');
        _index++;
      } else {
        _index++;
      }
    }
    if (stopAtBrace) {
      result.errors.add('Unclosed {');
    }
  }

  void _parseArgument(_IcuValidation result) {
    final start = _index;
    _index++; // {
    _skipSpaces();
    final nameStart = _index;
    while (_index < source.length && _isIdentifierChar(source[_index])) {
      _index++;
    }
    final name = source.substring(nameStart, _index);
    if (name.isEmpty) {
      result.errors.add('Missing argument name at $start');
      _skipToArgumentEnd(result);
      return;
    }
    result.placeholders.add(name);
    _skipSpaces();
    if (_index >= source.length) {
      result.errors.add('Unclosed { at $start');
      return;
    }
    final next = source[_index];
    if (next == '}') {
      _index++;
      return;
    }
    if (next != ',') {
      result.errors.add('Unexpected character "$next" at $_index');
      _skipToArgumentEnd(result);
      return;
    }
    _index++; // ,
    _skipSpaces();
    final typeStart = _index;
    while (_index < source.length &&
        source[_index] != ',' &&
        source[_index] != '}') {
      _index++;
    }
    final type = source.substring(typeStart, _index).trim();
    if (_index >= source.length) {
      result.errors.add('Unclosed argument type at $start');
      return;
    }
    if (source[_index] == '}') {
      _index++;
      return;
    }
    _index++; // ,
    if (type == 'plural' || type == 'select' || type == 'selectordinal') {
      if (type == 'plural' || type == 'selectordinal') {
        result.hasPlural = true;
      }
      _parseBranches(
        result,
        requireOther: type == 'plural' || type == 'selectordinal',
        argumentStart: start,
      );
    } else {
      // Simple format type such as number/date/time: skip to matching brace.
      var depth = 1;
      while (_index < source.length && depth > 0) {
        final char = source[_index++];
        if (char == '{') {
          depth++;
        } else if (char == '}') {
          depth--;
        }
      }
      if (depth != 0) {
        result.errors.add('Unclosed format argument at $start');
      }
    }
  }

  void _parseBranches(
    _IcuValidation result, {
    required bool requireOther,
    required int argumentStart,
  }) {
    final selectors = <String>{};
    while (_index < source.length) {
      _skipSpaces();
      if (_index >= source.length) {
        result.errors.add('Unclosed plural/select at $argumentStart');
        return;
      }
      if (source[_index] == '}') {
        _index++;
        if (requireOther && !selectors.contains('other')) {
          result.errors.add('Missing other branch at $argumentStart');
        }
        return;
      }
      final selectorStart = _index;
      while (_index < source.length &&
          source[_index] != '{' &&
          source[_index] != '}') {
        _index++;
      }
      final selector = source.substring(selectorStart, _index).trim();
      if (selector.isEmpty) {
        result.errors.add('Empty branch selector at $selectorStart');
        return;
      }
      selectors.add(selector);
      if (_index >= source.length || source[_index] != '{') {
        result.errors.add('Missing { for branch "$selector" at $_index');
        return;
      }
      _index++; // {
      _parseMessage(result, stopAtBrace: true);
    }
    result.errors.add('Unclosed plural/select at $argumentStart');
  }

  void _skipToArgumentEnd(_IcuValidation result) {
    var depth = 1;
    while (_index < source.length && depth > 0) {
      final char = source[_index++];
      if (char == '{') {
        depth++;
      } else if (char == '}') {
        depth--;
      }
    }
  }

  void _skipSpaces() {
    while (_index < source.length && source[_index].trim().isEmpty) {
      _index++;
    }
  }

  bool _isIdentifierChar(String char) {
    return RegExp('[A-Za-z0-9_]').hasMatch(char);
  }
}

Map<String, dynamic> _loadArb() {
  final file = File('lib/l10n/app_en.arb');
  if (!file.existsSync()) {
    throw StateError('Run from app/ (missing ${file.path})');
  }
  final decoded = jsonDecode(file.readAsStringSync());
  return decoded as Map<String, dynamic>;
}

List<File> _productionFiles() {
  final lib = Directory('lib');
  final files = <File>[];
  for (final entity in lib.listSync(recursive: true)) {
    if (entity is! File || !entity.path.endsWith('.dart')) {
      continue;
    }
    final path = entity.path.replaceAll(RegExp(r'\\'), '/');
    if (path.endsWith('.g.dart') ||
        path.endsWith('.freezed.dart') ||
        path.startsWith('lib/l10n/generated/')) {
      continue;
    }
    files.add(entity);
  }
  files.sort((a, b) => a.path.compareTo(b.path));
  return files;
}

Set<String> _l10nNamesFor(String source) {
  return <String>{
    'l10n',
    '_l10n',
    'localizations',
    ..._l10nDeclaration
        .allMatches(source)
        .map((match) => match.group(1)!)
        .where((name) => name != 'AppLocalizations'),
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final arb = _loadArb();
  final arbKeys = arb.keys.where((key) => !key.startsWith('@')).toSet();
  final metadataKeys = arb.keys
      .where((key) => key.startsWith('@') && key != '@@locale')
      .map((key) => key.substring(1))
      .toSet();

  group('app_en.arb integrity', () {
    test('has no duplicate keys and metadata matches every message', () {
      final raw = File('lib/l10n/app_en.arb').readAsStringSync();
      final keyPattern = RegExp('^  "([^"@][^"]*)":', multiLine: true);
      final seen = <String>{};
      final duplicates = <String>{};
      for (final match in keyPattern.allMatches(raw)) {
        final key = match.group(1)!;
        if (!seen.add(key)) {
          duplicates.add(key);
        }
      }
      expect(duplicates, isEmpty, reason: 'Duplicate ARB keys');

      expect(
        metadataKeys.difference(arbKeys),
        isEmpty,
        reason: 'Orphan @metadata entries',
      );
      expect(
        arbKeys.difference(metadataKeys),
        isEmpty,
        reason: 'Missing @metadata for ARB keys',
      );
      for (final key in arbKeys) {
        final meta = arb['@$key'];
        expect(meta, isA<Map<String, dynamic>>(), reason: key);
        final description = (meta! as Map<String, dynamic>)['description'];
        expect(
          description,
          isA<String>().having(
            (value) => value.trim(),
            'description',
            isNotEmpty,
          ),
          reason: 'Key $key needs a description',
        );
      }
    });

    test('placeholders, ICU syntax and plural branches are valid', () {
      final failures = <String>[];
      final pluralEntries = <String>{};
      for (final key in arbKeys) {
        final value = arb[key] as String;
        final parsed = _IcuParser(value).parse();
        if (parsed.errors.isNotEmpty) {
          failures.addAll(parsed.errors.map((error) => '$key: $error'));
        }
        if (parsed.hasPlural) {
          pluralEntries.add(key);
          if (!value.contains(', plural,')) {
            failures.add('$key: plural flag without plural syntax');
          }
        }
        final meta = arb['@$key']! as Map<String, dynamic>;
        final declaredRaw = meta['placeholders'];
        final declared = declaredRaw == null
            ? const <String>{}
            : (declaredRaw as Map<String, dynamic>).keys.toSet();
        if (declared.length != parsed.placeholders.length ||
            !declared.containsAll(parsed.placeholders)) {
          failures.add(
            '$key: placeholders mismatch declared=$declared '
            'used=${parsed.placeholders}',
          );
        }
        if (declared.isNotEmpty &&
            declared.any((name) => !parsed.placeholders.contains(name))) {
          failures.add('$key: unused declared placeholders $declared');
        }
      }
      expect(failures, isEmpty, reason: failures.join('\n'));
      expect(
        pluralEntries,
        containsAll(pluralFixtureKeys),
        reason: 'Copy fixture plural keys must use ICU plural syntax',
      );
      expect(
        pluralEntries.difference(pluralFixtureKeys),
        isEmpty,
        reason: 'Update pluralFixtureKeys for new ARB plural keys',
      );
      for (final key in pluralFixtureKeys) {
        expect(
          arb[key],
          contains(', plural,'),
          reason: '$key must be an ICU plural',
        );
      }
    });

    test('copy-vs-spec fixture matches every ARB key bidirectionally', () {
      final diff = _copyFixtureDiff(arbKeys, copyFixture);
      expect(
        diff.missing,
        isEmpty,
        reason:
            'Every ARB key must be covered by copyFixture (or added to the '
            'reasoned allowlist): ${diff.missing}',
      );
      expect(
        diff.extra,
        isEmpty,
        reason: 'copyFixture keys missing from app_en.arb: ${diff.extra}',
      );

      final failures = <String>[];
      for (final entry in copyFixture.entries) {
        final key = entry.key;
        final expected = entry.value;
        final actual = arb[key] as String;
        if (actual != expected) {
          failures.add(
            'Copy mismatch for "$key": expected ${jsonEncode(expected)}, '
            'actual ${jsonEncode(actual)}',
          );
        }
      }
      expect(failures, isEmpty, reason: failures.join('\n'));

      for (final screen in screenCopyFixture.entries) {
        expect(
          screen.value,
          isNotEmpty,
          reason: '${screen.key} needs expected copy keys',
        );
        for (final key in screen.value) {
          expect(
            arbKeys,
            contains(key),
            reason: '${screen.key} references missing ARB key "$key"',
          );
          expect(
            copyFixture,
            contains(key),
            reason: '${screen.key} references "$key" without fixture copy',
          );
        }
      }

      final screenKeys = <String>{
        for (final keys in screenCopyFixture.values) ...keys,
      };
      expect(
        screenKeys,
        copyFixture.keys.toSet(),
        reason:
            'Every fixture key must belong to a screen/context and vice '
            'versa',
      );
      expect(
        screenSourceScopes.keys.toSet(),
        screenCopyFixture.keys.toSet(),
        reason: 'Every screen/context needs a production source scope',
      );
      for (final entry in screenSourceScopes.entries) {
        for (final prefix in entry.value) {
          expect(
            FileSystemEntity.typeSync(prefix),
            isNot(FileSystemEntityType.notFound),
            reason: '${entry.key} scope path "$prefix" does not exist',
          );
        }
      }
    });

    test('fixture diff detects new or removed ARB keys', () {
      const fixture = <String, String>{'a': 'A'};
      final added = _copyFixtureDiff(<String>{'a', 'newKey'}, fixture);
      expect(added.missing, <String>{'newKey'});
      expect(added.extra, isEmpty);

      final removed = _copyFixtureDiff(
        <String>{'a'},
        <String, String>{'a': 'A', 'removed': 'X'},
      );
      expect(removed.missing, isEmpty);
      expect(removed.extra, <String>{'removed'});
    });

    test('core typed notice events map through ARB with no raw copy', () {
      final l10n = lookupAppLocalizations(const Locale('en'));
      final events = <NoticeEvent>[
        const NoticeEvent.conflict(
          entityType: 'expense',
          actorUserId: 'bob',
          problemCode: 'conflict_version',
        ),
        const NoticeEvent.conflict(
          entityType: 'expense',
          problemCode: 'member_limit_reached',
        ),
        const NoticeEvent.conflict(
          entityType: 'group_member',
          problemCode: 'balance_not_zero',
        ),
        const NoticeEvent.validationRejected(
          entityType: 'group',
          problemCode: 'group_not_empty',
        ),
        const NoticeEvent.validationRejected(
          entityType: 'group',
          problemCode: 'group_currency_locked',
        ),
        const NoticeEvent.validationRejected(entityType: 'expense'),
        const NoticeEvent.forbidden(entityType: 'expense'),
        const NoticeEvent.alreadyExists(entityType: 'expense'),
        const NoticeEvent.notFound(entityType: 'expense'),
        const NoticeEvent.leftGroup(groupId: 'g1'),
        const NoticeEvent.leftGroup(
          groupId: 'g1',
          entityType: 'expense',
          entityId: 'e1',
        ),
        const NoticeEvent.groupLeft(groupId: 'g1', groupName: 'Lisbon Weekend'),
        const NoticeEvent.groupDeleted(
          groupId: 'g1',
          groupName: 'Lisbon Weekend',
        ),
        const NoticeEvent.refreshFromServer(),
        const NoticeEvent.serverSaved(),
        const NoticeEvent.serverChanged(),
        const NoticeEvent.confirmationEmailResent(email: 'alice@example.com'),
        const NoticeEvent.profileSaved(),
        const NoticeEvent.accountDeleted(),
        const NoticeEvent.accountDeleteFailed(offline: true),
        const NoticeEvent.accountDeleteFailed(),
        const NoticeEvent.syncFailed(),
        const NoticeEvent.signOutFailed(),
        const NoticeEvent.signedOutDiscarded(),
        const NoticeEvent.notificationTargetUnavailable(),
      ];

      const names = NoticeNames(
        actorName: 'Bob',
        itemName: 'Dinner at Time Out Market',
      );
      for (final event in events) {
        final copy = noticeCopyForEvent(l10n, event, names: names);
        expect(copy.trim(), isNotEmpty, reason: '${event.runtimeType}');
        expect(copy, isNot(contains('noticeConflict')), reason: 'raw key');
      }
      expect(
        noticeCopyForEvent(
          l10n,
          const NoticeEvent.conflict(entityType: 'expense'),
          names: names,
        ),
        'Dinner at Time Out Market was changed by Bob; your edit was not '
        'applied.',
      );
      expect(
        noticeCopyForEvent(
          l10n,
          const NoticeEvent.conflict(
            entityType: 'expense',
            problemCode: 'member_limit_reached',
          ),
        ),
        l10n.membersErrorMemberLimit,
      );
      expect(
        noticeCopyForEvent(
          l10n,
          const NoticeEvent.validationRejected(
            entityType: 'group',
            problemCode: 'group_not_empty',
          ),
        ),
        l10n.settingsErrorGroupNotEmpty,
      );

      // Core conflict vocabulary carries identifiers only, never notice copy.
      final conflictFile = File('lib/core/sync/conflict.dart');
      final parsed = parseString(
        content: conflictFile.readAsStringSync(),
        path: conflictFile.path,
        throwIfDiagnostics: false,
      );
      final literals = <String>[];
      parsed.unit.accept(_LiteralCollector(literals));
      const allowedTechnical = <String>{
        'ConfirmationEmailResentNotice(email: <redacted>)',
      };
      expect(
        literals.where((literal) => !allowedTechnical.contains(literal)),
        isEmpty,
        reason: 'Unexpected raw string literal in core conflict events',
      );
    });
  });

  group('production source scan', () {
    test('finds no hardcoded user-facing copy and no stale allowlist', () {
      final sources = _scanProductionSources();
      final violations = <_HardcodedLiteral>[
        for (final source in sources) ...source.violations,
      ];
      expect(
        violations,
        isEmpty,
        reason:
            'Hardcoded user-facing copy found (move to app_en.arb or add a '
            'reasoned technical allowlist entry):\n${violations.join('\n')}',
      );
      final seenAllowlist = <String>{
        for (final source in sources) ...source.allowedKeysSeen,
      };
      final stale = _staleAllowlistEntries(
        hardcodedLiteralAllowlist,
        seenAllowlist,
      );
      expect(
        stale,
        isEmpty,
        reason: 'Stale hardcoded-literal allowlist entries: $stale',
      );
      for (final entry in hardcodedLiteralAllowlist.entries) {
        expect(
          entry.value.trim(),
          isNotEmpty,
          reason: 'Allowlist ${entry.key} needs an explicit reason',
        );
      }
    });

    test('scanner self-test catches literals in ternaries, concatenation, '
        'variables, collections and semantic values', () {
      const source = r'''
void demo(bool flag, String prefix) {
  const declaredCopy = 'constant copy';
  Text('hardcoded copy');
  Text(flag ? 'yes copy' : 'no copy');
  Text(('parenthesized copy'));
  Text('concatenated ' + 'copy');
  Text(prefix + ' suffix copy');
  Text(declaredCopy);
  Text(['first copy', 'second copy'][0]);
  TextSpan(text: 'span copy');
  Semantics(value: 'semantic value');
  Semantics(semanticValue: 'semantic value two');
  Semantics(label: ['collection copy', 'other copy']);
  Text(l10n.dynamicCopy);
  Text('${l10n.dynamicCopy} $prefix');
  Text(''.toUpperCase());
}
''';
      final parsed = parseString(
        content: source,
        path: 'synthetic/example.dart',
        throwIfDiagnostics: false,
      );
      expect(parsed.errors, isEmpty);
      final declared = <String, Set<String>>{};
      final nonLiteral = <String>{};
      parsed.unit.accept(_DeclaredStringCollector(declared, nonLiteral));
      final scanner = _SourceScanner(
        path: 'synthetic/example.dart',
        lineInfo: parsed.lineInfo,
        l10nNames: const <String>{'l10n'},
        declaredStrings: declared,
        nonLiteralNames: nonLiteral,
      );
      parsed.unit.accept(scanner);
      final literals = scanner.violations.map((v) => v.literal).toSet();
      expect(
        literals,
        containsAll(<String>{
          'hardcoded copy',
          'yes copy',
          'no copy',
          'parenthesized copy',
          'concatenated copy',
          ' suffix copy',
          'constant copy',
          'first copy',
          'second copy',
          'span copy',
          'semantic value',
          'semantic value two',
          'collection copy',
          'other copy',
        }),
      );
      expect(scanner.violations, isNotEmpty);
      expect(
        literals,
        isNot(contains('dynamicCopy')),
        reason: 'l10n key getters are not hardcoded copy',
      );
      expect(
        scanner.allowedKeysSeen,
        isEmpty,
        reason: 'synthetic source should not hit the production allowlist',
      );
    });

    test('stale allowlist helper detects entries that matched no literal', () {
      const allowlist = <String, String>{
        'lib/example.dart::technical': 'Non-UI technical constant',
      };
      expect(_staleAllowlistEntries(allowlist, const <String>{}), <String>{
        'lib/example.dart::technical',
      });
      expect(
        _staleAllowlistEntries(allowlist, const <String>{
          'lib/example.dart::technical',
        }),
        isEmpty,
      );
    });

    test('every ARB key is used and every used key exists', () {
      final sources = _scanProductionSources();
      final used = <String>{for (final source in sources) ...source.usedKeys};
      final missing = used.difference(arbKeys);
      expect(
        missing,
        isEmpty,
        reason: 'l10n keys used in production but missing from ARB: $missing',
      );

      final unused = arbKeys.difference(used);
      expect(
        unused,
        isEmpty,
        reason: 'Unused ARB keys (remove or use them): $unused',
      );

      // Sanity check: the scan must have found the whole catalogue.
      expect(used.length, greaterThan(600));
    });

    test('every screen fixture key is rendered by its mapped source scope', () {
      final sources = _scanProductionSources();
      final failures = <String>[];
      for (final entry in screenCopyFixture.entries) {
        final screen = entry.key;
        final scopes = screenSourceScopes[screen];
        if (scopes == null || scopes.isEmpty) {
          failures.add('$screen: missing source scope');
          continue;
        }
        for (final key in entry.value) {
          final used = sources.any(
            (source) =>
                source.usedKeys.contains(key) &&
                scopes.any((scope) => _matchesScope(source.path, scope)),
          );
          if (!used) {
            failures.add('$screen: "$key" is not used in $scopes');
          }
        }
      }
      expect(failures, isEmpty, reason: failures.join('\n'));
    });
  });
}

/// Returns allowlist entries that did not match any scanned literal.
Set<String> _staleAllowlistEntries(
  Map<String, String> allowlist,
  Set<String> seen,
) {
  return allowlist.keys.toSet().difference(seen);
}

/// Compares ARB keys and fixture entries in both directions.
({Set<String> missing, Set<String> extra}) _copyFixtureDiff(
  Set<String> arbKeys,
  Map<String, String> fixture,
) {
  return (
    missing: arbKeys.difference(fixture.keys.toSet()),
    extra: fixture.keys.toSet().difference(arbKeys),
  );
}

bool _matchesScope(String path, String prefix) {
  return path == prefix || path.startsWith('$prefix/');
}

class _ScannedSource {
  const new({
    required this.path,
    required this.usedKeys,
    required this.violations,
    required this.allowedKeysSeen,
  });

  final String path;
  final Set<String> usedKeys;
  final List<_HardcodedLiteral> violations;
  final Set<String> allowedKeysSeen;
}

List<_ScannedSource> _scanProductionSources() {
  final results = <_ScannedSource>[];
  for (final file in _productionFiles()) {
    final source = file.readAsStringSync();
    final parsed = parseString(
      content: source,
      path: file.path,
      throwIfDiagnostics: false,
    );
    if (parsed.errors.isNotEmpty) {
      throw StateError('Could not parse ${file.path}: ${parsed.errors}');
    }
    final declared = <String, Set<String>>{};
    final nonLiteral = <String>{};
    parsed.unit.accept(_DeclaredStringCollector(declared, nonLiteral));
    final scanner = _SourceScanner(
      path: file.path,
      lineInfo: parsed.lineInfo,
      l10nNames: _l10nNamesFor(source),
      declaredStrings: declared,
      nonLiteralNames: nonLiteral,
    );
    parsed.unit.accept(scanner);
    results.add(
      _ScannedSource(
        path: file.path,
        usedKeys: scanner.usedKeys,
        violations: scanner.violations,
        allowedKeysSeen: scanner.allowedKeysSeen,
      ),
    );
  }
  return results;
}

class _LiteralCollector extends RecursiveAstVisitor<void> {
  new(this.literals);

  final List<String> literals;

  @override
  void visitImportDirective(ImportDirective node) {}

  @override
  void visitExportDirective(ExportDirective node) {}

  @override
  void visitPartDirective(PartDirective node) {}

  @override
  void visitPartOfDirective(PartOfDirective node) {}

  @override
  void visitSimpleStringLiteral(SimpleStringLiteral node) {
    literals.add(node.value);
    super.visitSimpleStringLiteral(node);
  }

  @override
  void visitStringInterpolation(StringInterpolation node) {
    final buffer = StringBuffer();
    for (final element in node.elements) {
      if (element is InterpolationString) {
        buffer.write(element.value);
      }
    }
    literals.add(buffer.toString());
    super.visitStringInterpolation(node);
  }
}
