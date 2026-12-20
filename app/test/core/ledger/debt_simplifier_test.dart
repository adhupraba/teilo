import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:teilo/core/ledger/balance_calculator.dart';
import 'package:teilo/core/ledger/debt_simplifier.dart';

Map<String, int> _applyTransfers(
  Map<String, int> net,
  List<Transfer> transfers,
) {
  final result = Map<String, int>.of(net);
  for (final transfer in transfers) {
    result[transfer.from] = (result[transfer.from] ?? 0) + transfer.amountMinor;
    result[transfer.to] = (result[transfer.to] ?? 0) - transfer.amountMinor;
  }
  return result;
}

void main() {
  group('Transfer', () {
    test('supports value equality and hashing', () {
      const left = Transfer(from: 'a', to: 'b', amountMinor: 100);
      const same = Transfer(from: 'a', to: 'b', amountMinor: 100);
      const different = Transfer(from: 'a', to: 'b', amountMinor: 101);

      expect(left, same);
      expect(left.hashCode, same.hashCode);
      expect(left == different, isFalse);
    });
  });

  group('DebtSimplifier.simplify', () {
    test('matches largest debtor with largest creditor', () {
      expect(
        DebtSimplifier.simplify(const {'a': -1000, 'b': 500, 'c': 500}),
        const [
          Transfer(from: 'a', to: 'b', amountMinor: 500),
          Transfer(from: 'a', to: 'c', amountMinor: 500),
        ],
      );
    });

    test('breaks ties by ascending user id for both sides', () {
      expect(
        DebtSimplifier.simplify(const {
          'd2': -500,
          'd1': -500,
          'c2': 400,
          'c1': 400,
          'c3': 200,
        }),
        const [
          Transfer(from: 'd1', to: 'c1', amountMinor: 400),
          Transfer(from: 'd2', to: 'c2', amountMinor: 400),
          Transfer(from: 'd1', to: 'c3', amountMinor: 100),
          Transfer(from: 'd2', to: 'c3', amountMinor: 100),
        ],
      );
    });

    test('ignores zero nets and handles empty or one-sided input', () {
      expect(DebtSimplifier.simplify(const {}), isEmpty);
      expect(DebtSimplifier.simplify(const {'a': 0, 'b': 0}), isEmpty);
      expect(DebtSimplifier.simplify(const {'a': -100, 'b': 0}), isEmpty);
      expect(DebtSimplifier.simplify(const {'a': 100, 'b': 0}), isEmpty);
      expect(DebtSimplifier.simplify(const {'a': -100, 'b': 100}), const [
        Transfer(from: 'a', to: 'b', amountMinor: 100),
      ]);
    });

    test(
      'settles partial credit against multiple debtors deterministically',
      () {
        final net = <String, int>{
          'd1': -300,
          'd2': -200,
          'c1': 100,
          'c2': 400,
          'z': 0,
        };
        final first = DebtSimplifier.simplify(net);
        final reordered = DebtSimplifier.simplify(
          Map<String, int>.fromEntries(net.entries.toList().reversed),
        );
        expect(first, reordered);
        expect(first, const [
          Transfer(from: 'd1', to: 'c2', amountMinor: 300),
          Transfer(from: 'd2', to: 'c1', amountMinor: 100),
          Transfer(from: 'd2', to: 'c2', amountMinor: 100),
        ]);
        expect(_applyTransfers(net, first).values.every((v) => v == 0), isTrue);
      },
    );
  });

  group('DebtSimplifier.directTransfers', () {
    test('emits directed IOUs, nets zeros and sorts by pair', () {
      final edges = {
        PairKey('b', 'c'): -25,
        PairKey('a', 'c'): 75,
        PairKey('a', 'b'): 50,
        PairKey('z', 'y'): 0,
      };
      expect(DebtSimplifier.directTransfers(edges), const [
        Transfer(from: 'a', to: 'b', amountMinor: 50),
        Transfer(from: 'a', to: 'c', amountMinor: 75),
        Transfer(from: 'c', to: 'b', amountMinor: 25),
      ]);
      expect(DebtSimplifier.directTransfers(const {}), isEmpty);
      expect(DebtSimplifier.directTransfers({PairKey('a', 'b'): 0}), isEmpty);
    });
  });

  group('DebtSimplifier properties', () {
    test('simplify preserves net, bounds transfers and is deterministic', () {
      final random = Random(20261222);
      for (var iteration = 0; iteration < 1000; iteration++) {
        final count = 1 + random.nextInt(8);
        final net = <String, int>{};
        var running = 0;
        for (var i = 0; i < count - 1; i++) {
          final value = random.nextInt(2001) - 1000;
          net['u${i.toString().padLeft(2, '0')}'] = value;
          running += value;
        }
        net['u${(count - 1).toString().padLeft(2, '0')}'] = -running;
        if (random.nextBool()) {
          net['zero'] = 0;
        }

        final first = DebtSimplifier.simplify(net);
        expect(first.length, lessThanOrEqualTo(count));
        for (final transfer in first) {
          expect(transfer.amountMinor, greaterThan(0));
          expect(transfer.from, isNot(transfer.to));
        }
        final applied = _applyTransfers(net, first);
        for (final value in applied.values) {
          expect(value, 0);
        }

        final reordered = <String, int>{
          for (final key in net.keys.toList()..shuffle(random)) key: net[key]!,
        };
        expect(DebtSimplifier.simplify(reordered), first);

        final nonzeroCount = net.values.where((value) => value != 0).length;
        if (nonzeroCount > 0) {
          expect(first.length, lessThanOrEqualTo(nonzeroCount - 1));
        } else {
          expect(first, isEmpty);
        }
      }
    });

    test('direct transfers preserve pairwise edges', () {
      final random = Random(20261223);
      for (var iteration = 0; iteration < 1000; iteration++) {
        final count = 2 + random.nextInt(6);
        final edges = <PairKey, int>{};
        for (var i = 0; i < count; i++) {
          for (var j = i + 1; j < count; j++) {
            final value = random.nextInt(2001) - 1000;
            if (value != 0) {
              edges[PairKey('u$i', 'u$j')] = value;
            }
          }
        }
        final direct = DebtSimplifier.directTransfers(edges);
        final net = BalanceCalculator.netByMember(edges);
        final applied = _applyTransfers(net, direct);
        for (final value in applied.values) {
          expect(value, 0);
        }
        final reordered = <PairKey, int>{
          for (final key in edges.keys.toList()..shuffle(random))
            key: edges[key]!,
        };
        expect(DebtSimplifier.directTransfers(reordered), direct);
      }
    });
  });
}
