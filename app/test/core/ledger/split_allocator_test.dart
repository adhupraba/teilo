import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:teilo/core/ledger/split_allocator.dart';

String _user(int n) =>
    '00000000-0000-7000-8000-${n.toRadixString(16).padLeft(12, '0')}';

void main() {
  group('SplitAllocator fixtures', () {
    test('matches every shared vector through canonicalSplit and allocate', () {
      final raw = jsonDecode(
        File('test/fixtures/ledger/split-vectors.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      expect(raw['version'], 1);
      expect(raw['members'], hasLength(4));
      final cases = raw['cases'] as List<dynamic>;
      expect(cases, isNotEmpty);

      for (final rawCase in cases.cast<Map<String, dynamic>>()) {
        final name = rawCase['name'] as String;
        final modeName = rawCase['mode'] as String;
        final mode = SplitMode.values.byName(modeName);
        final total = rawCase['total'] as int;
        final expected = (rawCase['expected'] as Map<String, dynamic>).map(
          (key, value) => MapEntry(key, value as int),
        );
        final rawInputs = rawCase['inputs'] as List<dynamic>;
        final inputs = <SplitInput>[];
        final weights = <Weight>[];

        for (final rawInput in rawInputs.cast<Map<String, dynamic>>()) {
          final userId = rawInput['user_id'] as String;
          final weight = rawInput['weight'] as int?;
          switch (mode) {
            case SplitMode.equal:
              inputs.add(
                SplitInput(userId: userId, amountMinor: expected[userId]!),
              );
              weights.add(Weight(userId: userId, weight: weight!));
            case SplitMode.percent:
            case SplitMode.shares:
              inputs.add(
                SplitInput(
                  userId: userId,
                  amountMinor: expected[userId]!,
                  inputValue: weight,
                ),
              );
              weights.add(Weight(userId: userId, weight: weight!));
            case SplitMode.exact:
              inputs.add(
                SplitInput(
                  userId: userId,
                  amountMinor: rawInput['amount_minor'] as int,
                ),
              );
          }
        }

        final got = SplitAllocator.canonicalSplit(mode, total, inputs);
        expect(got, expected, reason: '$name canonicalSplit');
        if (mode != SplitMode.exact) {
          expect(
            SplitAllocator.allocate(total, weights),
            expected,
            reason: '$name allocate',
          );
        }
      }
    });
  });

  group('SplitAllocator.allocate', () {
    test('handles zero total, single user and max bounds', () {
      expect(
        SplitAllocator.allocate(0, const [
          Weight(userId: 'a', weight: 5),
          Weight(userId: 'b', weight: 0),
        ]),
        {'a': 0, 'b': 0},
      );
      expect(
        SplitAllocator.allocate(1000, const [Weight(userId: 'a', weight: 3)]),
        {'a': 1000},
      );
      expect(
        SplitAllocator.allocate(999999999999, const [
          Weight(userId: 'a', weight: 1000000),
        ]),
        {'a': 999999999999},
      );
      expect(
        SplitAllocator.allocate(999999999999, const [
          Weight(userId: 'a', weight: 1000000),
          Weight(userId: 'b', weight: 1000000),
          Weight(userId: 'c', weight: 1000000),
        ]),
        {'a': 333333333333, 'b': 333333333333, 'c': 333333333333},
      );
    });

    test('breaks remainder ties by ascending user id ignoring input order', () {
      expect(
        SplitAllocator.allocate(1, const [
          Weight(userId: 'c', weight: 1),
          Weight(userId: 'a', weight: 1),
          Weight(userId: 'b', weight: 1),
        ]),
        {'a': 1, 'b': 0, 'c': 0},
      );
      expect(
        SplitAllocator.allocate(100, const [
          Weight(userId: 'c', weight: 0),
          Weight(userId: 'b', weight: 1),
          Weight(userId: 'a', weight: 1),
        ]),
        {'a': 50, 'b': 50, 'c': 0},
      );
      expect(
        SplitAllocator.allocate(1000, const [
          Weight(userId: 'c', weight: 3334),
          Weight(userId: 'a', weight: 3333),
          Weight(userId: 'b', weight: 3333),
        ]),
        {'a': 333, 'b': 333, 'c': 334},
      );
    });

    test('rejects invalid inputs', () {
      final cases = <String, void Function()>{
        'negative total': () =>
            SplitAllocator.allocate(-1, const [Weight(userId: 'a', weight: 1)]),
        'total above max': () => SplitAllocator.allocate(1000000000000, const [
          Weight(userId: 'a', weight: 1),
        ]),
        'no weights': () => SplitAllocator.allocate(100, const []),
        'negative weight': () => SplitAllocator.allocate(100, const [
          Weight(userId: 'a', weight: -1),
        ]),
        'weight above max': () => SplitAllocator.allocate(100, const [
          Weight(userId: 'a', weight: 1000001),
        ]),
        'all zero weights': () => SplitAllocator.allocate(100, const [
          Weight(userId: 'a', weight: 0),
        ]),
        'duplicate user': () => SplitAllocator.allocate(100, const [
          Weight(userId: 'a', weight: 1),
          Weight(userId: 'a', weight: 1),
        ]),
      };
      for (final entry in cases.entries) {
        expect(entry.value, throwsA(isA<InvalidSplit>()), reason: entry.key);
      }
      expect(const InvalidSplit('bad').toString(), contains('InvalidSplit'));
      expect(
        const AllocationMismatch('mismatch').toString(),
        contains('AllocationMismatch'),
      );
    });

    test('conserves total and is order independent over random inputs', () {
      final random = Random(20261219);
      for (var iteration = 0; iteration < 1000; iteration++) {
        final count = 1 + random.nextInt(8);
        final total = random.nextInt(1000000);
        final weights = List<int>.generate(
          count,
          (_) => random.nextInt(1000001),
        );
        if (weights.every((weight) => weight == 0)) {
          weights[random.nextInt(count)] = 1;
        }
        final inputs = List<Weight>.generate(
          count,
          (index) => Weight(userId: _user(index + 1), weight: weights[index]),
        );

        final first = SplitAllocator.allocate(total, inputs);
        expect(first.values.fold<int>(0, (sum, amount) => sum + amount), total);
        expect(first.keys, hasLength(count));
        for (final input in inputs) {
          final amount = first[input.userId];
          expect(amount, isNotNull);
          expect(amount, greaterThanOrEqualTo(0));
          if (input.weight == 0) {
            expect(amount, 0);
          }
        }

        final shuffled = List<Weight>.of(inputs)..shuffle(random);
        expect(SplitAllocator.allocate(total, shuffled), first);
      }
    });
  });

  group('SplitAllocator.canonicalSplit', () {
    test('equal validates and recomputes', () {
      expect(
        SplitAllocator.canonicalSplit(SplitMode.equal, 1000, const [
          SplitInput(userId: 'a', amountMinor: 500),
          SplitInput(userId: 'b', amountMinor: 500),
        ]),
        {'a': 500, 'b': 500},
      );
      expect(
        () => SplitAllocator.canonicalSplit(SplitMode.equal, 1000, const [
          SplitInput(userId: 'a', amountMinor: 501),
          SplitInput(userId: 'b', amountMinor: 499),
        ]),
        throwsA(isA<AllocationMismatch>()),
      );
      expect(
        () => SplitAllocator.canonicalSplit(SplitMode.equal, 1000, const [
          SplitInput(userId: 'a', amountMinor: 1000, inputValue: 1),
        ]),
        throwsA(isA<InvalidSplit>()),
      );
    });

    test('percent validates basis points and recomputes', () {
      expect(
        SplitAllocator.canonicalSplit(SplitMode.percent, 1000, const [
          SplitInput(userId: 'a', amountMinor: 333, inputValue: 3333),
          SplitInput(userId: 'b', amountMinor: 333, inputValue: 3333),
          SplitInput(userId: 'c', amountMinor: 334, inputValue: 3334),
        ]),
        {'a': 333, 'b': 333, 'c': 334},
      );
      expect(
        () => SplitAllocator.canonicalSplit(SplitMode.percent, 1000, const [
          SplitInput(userId: 'a', amountMinor: 334, inputValue: 3333),
          SplitInput(userId: 'b', amountMinor: 333, inputValue: 3333),
          SplitInput(userId: 'c', amountMinor: 333, inputValue: 3334),
        ]),
        throwsA(isA<AllocationMismatch>()),
      );
      final invalid = <String, List<SplitInput>>{
        'missing value': const [
          SplitInput(userId: 'a', amountMinor: 1000),
          SplitInput(userId: 'b', amountMinor: 0, inputValue: 10000),
        ],
        'negative value': const [
          SplitInput(userId: 'a', amountMinor: 0, inputValue: -1),
          SplitInput(userId: 'b', amountMinor: 1000, inputValue: 10001),
        ],
        'above max': const [
          SplitInput(userId: 'a', amountMinor: 1000, inputValue: 10001),
          SplitInput(userId: 'b', amountMinor: 0, inputValue: 0),
        ],
        'sum below': const [
          SplitInput(userId: 'a', amountMinor: 1000, inputValue: 5000),
          SplitInput(userId: 'b', amountMinor: 0, inputValue: 4999),
        ],
        'sum above': const [
          SplitInput(userId: 'a', amountMinor: 1000, inputValue: 5000),
          SplitInput(userId: 'b', amountMinor: 0, inputValue: 5001),
        ],
      };
      for (final entry in invalid.entries) {
        expect(
          () => SplitAllocator.canonicalSplit(
            SplitMode.percent,
            1000,
            entry.value,
          ),
          throwsA(isA<InvalidSplit>()),
          reason: entry.key,
        );
      }
    });

    test('shares validates share units and recomputes', () {
      expect(
        SplitAllocator.canonicalSplit(SplitMode.shares, 100, const [
          SplitInput(userId: 'a', amountMinor: 0, inputValue: 0),
          SplitInput(userId: 'b', amountMinor: 50, inputValue: 1),
          SplitInput(userId: 'c', amountMinor: 50, inputValue: 1),
        ]),
        {'a': 0, 'b': 50, 'c': 50},
      );
      expect(
        SplitAllocator.canonicalSplit(SplitMode.shares, 100, const [
          SplitInput(userId: 'a', amountMinor: 50, inputValue: 1000000),
          SplitInput(userId: 'b', amountMinor: 50, inputValue: 1000000),
        ]),
        {'a': 50, 'b': 50},
      );
      expect(
        () => SplitAllocator.canonicalSplit(SplitMode.shares, 100, const [
          SplitInput(userId: 'a', amountMinor: 34, inputValue: 1),
          SplitInput(userId: 'b', amountMinor: 33, inputValue: 1),
          SplitInput(userId: 'c', amountMinor: 32, inputValue: 1),
        ]),
        throwsA(isA<AllocationMismatch>()),
      );
      final invalid = <String, List<SplitInput>>{
        'missing value': const [
          SplitInput(userId: 'a', amountMinor: 100),
          SplitInput(userId: 'b', amountMinor: 0, inputValue: 1),
        ],
        'negative value': const [
          SplitInput(userId: 'a', amountMinor: 0, inputValue: -1),
          SplitInput(userId: 'b', amountMinor: 100, inputValue: 2),
        ],
        'above max': const [
          SplitInput(userId: 'a', amountMinor: 100, inputValue: 1000001),
        ],
        'all zero': const [
          SplitInput(userId: 'a', amountMinor: 0, inputValue: 0),
          SplitInput(userId: 'b', amountMinor: 0, inputValue: 0),
        ],
      };
      for (final entry in invalid.entries) {
        expect(
          () =>
              SplitAllocator.canonicalSplit(SplitMode.shares, 100, entry.value),
          throwsA(isA<InvalidSplit>()),
          reason: entry.key,
        );
      }
    });

    test('exact accepts declared amounts and rejects mismatches', () {
      expect(
        SplitAllocator.canonicalSplit(SplitMode.exact, 1000, const [
          SplitInput(userId: 'a', amountMinor: 400),
          SplitInput(userId: 'b', amountMinor: 600),
        ]),
        {'a': 400, 'b': 600},
      );
      expect(
        SplitAllocator.canonicalSplit(SplitMode.exact, 0, const [
          SplitInput(userId: 'a', amountMinor: 0),
          SplitInput(userId: 'b', amountMinor: 0),
        ]),
        {'a': 0, 'b': 0},
      );
      final mismatch = <String, List<SplitInput>>{
        'sum below': const [
          SplitInput(userId: 'a', amountMinor: 400),
          SplitInput(userId: 'b', amountMinor: 599),
        ],
        'sum above': const [
          SplitInput(userId: 'a', amountMinor: 600),
          SplitInput(userId: 'b', amountMinor: 401),
        ],
        'single above total': const [
          SplitInput(userId: 'a', amountMinor: 1001),
          SplitInput(userId: 'b', amountMinor: 0),
        ],
      };
      for (final entry in mismatch.entries) {
        expect(
          () =>
              SplitAllocator.canonicalSplit(SplitMode.exact, 1000, entry.value),
          throwsA(isA<AllocationMismatch>()),
          reason: entry.key,
        );
      }
      final invalid = <String, List<SplitInput>>{
        'negative amount': const [
          SplitInput(userId: 'a', amountMinor: -1),
          SplitInput(userId: 'b', amountMinor: 1001),
        ],
        'input value set': const [
          SplitInput(userId: 'a', amountMinor: 1000, inputValue: 10000),
        ],
      };
      for (final entry in invalid.entries) {
        expect(
          () =>
              SplitAllocator.canonicalSplit(SplitMode.exact, 1000, entry.value),
          throwsA(isA<InvalidSplit>()),
          reason: entry.key,
        );
      }
    });

    test('validates total, participants and duplicates for every mode', () {
      for (final mode in SplitMode.values) {
        expect(
          () => SplitAllocator.canonicalSplit(mode, 100, const []),
          throwsA(isA<InvalidSplit>()),
          reason: '${mode.name} no participants',
        );
        expect(
          () => SplitAllocator.canonicalSplit(mode, 100, const [
            SplitInput(userId: 'a', amountMinor: 100),
            SplitInput(userId: 'a', amountMinor: 0),
          ]),
          throwsA(isA<InvalidSplit>()),
          reason: '${mode.name} duplicate',
        );
        expect(
          () => SplitAllocator.canonicalSplit(mode, -1, const [
            SplitInput(userId: 'a', amountMinor: 0),
          ]),
          throwsA(isA<InvalidSplit>()),
          reason: '${mode.name} negative total',
        );
        expect(
          () => SplitAllocator.canonicalSplit(mode, 1000000000000, const [
            SplitInput(userId: 'a', amountMinor: 0),
          ]),
          throwsA(isA<InvalidSplit>()),
          reason: '${mode.name} total above max',
        );
      }
    });
  });
}
