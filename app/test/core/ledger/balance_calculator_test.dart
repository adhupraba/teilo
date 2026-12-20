import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:teilo/core/ledger/balance_calculator.dart';

void main() {
  group('PairKey', () {
    test('sorts pair endpoints and supports value equality', () {
      final ordered = PairKey('a', 'b');
      final reversed = PairKey('b', 'a');

      expect(ordered.a, 'a');
      expect(ordered.b, 'b');
      expect(reversed.a, 'a');
      expect(reversed.b, 'b');
      expect(ordered, reversed);
      expect(ordered.hashCode, reversed.hashCode);
      expect(ordered == PairKey('a', 'c'), isFalse);
    });
  });

  group('BalanceCalculator.pairwiseEdges', () {
    test('returns an empty map for no ledger rows', () {
      expect(
        BalanceCalculator.pairwiseEdges(
          members: const ['a', 'b'],
          expenses: const [],
          settlements: const [],
        ),
        isEmpty,
      );
    });

    test('single payer produces edges from every other participant', () {
      final got = BalanceCalculator.pairwiseEdges(
        members: const ['a', 'b', 'c'],
        expenses: [
          const ExpenseLedgerRow(
            payers: {'a': 1000},
            splits: {'a': 334, 'b': 333, 'c': 333},
          ),
        ],
        settlements: const [],
      );
      expect(got, {PairKey('a', 'b'): -333, PairKey('a', 'c'): -333});
    });

    test('multi-payer nested loop matches server tie cases', () {
      final expenses = [
        const ExpenseLedgerRow(
          payers: {'a': 15, 'b': 5},
          splits: {'a': 10, 'b': 5, 'c': 5},
        ),
        const ExpenseLedgerRow(
          payers: {'a': 1, 'b': 1, 'c': 1},
          splits: {'a': 3},
        ),
      ];
      final want = {
        PairKey('a', 'b'): -4,
        PairKey('a', 'c'): 1,
        PairKey('b', 'c'): -5,
      };
      expect(
        BalanceCalculator.pairwiseEdges(
          members: const ['c', 'a', 'b'],
          expenses: expenses,
          settlements: const [],
        ),
        want,
      );
      expect(
        BalanceCalculator.pairwiseEdges(
          members: const ['b', 'c', 'a'],
          expenses: expenses,
          settlements: const [],
        ),
        want,
      );
    });

    test('self consumption consumes matching amounts without an edge', () {
      final got = BalanceCalculator.pairwiseEdges(
        members: const ['a', 'b', 'c'],
        expenses: [
          const ExpenseLedgerRow(
            payers: {'a': 15, 'b': 5},
            splits: {'a': 10, 'b': 5, 'c': 5},
          ),
        ],
        settlements: const [],
      );
      expect(got, {PairKey('a', 'b'): -5, PairKey('b', 'c'): -5});
    });

    test('settlements subtract and reverse obligations', () {
      const expense = ExpenseLedgerRow(payers: {'b': 500}, splits: {'a': 500});
      Map<PairKey, int> compute(List<SettlementRow> settlements) {
        return BalanceCalculator.pairwiseEdges(
          members: const ['a', 'b'],
          expenses: const [expense],
          settlements: settlements,
        );
      }

      expect(
        compute(const [SettlementRow(from: 'a', to: 'b', amountMinor: 200)]),
        {PairKey('a', 'b'): 300},
      );
      expect(
        compute(const [SettlementRow(from: 'b', to: 'a', amountMinor: 800)]),
        {PairKey('a', 'b'): 1300},
      );
      expect(
        compute(const [SettlementRow(from: 'a', to: 'b', amountMinor: 500)]),
        isEmpty,
      );
      expect(
        BalanceCalculator.pairwiseEdges(
          members: const ['a', 'b'],
          expenses: const [],
          settlements: const [
            SettlementRow(from: 'b', to: 'a', amountMinor: 100),
          ],
        ),
        {PairKey('a', 'b'): 100},
      );
      expect(
        BalanceCalculator.pairwiseEdges(
          members: const ['a', 'b'],
          expenses: const [],
          settlements: const [
            SettlementRow(from: 'a', to: 'a', amountMinor: 100),
          ],
        ),
        isEmpty,
      );
    });

    test('includes departed ledger participants beyond active members', () {
      // B paid 100 for A and C, then left; A and C settled 50 each to B.
      final got = BalanceCalculator.pairwiseEdges(
        members: const ['a', 'c'],
        expenses: const [
          ExpenseLedgerRow(payers: {'b': 100}, splits: {'a': 50, 'c': 50}),
        ],
        settlements: const [
          SettlementRow(from: 'a', to: 'b', amountMinor: 50),
          SettlementRow(from: 'c', to: 'b', amountMinor: 50),
        ],
      );
      expect(got, isEmpty);
    });

    test('settlement reversal and member permutations preserve invariants', () {
      final random = Random(20261220);
      for (var iteration = 0; iteration < 1000; iteration++) {
        final count = 2 + random.nextInt(5);
        final members = List<String>.generate(count, (i) => 'm${i + 1}');
        final expenses = <ExpenseLedgerRow>[];
        final settlements = <SettlementRow>[];

        final expenseCount = random.nextInt(4);
        for (var e = 0; e < expenseCount; e++) {
          final payerCount = 1 + random.nextInt(count);
          final splitCount = 1 + random.nextInt(count);
          final payers = <String, int>{};
          final splits = <String, int>{};
          var payerTotal = 0;
          for (var p = 0; p < payerCount; p++) {
            final amount = 1 + random.nextInt(500);
            payers[members[(p + e) % count]] = amount;
            payerTotal += amount;
          }
          // Give each split a positive amount so totals match payers.
          for (var s = 0; s < splitCount; s++) {
            splits[members[(s + e) % count]] = 1;
          }
          final splitBase = splitCount;
          if (payerTotal < splitBase) {
            // Ensure payer total covers at least one unit per split.
            final firstKey = payers.keys.first;
            payers[firstKey] = payers[firstKey]! + (splitBase - payerTotal);
            payerTotal = splitBase;
          }
          final extra = payerTotal - splitBase;
          final firstSplit = splits.keys.first;
          splits[firstSplit] = splits[firstSplit]! + extra;
          expect(
            splits.values.fold<int>(0, (sum, v) => sum + v),
            payers.values.fold<int>(0, (sum, v) => sum + v),
          );
          expenses.add(ExpenseLedgerRow(payers: payers, splits: splits));
        }

        final settlementCount = random.nextInt(3);
        for (var s = 0; s < settlementCount; s++) {
          final from = members[random.nextInt(count)];
          var to = members[random.nextInt(count)];
          if (to == from) {
            to = members[(members.indexOf(from) + 1) % count];
          }
          settlements.add(
            SettlementRow(
              from: from,
              to: to,
              amountMinor: 1 + random.nextInt(300),
            ),
          );
        }

        final edges = BalanceCalculator.pairwiseEdges(
          members: members,
          expenses: expenses,
          settlements: settlements,
        );
        expect(edges.values.every((amount) => amount != 0), isTrue);

        final reversedMembers = List<String>.of(members)..shuffle(random);
        expect(
          BalanceCalculator.pairwiseEdges(
            members: reversedMembers,
            expenses: expenses,
            settlements: settlements,
          ),
          edges,
        );

        // Conservation across all participants.
        final allParticipants = <String>{
          ...members,
          for (final expense in expenses) ...expense.payers.keys,
          for (final expense in expenses) ...expense.splits.keys,
          for (final settlement in settlements) ...{
            settlement.from,
            settlement.to,
          },
        };
        final net = BalanceCalculator.netByMember(
          edges,
          members: allParticipants,
        );
        expect(net.values.fold<int>(0, (sum, value) => sum + value), 0);
        expect(net.keys, containsAll(allParticipants));

        // Reversing every settlement negates its contribution.
        final reversedSettlements = [
          for (final settlement in settlements)
            SettlementRow(
              from: settlement.to,
              to: settlement.from,
              amountMinor: settlement.amountMinor,
            ),
        ];
        final withoutSettlements = BalanceCalculator.pairwiseEdges(
          members: members,
          expenses: expenses,
          settlements: const [],
        );
        final withSettlements = BalanceCalculator.pairwiseEdges(
          members: members,
          expenses: expenses,
          settlements: settlements,
        );
        final withReversed = BalanceCalculator.pairwiseEdges(
          members: members,
          expenses: expenses,
          settlements: reversedSettlements,
        );
        for (final key in {
          ...withoutSettlements.keys,
          ...withSettlements.keys,
          ...withReversed.keys,
        }) {
          final base = withoutSettlements[key] ?? 0;
          final delta = (withSettlements[key] ?? 0) - base;
          expect(
            (withReversed[key] ?? 0) - base,
            -delta,
            reason: 'settlement reversal at $key',
          );
        }
      }
    });

    test('disjoint payers and splits satisfy exact row and column sums', () {
      final random = Random(20261221);
      for (var iteration = 0; iteration < 1000; iteration++) {
        final memberCount = 2 + random.nextInt(5);
        final members = List<String>.generate(memberCount, (i) => 'm${i + 1}');
        final payerCount = 1 + random.nextInt(memberCount - 1);
        final splitCount = 1 + random.nextInt(memberCount - payerCount);
        final payers = <String, int>{};
        final splits = <String, int>{};

        var payerTotal = 0;
        for (var i = 0; i < payerCount; i++) {
          final amount = 1 + random.nextInt(1000);
          payers[members[i]] = amount;
          payerTotal += amount;
        }
        if (payerTotal < splitCount) {
          final firstPayer = members.first;
          final extra = splitCount - payerTotal;
          payers[firstPayer] = payers[firstPayer]! + extra;
          payerTotal += extra;
        }
        var splitTotal = 0;
        for (var i = 0; i < splitCount; i++) {
          final isLast = i == splitCount - 1;
          final remaining = payerTotal - splitTotal;
          final slotsAfter = splitCount - i - 1;
          final amount = isLast
              ? remaining
              : random.nextInt(remaining - slotsAfter) + 1;
          splits[members[payerCount + i]] = amount;
          splitTotal += amount;
        }

        final edges = BalanceCalculator.pairwiseEdges(
          members: members,
          expenses: [ExpenseLedgerRow(payers: payers, splits: splits)],
          settlements: const [],
        );

        int directed(String from, String to) {
          if (from == to) return 0;
          final value = edges[PairKey(from, to)] ?? 0;
          return from.compareTo(to) < 0 ? value : -value;
        }

        for (final member in members) {
          var row = 0;
          var column = 0;
          for (final other in members) {
            final outgoing = directed(member, other);
            if (outgoing > 0) {
              row += outgoing;
            }
            final incoming = directed(other, member);
            if (incoming > 0) {
              column += incoming;
            }
          }
          expect(row, splits[member] ?? 0, reason: 'row $member');
          expect(column, payers[member] ?? 0, reason: 'column $member');
        }
      }
    });
  });

  group('BalanceCalculator helpers', () {
    test(
      'netByMember computes inflows minus outflows with optional members',
      () {
        final edges = {PairKey('a', 'b'): 300, PairKey('a', 'c'): -50};
        expect(BalanceCalculator.netByMember(edges), {
          'a': -250,
          'b': 300,
          'c': -50,
        });
        expect(
          BalanceCalculator.netByMember(edges, members: const ['a', 'd']),
          {'a': -250, 'd': 0, 'b': 300, 'c': -50},
        );
      },
    );

    test('pairwiseZeroFor is true only without a nonzero edge', () {
      final edges = {PairKey('a', 'b'): 100, PairKey('c', 'd'): 0};
      expect(BalanceCalculator.pairwiseZeroFor('a', edges), isFalse);
      expect(BalanceCalculator.pairwiseZeroFor('b', edges), isFalse);
      expect(BalanceCalculator.pairwiseZeroFor('c', edges), isTrue);
      expect(BalanceCalculator.pairwiseZeroFor('e', edges), isTrue);
      expect(BalanceCalculator.pairwiseZeroFor('a', const {}), isTrue);
    });
  });
}
