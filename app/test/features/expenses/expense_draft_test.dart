import 'package:flutter_test/flutter_test.dart';
import 'package:teilo/core/ledger/split_allocator.dart';
import 'package:teilo/features/expenses/domain/expense_draft.dart';

import '../../support/fixtures.dart';

const List<String> _members = <String>['user-1', 'bob', 'meera'];

ExpenseDraft _baseDraft({int amountMinor = 1000}) {
  return ExpenseDraft.newExpense(
    id: 'e-test',
    groupId: 'g-eur',
    memberIds: _members,
    currentUserId: 'user-1',
    date: '2026-12-19',
  ).withTitle('Dinner').withAmountMinor(amountMinor);
}

ExpenseDraft _draftWith({
  String title = 'Dinner',
  int amountMinor = 1000,
  String category = 'general',
  String date = '2026-12-19',
  String? notes,
  Map<String, int>? payers,
  SplitMode splitMode = SplitMode.equal,
  Map<String, ExpenseParticipantInput>? participants,
  bool multi = false,
}) {
  return ExpenseDraft(
    id: 'e-custom',
    groupId: 'g-eur',
    title: title,
    amountMinor: amountMinor,
    category: category,
    date: date,
    notes: notes,
    payers: payers ?? const <String, int>{'user-1': 1000},
    splitMode: splitMode,
    participants:
        participants ??
        const <String, ExpenseParticipantInput>{
          'user-1': ExpenseParticipantInput(),
          'bob': ExpenseParticipantInput(),
          'meera': ExpenseParticipantInput(),
        },
    multi: multi,
  );
}

void main() {
  group('ExpenseDraft defaults', () {
    test('newExpense creates a UUIDv7 draft with even defaults', () {
      final draft = ExpenseDraft.newExpense(
        groupId: 'g-eur',
        memberIds: _members,
        currentUserId: 'user-1',
        date: '2026-12-19',
      );

      expect(
        draft.id,
        matches(
          RegExp(
            '^[0-9a-f]{8}-[0-9a-f]{4}-7[0-9a-f]{3}-'
            r'[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
          ),
        ),
      );
      expect(draft.groupId, 'g-eur');
      expect(draft.title, isEmpty);
      expect(draft.amountMinor, 0);
      expect(draft.category, 'food_drink');
      expect(draft.date, '2026-12-19');
      expect(draft.notes, isNull);
      expect(draft.multi, isFalse);
      expect(draft.isEdit, isFalse);
      expect(draft.editId, isNull);
      expect(draft.baseVersion, isNull);
      expect(draft.splitMode, SplitMode.equal);
      expect(draft.payers, const <String, int>{'user-1': 0});
      expect(draft.primaryPayerId, 'user-1');
      expect(draft.participants.keys.toList(), _members);
      expect(
        draft.participants.values.every((p) => p.selected && p.shares == 1),
        isTrue,
      );
      expect(
        draft.participants.values.fold<int>(0, (sum, p) => sum + p.percentBps),
        10000,
      );
      expect(
        draft.participants.entries.map((e) => e.value.percentBps).toList(),
        <int>[3334, 3333, 3333],
      );

      final validation = draft.validate();
      expect(validation.titleError, ExpenseDraftError.titleRequired);
      expect(validation.amountError, ExpenseDraftError.amountRequired);
      expect(validation.splitError, isNull);
      expect(validation.payerError, isNull);
      expect(validation.isValid, isFalse);
      expect(validation.allocations, <String, int>{
        'user-1': 0,
        'bob': 0,
        'meera': 0,
      });
    });

    test('immutable helpers update fields without mutating the source', () {
      final base = _baseDraft();
      final updated = base
          .withTitle('Taxi')
          .withCategory('transport')
          .withDate('2026-12-18')
          .withNotes('Airport')
          .withAmountMinor(2500)
          .withPrimaryPayer('bob');

      expect(base.title, 'Dinner');
      expect(base.amountMinor, 1000);
      expect(base.payers, const <String, int>{'user-1': 1000});
      expect(updated.title, 'Taxi');
      expect(updated.category, 'transport');
      expect(updated.date, '2026-12-18');
      expect(updated.notes, 'Airport');
      expect(updated.amountMinor, 2500);
      expect(updated.payers, const <String, int>{'bob': 2500});
      expect(updated.primaryPayerId, 'bob');
    });

    test('withMulti enables a full member payer map and collapses back', () {
      final base = _baseDraft();
      final multi = base.withMulti(true, memberIds: _members);
      expect(multi.multi, isTrue);
      expect(multi.payers, const <String, int>{
        'user-1': 1000,
        'bob': 0,
        'meera': 0,
      });
      expect(multi.primaryPayerId, 'user-1');

      final edited = multi
          .withPayerAmount('user-1', 0)
          .withPayerAmount('bob', 1000);
      expect(edited.payers['user-1'], 0);
      expect(edited.payers['bob'], 1000);

      final collapsed = edited.withMulti(false, memberIds: _members);
      expect(collapsed.multi, isFalse);
      expect(collapsed.payers, const <String, int>{'bob': 1000});
    });

    test('withAmountMinor keeps the single payer synced and multi as-is', () {
      final single = _baseDraft().withAmountMinor(3456);
      expect(single.payers, const <String, int>{'user-1': 3456});

      final multi = _baseDraft().withMulti(true, memberIds: _members);
      final changed = multi.withAmountMinor(2000);
      expect(changed.amountMinor, 2000);
      expect(changed.payers, const <String, int>{
        'user-1': 1000,
        'bob': 0,
        'meera': 0,
      });
      expect(changed.validate().payerError, ExpenseDraftError.payerSum);
      expect(changed.validate().payerDelta, -1000);
    });

    test('switching to exact seeds an equal allocation of the total', () {
      final draft = _baseDraft().withSplitMode(SplitMode.exact);
      expect(draft.splitMode, SplitMode.exact);
      expect(draft.participants['user-1']!.exactMinor, 333);
      expect(draft.participants['bob']!.exactMinor, 334);
      expect(draft.participants['meera']!.exactMinor, 333);
      final validation = draft.validate();
      expect(validation.splitError, isNull);
      expect(validation.allocations, <String, int>{
        'user-1': 333,
        'bob': 334,
        'meera': 333,
      });

      final edited = draft.withParticipant('bob', exactMinor: 500);
      expect(edited.participants['bob']!.exactMinor, 500);
      expect(edited.participants['user-1']!.exactMinor, 333);
    });
  });

  group('ExpenseDraft field validation', () {
    test('validates title length, trim and 200-rune boundary', () {
      final base = _baseDraft();
      expect(
        base.withTitle('   ').validate().titleError,
        ExpenseDraftError.titleRequired,
      );
      expect(base.withTitle('Dinner').validate().titleError, isNull);
      final maxTitle = 'a' * 200;
      expect(base.withTitle(maxTitle).validate().titleError, isNull);
      expect(
        base.withTitle('${maxTitle}b').validate().titleError,
        ExpenseDraftError.titleTooLong,
      );
      final emojiTitle = '😀' * 200;
      expect(base.withTitle(emojiTitle).validate().titleError, isNull);
      expect(
        base.withTitle('$emojiTitle😀').validate().titleError,
        ExpenseDraftError.titleTooLong,
      );
    });

    test('validates amount boundaries 1..999999999999', () {
      final base = _baseDraft();
      expect(
        base.withAmountMinor(0).validate().amountError,
        ExpenseDraftError.amountRequired,
      );
      expect(
        base.withAmountMinor(-5).validate().amountError,
        ExpenseDraftError.amountRequired,
      );
      expect(base.withAmountMinor(1).validate().amountError, isNull);
      expect(
        base.withAmountMinor(maxSplitTotal).validate().amountError,
        isNull,
      );
      expect(
        base.withAmountMinor(maxSplitTotal + 1).validate().amountError,
        ExpenseDraftError.amountTooLarge,
      );
    });

    test('validates notes length, date format and category keys', () {
      final base = _baseDraft();
      expect(base.withNotes('n' * 2000).validate().notesError, isNull);
      expect(
        base.withNotes('n' * 2001).validate().notesError,
        ExpenseDraftError.notesTooLong,
      );
      for (final invalid in <String>['2026-2-3', 'not-a-date', '2026-02-30']) {
        expect(
          base.withDate(invalid).validate().dateError,
          ExpenseDraftError.dateInvalid,
          reason: invalid,
        );
      }
      expect(base.withDate('2026-12-19').validate().dateError, isNull);

      for (final category in expenseCategories) {
        expect(
          base.withCategory(category).validate().categoryError,
          isNull,
          reason: category,
        );
      }
      expect(expenseCategories, <String>[
        'general',
        'food_drink',
        'groceries',
        'transport',
        'lodging',
        'entertainment',
        'shopping',
        'utilities',
        'health',
        'travel',
        'fees',
        'other',
      ]);
      expect(
        base.withCategory('food').validate().categoryError,
        ExpenseDraftError.categoryInvalid,
      );
    });
  });

  group('ExpenseDraft split validation', () {
    test('equal allocates largest remainder by ascending user id', () {
      final validation = _baseDraft().validate();
      expect(validation.splitError, isNull);
      expect(validation.isValid, isTrue);
      expect(validation.allocations, <String, int>{
        'user-1': 333,
        'bob': 334,
        'meera': 333,
      });

      final two = _baseDraft()
          .withParticipant('meera', selected: false)
          .validate();
      expect(two.splitError, isNull);
      expect(two.selectedCount, 2);
      expect(two.allocations, <String, int>{'user-1': 500, 'bob': 500});
    });

    test('unselecting every participant produces noParticipants', () {
      var draft = _baseDraft();
      for (final id in _members) {
        draft = draft.withParticipant(id, selected: false);
      }
      final validation = draft.validate();
      expect(validation.splitError, ExpenseDraftError.noParticipants);
      expect(validation.selectedCount, 0);
      expect(validation.allocations, isEmpty);
      expect(validation.isValid, isFalse);
    });

    test('percent validates 10000 basis points, bounds and allocates', () {
      final valid = _baseDraft().withSplitMode(SplitMode.percent);
      final validValidation = valid.validate();
      expect(validValidation.splitError, isNull);
      expect(validValidation.allocations, <String, int>{
        'user-1': 334,
        'bob': 333,
        'meera': 333,
      });

      final left = valid.withParticipant('meera', selected: false).validate();
      expect(left.splitError, ExpenseDraftError.percentSum);
      expect(left.splitDelta, -3333);

      final over = valid.withParticipant('bob', percentBps: 5000).validate();
      expect(over.splitError, ExpenseDraftError.percentSum);
      expect(over.splitDelta, 1667);

      expect(
        valid
            .withParticipant('user-1', percentBps: maxSplitPercent + 1)
            .validate()
            .splitError,
        ExpenseDraftError.splitValueInvalid,
      );
      expect(
        valid.withParticipant('user-1', percentBps: -1).validate().splitError,
        ExpenseDraftError.splitValueInvalid,
      );
    });

    test('shares validate positive sum, zero weights and upper bound', () {
      final vector = _baseDraft()
          .withSplitMode(SplitMode.shares)
          .withParticipant('user-1', shares: 2);
      final validation = vector.validate();
      expect(validation.splitError, isNull);
      expect(validation.allocations, <String, int>{
        'user-1': 500,
        'bob': 250,
        'meera': 250,
      });

      final zeroWeight = _baseDraft(amountMinor: 100)
          .withSplitMode(SplitMode.shares)
          .withParticipant('user-1', shares: 0)
          .validate();
      expect(zeroWeight.splitError, isNull);
      expect(zeroWeight.allocations, <String, int>{
        'user-1': 0,
        'bob': 50,
        'meera': 50,
      });

      var allZero = _baseDraft().withSplitMode(SplitMode.shares);
      for (final id in _members) {
        allZero = allZero.withParticipant(id, shares: 0);
      }
      expect(allZero.validate().splitError, ExpenseDraftError.sharesZero);
      expect(
        vector
            .withParticipant('bob', shares: maxSplitWeight + 1)
            .validate()
            .splitError,
        ExpenseDraftError.splitValueInvalid,
      );
      expect(
        vector.withParticipant('bob', shares: -1).validate().splitError,
        ExpenseDraftError.splitValueInvalid,
      );
    });

    test('exact validates sum, negatives and uses declared amounts', () {
      final exact = _baseDraft()
          .withSplitMode(SplitMode.exact)
          .withParticipant('user-1', exactMinor: 400)
          .withParticipant('bob', exactMinor: 600)
          .withParticipant('meera', selected: false);
      final validation = exact.validate();
      expect(validation.splitError, isNull);
      expect(validation.allocations, <String, int>{'user-1': 400, 'bob': 600});

      final left = exact.withParticipant('bob', exactMinor: 500).validate();
      expect(left.splitError, ExpenseDraftError.exactMismatch);
      expect(left.splitDelta, -100);

      final over = exact.withParticipant('bob', exactMinor: 700).validate();
      expect(over.splitError, ExpenseDraftError.exactMismatch);
      expect(over.splitDelta, 100);

      expect(
        exact.withParticipant('bob', exactMinor: -1).validate().splitError,
        ExpenseDraftError.splitValueInvalid,
      );
    });
  });

  group('ExpenseDraft payer validation', () {
    test('multi payer sum validates positive payers only', () {
      final base = _baseDraft().withMulti(true, memberIds: _members);
      final under = base
          .withPayerAmount('user-1', 500)
          .withPayerAmount('bob', 300)
          .withPayerAmount('meera', 100)
          .validate();
      expect(under.payerError, ExpenseDraftError.payerSum);
      expect(under.payerDelta, -100);
      expect(under.positivePayers, <String, int>{
        'user-1': 500,
        'bob': 300,
        'meera': 100,
      });

      final over = base
          .withPayerAmount('user-1', 600)
          .withPayerAmount('bob', 300)
          .withPayerAmount('meera', 200)
          .validate();
      expect(over.payerError, ExpenseDraftError.payerSum);
      expect(over.payerDelta, 100);

      final valid = base
          .withPayerAmount('user-1', 600)
          .withPayerAmount('bob', 400)
          .withPayerAmount('meera', 0)
          .validate();
      expect(valid.payerError, isNull);
      expect(valid.positivePayers, <String, int>{'user-1': 600, 'bob': 400});
      expect(valid.isValid, isTrue);

      final negative = base.withPayerAmount('bob', -1).validate();
      expect(negative.payerError, ExpenseDraftError.payerInvalid);
    });

    test('single payer rejects mismatched totals and multiple positives', () {
      final mismatch = _draftWith(payers: const <String, int>{'user-1': 900})
          .validate();
      expect(mismatch.payerError, ExpenseDraftError.payerSum);
      expect(mismatch.payerDelta, -100);

      final multiple = _draftWith(
        payers: const <String, int>{'user-1': 500, 'bob': 500},
      ).validate();
      expect(multiple.payerError, ExpenseDraftError.payerInvalid);

      final negative = _draftWith(payers: const <String, int>{'user-1': -100})
          .validate();
      expect(negative.payerError, ExpenseDraftError.payerInvalid);
    });
  });

  group('ExpenseDraft shared split vectors and DTO mapping', () {
    test('canonical previews match every shared split vector', () async {
      final fixture = await loadSplitVectorsFixture();
      expect(fixture['version'], 1);
      final members = (fixture['members'] as List<dynamic>).cast<String>();
      final cases = (fixture['cases'] as List<dynamic>)
          .cast<Map<String, dynamic>>();
      expect(cases, isNotEmpty);

      for (final rawCase in cases) {
        final name = rawCase['name'] as String;
        final mode = SplitMode.values.byName(rawCase['mode'] as String);
        final total = rawCase['total'] as int;
        final expected = (rawCase['expected'] as Map<String, dynamic>).map(
          (key, value) => MapEntry(key, value as int),
        );
        final rawInputs = (rawCase['inputs'] as List<dynamic>)
            .cast<Map<String, dynamic>>();
        final byUser = <String, Map<String, dynamic>>{
          for (final input in rawInputs) input['user_id'] as String: input,
        };

        var draft = ExpenseDraft.newExpense(
          id: 'e-vector',
          groupId: 'g-vec',
          memberIds: members,
          currentUserId: members.first,
          date: '2026-12-19',
        ).withTitle('Vector $name').withAmountMinor(total).withSplitMode(mode);

        for (final userId in members) {
          final input = byUser[userId];
          if (input == null) {
            draft = draft.withParticipant(userId, selected: false);
            continue;
          }
          switch (mode) {
            case SplitMode.equal:
              draft = draft.withParticipant(userId);
            case SplitMode.percent:
              draft = draft.withParticipant(
                userId,
                percentBps: input['weight'] as int,
              );
            case SplitMode.shares:
              draft = draft.withParticipant(
                userId,
                shares: input['weight'] as int,
              );
            case SplitMode.exact:
              draft = draft.withParticipant(
                userId,
                exactMinor: input['amount_minor'] as int,
              );
          }
        }

        final validation = draft.validate();
        expect(validation.isValid, isTrue, reason: '$name valid');
        expect(validation.allocations, expected, reason: '$name preview');

        final request = draft.toCreateRequest();
        expect(request.splitMode, mode.name);
        final splitAmounts = <String, int>{
          for (final split in request.splits) split.userId: split.amountMinor,
        };
        expect(splitAmounts, expected, reason: '$name request splits');
        for (final split in request.splits) {
          switch (mode) {
            case SplitMode.equal:
            case SplitMode.exact:
              expect(split.inputValue, isNull, reason: '$name input');
            case SplitMode.percent:
            case SplitMode.shares:
              expect(
                split.inputValue,
                byUser[split.userId]!['weight'],
                reason: '$name input',
              );
          }
        }
        expect(request.payers, hasLength(1));
        expect(request.payers.single.userId, members.first);
        expect(request.payers.single.amountMinor, total);
      }
    });

    test('maps drafts to CreateExpenseRequest and UpdateExpenseRequest', () {
      final draft = _baseDraft()
          .withTitle('  Dinner  ')
          .withNotes('  Split four ways  ')
          .withCategory('food_drink');
      final create = draft.toCreateRequest();
      expect(create.id, 'e-test');
      expect(create.groupId, 'g-eur');
      expect(create.description, 'Dinner');
      expect(create.amountMinor, 1000);
      expect(create.category, 'food_drink');
      expect(create.expenseDate, '2026-12-19');
      expect(create.splitMode, 'equal');
      expect(create.notes, 'Split four ways');
      expect(create.payers, hasLength(1));
      expect(create.payers.single.userId, 'user-1');
      expect(create.payers.single.amountMinor, 1000);
      expect(create.splits.map((split) => split.userId).toList(), <String>[
        'bob',
        'meera',
        'user-1',
      ]);
      expect(
        <String, int>{
          for (final split in create.splits) split.userId: split.amountMinor,
        },
        <String, int>{'bob': 334, 'meera': 333, 'user-1': 333},
      );
      expect(create.splits.every((split) => split.inputValue == null), isTrue);

      final update = draft.withNotes('   ').toUpdateRequest(4);
      expect(update.groupId, 'g-eur');
      expect(update.description, 'Dinner');
      expect(update.notes, isNull);
      expect(update.baseVersion, 4);
      expect(update.splits, hasLength(3));

      final percent = _baseDraft().withSplitMode(SplitMode.percent);
      final percentRequest = percent.toCreateRequest();
      expect(percentRequest.splitMode, 'percent');
      final percentInputs = <String, int?>{
        for (final split in percentRequest.splits)
          split.userId: split.inputValue,
      };
      expect(percentInputs['user-1'], 3334);
      expect(percentInputs['bob'], 3333);
      expect(percentInputs['meera'], 3333);

      final shares = _baseDraft()
          .withSplitMode(SplitMode.shares)
          .withParticipant('user-1', shares: 2);
      final sharesRequest = shares.toCreateRequest();
      expect(sharesRequest.splitMode, 'shares');
      final sharesInputs = <String, int?>{
        for (final split in sharesRequest.splits)
          split.userId: split.inputValue,
      };
      expect(sharesInputs, <String, int?>{'bob': 1, 'meera': 1, 'user-1': 2});

      final exact = _baseDraft()
          .withSplitMode(SplitMode.exact)
          .withParticipant('user-1', exactMinor: 400)
          .withParticipant('bob', exactMinor: 600)
          .withParticipant('meera', selected: false);
      final exactRequest = exact.toCreateRequest();
      expect(exactRequest.splitMode, 'exact');
      expect(
        <String, int>{
          for (final split in exactRequest.splits)
            split.userId: split.amountMinor,
        },
        <String, int>{'user-1': 400, 'bob': 600},
      );
      expect(
        exactRequest.splits.every((split) => split.inputValue == null),
        isTrue,
      );

      expect(
        () => _baseDraft().withTitle('').toCreateRequest(),
        throwsStateError,
      );
    });

    test('multi payer DTO emits only positive payers sorted by user id', () {
      final draft = _baseDraft()
          .withMulti(true, memberIds: _members)
          .withPayerAmount('user-1', 600)
          .withPayerAmount('bob', 0)
          .withPayerAmount('meera', 400);
      final request = draft.toCreateRequest();
      expect(
        Map<String, int>.fromEntries(
          request.payers.map(
            (payer) => MapEntry(payer.userId, payer.amountMinor),
          ),
        ),
        <String, int>{'user-1': 600, 'meera': 400},
      );
      expect(request.payers.map((payer) => payer.userId).toList(), <String>[
        'meera',
        'user-1',
      ]);
    });
  });
}
