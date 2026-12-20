import 'package:flutter_test/flutter_test.dart';
import 'package:teilo/core/ledger/balance_calculator.dart';
import 'package:teilo/core/ledger/debt_simplifier.dart';
import 'package:teilo/core/ledger/group_ledger.dart';

void main() {
  group('GroupLedger', () {
    final expenses = [
      const ExpenseLedgerRow(
        payers: {'a': 1000},
        splits: {'a': 334, 'b': 333, 'c': 333},
      ),
      const ExpenseLedgerRow(payers: {'b': 200}, splits: {'a': 50, 'b': 150}),
    ];

    test('derives edges, net, balances and plans', () {
      final ledger = GroupLedger(
        members: const ['a', 'b', 'c'],
        expenses: expenses,
        settlements: const [
          SettlementRow(from: 'c', to: 'a', amountMinor: 100),
        ],
        currentUserId: 'a',
      );

      expect(ledger.members, ['a', 'b', 'c']);
      expect(ledger.expenses, expenses);
      expect(ledger.settlements, hasLength(1));
      expect(ledger.currentUserId, 'a');
      expect(ledger.pairwiseEdges, {
        PairKey('a', 'b'): -283,
        PairKey('a', 'c'): -233,
      });
      expect(ledger.net, {'a': 516, 'b': -283, 'c': -233});
      expect(ledger.balances, ledger.net);
      expect(ledger.standWhere('a'), 516);
      expect(ledger.standWhere('missing'), 0);
      expect(ledger.plan(true), DebtSimplifier.simplify(ledger.net));
      expect(
        ledger.plan(false),
        DebtSimplifier.directTransfers(ledger.pairwiseEdges),
      );
      expect(ledger.plan(false), const [
        Transfer(from: 'b', to: 'a', amountMinor: 283),
        Transfer(from: 'c', to: 'a', amountMinor: 233),
      ]);
    });

    test('uses immutable list views', () {
      final ledger = GroupLedger(members: const ['a'], expenses: const []);
      expect(() => ledger.members.add('b'), throwsUnsupportedError);
      expect(() => ledger.expenses.add(expenses.first), throwsUnsupportedError);
      expect(
        () => ledger.settlements.add(
          const SettlementRow(from: 'a', to: 'b', amountMinor: 1),
        ),
        throwsUnsupportedError,
      );
    });

    test('computes row effect for the viewer or an explicit user', () {
      final ledger = GroupLedger(
        members: const ['a', 'b', 'c'],
        expenses: expenses,
        currentUserId: 'a',
      );
      expect(ledger.yourEffect(expenses[0]), 666);
      expect(ledger.yourEffect(expenses[1]), -50);
      expect(ledger.yourEffect(expenses[0], userId: 'b'), -333);
      expect(ledger.yourEffect(expenses[1], userId: 'b'), 50);
      expect(ledger.yourEffect(expenses[0], userId: 'z'), 0);

      final anonymous = GroupLedger(members: const ['a'], expenses: expenses);
      expect(anonymous.currentUserId, isNull);
      expect(anonymous.yourEffect(expenses[0]), 0);
    });

    test('lists participant shares sorted by user id', () {
      final ledger = GroupLedger(
        members: const ['a', 'b', 'c'],
        expenses: const [
          ExpenseLedgerRow(
            payers: {'c': 300},
            splits: {'c': 100, 'a': 100, 'b': 100},
          ),
        ],
      );
      final shares = ledger.participantShares(ledger.expenses.first);
      expect(shares, const [
        ParticipantShare(userId: 'a', amountMinor: 100),
        ParticipantShare(userId: 'b', amountMinor: 100),
        ParticipantShare(userId: 'c', amountMinor: 100),
      ]);
      expect(
        shares.first,
        const ParticipantShare(userId: 'a', amountMinor: 100),
      );
      expect(
        shares.first.hashCode,
        const ParticipantShare(userId: 'a', amountMinor: 100).hashCode,
      );
      expect(
        shares.first == const ParticipantShare(userId: 'a', amountMinor: 1),
        isFalse,
      );
    });
  });
}
