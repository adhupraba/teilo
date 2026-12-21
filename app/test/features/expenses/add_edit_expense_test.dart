import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/routes.dart';
import 'package:teilo/core/api/api.dart' show NetworkFailure;
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/ledger/split_allocator.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/sync/outbox.dart';
import 'package:teilo/core/sync/sync_controller.dart';
import 'package:teilo/core/sync/sync_state.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/motion/draw_check.dart';
import 'package:teilo/design/motion/flash.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/expenses/data/expenses_repository.dart';
import 'package:teilo/features/expenses/domain/expense_draft.dart';
import 'package:teilo/features/expenses/presentation/expense_detail_screen.dart';

import '../../app/router_test_helpers.dart';
import '../../support/golden.dart';
import '../groups/groups_test_helpers.dart';
import 'expense_test_helpers.dart';

class DelayedExpensesRepository extends ExpensesRepository {
  new({
    required super.db,
    required super.userId,
    required super.clock,
    required super.writer,
    required this.gate,
  });

  final Completer<void> gate;

  @override
  Future<String> create(ExpenseDraft draft) async {
    await gate.future;
    final id = await super.create(draft);
    return id;
  }
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await tester.pump();
}

Future<void> _enterTitle(WidgetTester tester, String text) async {
  await tester.enterText(expenseFieldInput('expense-title-field'), text);
  await tester.pump();
}

TeiloCta _cta(WidgetTester tester) {
  return tester.widget<TeiloCta>(find.byKey(const Key('expense-save-cta')));
}

TeiloCtaState _ctaState(WidgetTester tester) => _cta(tester).state;

Text _note(WidgetTester tester) {
  return tester.widget<Text>(find.byKey(const Key('expense-validation-note')));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CurrencyCatalog catalog;
  setUpAll(() async {
    catalog = await CurrencyCatalog.fromAsset();
  });

  group('ExpensesRepository mutations', () {
    test(
      'create writes local pending expense and outbox payload, kicks sync',
      () async {
        final db = openGroupsTestDb();
        await seedExpenseEditorGroup(db);
        final sync = TestSyncController(const SyncState());
        final container = createGroupDetailContainer(
          db: db,
          catalog: catalog,
          clock: testGroupsClock(),
          syncController: sync,
        );
        addTearDown(container.dispose);
        final repo = container.read(expensesRepositoryProvider);
        final draft = titledDraft(id: 'e-create');

        final id = await repo.create(draft);
        expect(id, 'e-create');

        final expense = (await db.expensesDao.getExpense('e-create'))!;
        expect(expense.groupId, 'g-eur');
        expect(expense.description, 'Dinner at Time Out Market');
        expect(expense.amountMinor, 4500);
        expect(expense.currency, 'EUR');
        expect(expense.category, 'food_drink');
        expect(expense.expenseDate, '2026-12-19');
        expect(expense.splitMode, 'equal');
        expect(expense.serverVersion, 1);
        expect(expense.deleted, isFalse);

        final payers = await db.expensesDao.getPayers('e-create');
        expect(
          Map<String, int>.fromEntries(
            payers.map((payer) => MapEntry(payer.userId, payer.amountMinor)),
          ),
          <String, int>{'user-1': 4500},
        );
        final splits = await db.expensesDao.getSplits('e-create');
        expect(
          Map<String, int>.fromEntries(
            splits.map((split) => MapEntry(split.userId, split.amountMinor)),
          ),
          <String, int>{'user-1': 1500, 'bob': 1500, 'meera': 1500},
        );
        expect(splits.every((split) => split.inputValue == null), isTrue);

        final outbox = await db.outboxDao.get(
          OutboxScopeKeys.expense('g-eur', 'e-create'),
        );
        expect(outbox, isNotNull);
        expect(outbox!.op, 'create');
        expect(outbox.entityId, 'e-create');
        expect(outbox.groupId, 'g-eur');
        final payload = jsonDecode(outbox.payload!) as Map<String, dynamic>;
        expect(payload['id'], 'e-create');
        expect(payload['group_id'], 'g-eur');
        expect(payload['description'], 'Dinner at Time Out Market');
        expect(payload['amount_minor'], 4500);
        expect(payload['category'], 'food_drink');
        expect(payload['expense_date'], '2026-12-19');
        expect(payload['split_mode'], 'equal');
        expect(payload['payers'], <dynamic>[
          <String, dynamic>{'user_id': 'user-1', 'amount_minor': 4500},
        ]);
        expect(payload['splits'], hasLength(3));
        expect(sync.calls, contains('kick'));
      },
    );

    test(
      'update version-gates an update and delete soft-deletes locally',
      () async {
        final db = openGroupsTestDb();
        await seedGroupDetailFixture(db);
        final sync = TestSyncController(const SyncState());
        final container = createGroupDetailContainer(
          db: db,
          catalog: catalog,
          clock: testGroupsClock(),
          syncController: sync,
        );
        addTearDown(container.dispose);
        final repo = container.read(expensesRepositoryProvider);

        final draft = titledDraft(id: 'e-dinner', title: 'Dinner updated');
        await repo.update('e-dinner', draft, 1);

        final updated = (await db.expensesDao.getExpense('e-dinner'))!;
        expect(updated.description, 'Dinner updated');
        final updateRow = await db.outboxDao.get(
          OutboxScopeKeys.expense('g-eur', 'e-dinner'),
        );
        expect(updateRow!.op, 'update');
        expect(updateRow.baseVersion, 1);
        final updatePayload =
            jsonDecode(updateRow.payload!) as Map<String, dynamic>;
        expect(updatePayload['base_version'], 1);
        expect(updatePayload['group_id'], 'g-eur');
        expect(updatePayload['description'], 'Dinner updated');

        await repo.delete('e-fado', 1);
        expect(await db.expensesDao.getExpense('e-fado'), isNull);
        final raw = await (db.select(
          db.expenses,
        )..where((row) => row.id.equals('e-fado'))).getSingle();
        expect(raw.deleted, isTrue);
        final deleteRow = await db.outboxDao.get(
          OutboxScopeKeys.expense('g-eur', 'e-fado'),
        );
        expect(deleteRow!.op, 'delete');
        expect(deleteRow.baseVersion, 1);
        expect(sync.calls.where((call) => call == 'kick').length, 2);
      },
    );

    test(
      'invalid draft throws StateError without writing rows or outbox',
      () async {
        final db = openGroupsTestDb();
        await seedExpenseEditorGroup(db);
        final container = createGroupDetailContainer(
          db: db,
          catalog: catalog,
          clock: testGroupsClock(),
        );
        addTearDown(container.dispose);
        final repo = container.read(expensesRepositoryProvider);
        final invalid = titledDraft(id: 'e-bad').withTitle('');
        await expectLater(repo.create(invalid), throwsStateError);
        expect(await db.expensesDao.getExpenses('g-eur'), isEmpty);
        expect(await db.outboxDao.getAll(), isEmpty);
      },
    );

    test('multi-payer 3 payers with 2:1:1 shares parity across preview, '
        'persisted rows, outbox and edit prefill', () async {
      final db = openGroupsTestDb();
      await seedExpenseEditorGroup(
        db,
        groupId: 'g-parity',
        name: 'Parity Group',
      );
      final sync = TestSyncController(const SyncState());
      final container = createGroupDetailContainer(
        db: db,
        catalog: catalog,
        clock: testGroupsClock(),
        syncController: sync,
      );
      addTearDown(container.dispose);

      var draft = ExpenseDraft.newExpense(
        id: 'e-multi',
        groupId: 'g-parity',
        memberIds: editorMemberIds,
        currentUserId: 'user-1',
        date: '2026-12-19',
      ).withTitle('Multi payer shares').withAmountMinor(1001);
      draft = draft
          .withSplitMode(SplitMode.shares)
          .withParticipant('user-1', shares: 2)
          .withMulti(true, memberIds: editorMemberIds)
          .withPayerAmount('user-1', 401)
          .withPayerAmount('bob', 350)
          .withPayerAmount('meera', 250);

      final validation = draft.validate();
      expect(validation.isValid, isTrue);
      expect(validation.positivePayers, <String, int>{
        'user-1': 401,
        'bob': 350,
        'meera': 250,
      });
      expect(validation.allocations, <String, int>{
        'user-1': 501,
        'bob': 250,
        'meera': 250,
      });
      final canonical = SplitAllocator.canonicalSplit(
        SplitMode.shares,
        1001,
        const <SplitInput>[
          SplitInput(userId: 'bob', amountMinor: 250, inputValue: 1),
          SplitInput(userId: 'meera', amountMinor: 250, inputValue: 1),
          SplitInput(userId: 'user-1', amountMinor: 501, inputValue: 2),
        ],
      );
      expect(validation.allocations, canonical);

      final repo = container.read(expensesRepositoryProvider);
      expect(await repo.create(draft), 'e-multi');

      final persistedPayers = <String, int>{
        for (final payer in await db.expensesDao.getPayers('e-multi'))
          payer.userId: payer.amountMinor,
      };
      final persistedSplits = <String, int>{
        for (final split in await db.expensesDao.getSplits('e-multi'))
          split.userId: split.amountMinor,
      };
      final persistedInputs = <String, int?>{
        for (final split in await db.expensesDao.getSplits('e-multi'))
          split.userId: split.inputValue,
      };
      expect(persistedPayers, validation.positivePayers);
      expect(persistedSplits, validation.allocations);
      expect(persistedSplits, canonical);
      expect(persistedInputs, <String, int?>{
        'user-1': 2,
        'bob': 1,
        'meera': 1,
      });

      final outbox = await db.outboxDao.get(
        OutboxScopeKeys.expense('g-parity', 'e-multi'),
      );
      final payload = jsonDecode(outbox!.payload!) as Map<String, dynamic>;
      expect(payload['payers'], <dynamic>[
        <String, dynamic>{'user_id': 'bob', 'amount_minor': 350},
        <String, dynamic>{'user_id': 'meera', 'amount_minor': 250},
        <String, dynamic>{'user_id': 'user-1', 'amount_minor': 401},
      ]);
      expect(payload['splits'], hasLength(3));
      final payloadSplits = (payload['splits'] as List<dynamic>)
          .cast<Map<String, dynamic>>();
      expect(
        <String, int?>{
          for (final split in payloadSplits)
            split['user_id'] as String: split['input_value'] as int?,
        },
        <String, int?>{'bob': 1, 'meera': 1, 'user-1': 2},
      );
      expect(<String, int>{
        for (final split in payloadSplits)
          split['user_id'] as String: split['amount_minor'] as int,
      }, canonical);

      final sub = container.listen(
        groupExpensesProvider('g-parity'),
        (_, _) {},
      );
      addTearDown(sub.close);
      final rows = await container.read(
        groupExpensesProvider('g-parity').future,
      );
      final row = rows.firstWhere((row) => row.expense.id == 'e-multi');
      expect(row.splitInputValues, <String, int?>{
        'user-1': 2,
        'bob': 1,
        'meera': 1,
      });
      expect(row.payers, validation.positivePayers);
      expect(row.splits, canonical);

      await seedMultiPayerSharesExpense(
        db,
        groupId: 'g-parity',
        expenseId: 'e-existing',
      );
      final expense = (await db.expensesDao.getExpense('e-existing'))!;
      final payers = <String, int>{
        for (final payer in await db.expensesDao.getPayers('e-existing'))
          payer.userId: payer.amountMinor,
      };
      final splits = <String, int>{
        for (final split in await db.expensesDao.getSplits('e-existing'))
          split.userId: split.amountMinor,
      };
      final inputs = <String, int?>{
        for (final split in await db.expensesDao.getSplits('e-existing'))
          split.userId: split.inputValue,
      };
      final editDraft = ExpenseDraft.fromExpense(
        expense: expense,
        payers: payers,
        splits: splits,
        splitInputValues: inputs,
        memberIds: editorMemberIds,
        currentUserId: 'user-1',
      );
      expect(editDraft.isEdit, isTrue);
      expect(editDraft.editId, 'e-existing');
      expect(editDraft.baseVersion, 2);
      expect(editDraft.splitMode, SplitMode.shares);
      expect(editDraft.multi, isTrue);
      expect(editDraft.payers, payers);
      expect(editDraft.participants['user-1']!.shares, 2);
      expect(editDraft.participants['bob']!.shares, 1);
      expect(editDraft.participants['meera']!.shares, 1);
      expect(editDraft.participants.values.every((p) => p.selected), isTrue);
      expect(editDraft.validate().allocations, splits);
      expect(editDraft.validate().allocations, canonical);
      expect(editDraft.validate().positivePayers, payers);

      await repo.update(
        'e-existing',
        editDraft.withTitle('Sunset drinks updated'),
        2,
      );
      final updated = (await db.expensesDao.getExpense('e-existing'))!;
      expect(updated.description, 'Sunset drinks updated');
      expect(<String, int>{
        for (final payer in await db.expensesDao.getPayers('e-existing'))
          payer.userId: payer.amountMinor,
      }, payers);
      expect(<String, int>{
        for (final split in await db.expensesDao.getSplits('e-existing'))
          split.userId: split.amountMinor,
      }, splits);
      expect(<String, int?>{
        for (final split in await db.expensesDao.getSplits('e-existing'))
          split.userId: split.inputValue,
      }, inputs);
      final editOutbox = await db.outboxDao.get(
        OutboxScopeKeys.expense('g-parity', 'e-existing'),
      );
      expect(editOutbox!.op, 'update');
      expect(editOutbox.baseVersion, 2);
      final editPayload =
          jsonDecode(editOutbox.payload!) as Map<String, dynamic>;
      expect(editPayload['base_version'], 2);
      expect(editPayload['payers'], hasLength(3));
      expect(editPayload['splits'], hasLength(3));
    });
  });

  group('AddExpenseSheet keypad and meta', () {
    testWidgets(
      'starts with keypad open, hides on Done, edits exact minor units and '
      'shows caret only while keypad active',
      (tester) async {
        final db = openGroupsTestDb();
        await seedExpenseEditorGroup(db);
        await pumpExpenseSheet(
          tester,
          db: db,
          catalog: catalog,
          currency: catalog.lookup('EUR')!,
        );

        expect(find.byKey(const Key('add-expense-sheet')), findsOneWidget);
        expect(find.text('New expense'), findsOneWidget);
        expect(find.text('LISBON WEEKEND · EUR'), findsOneWidget);
        expect(find.text('EUR · exact cents'), findsOneWidget);
        expect(find.byKey(const Key('expense-keypad')), findsOneWidget);
        expect(find.byKey(const Key('expense-amount-caret')), findsOneWidget);
        expect(amountDisplayDigits(tester), '0.00');
        expect(keyedText(tester, 'expense-amount-symbol'), '€');
        expect(keyedText(tester, 'expense-validation-note'), 'Enter an amount');
        expect(_note(tester).style!.color, TeiloColors.rose);
        expect(_ctaState(tester), TeiloCtaState.disabled);

        await _enterTitle(tester, 'Dinner at Time Out Market');
        expect(find.byKey(const Key('expense-keypad')), findsNothing);
        expect(_ctaState(tester), TeiloCtaState.disabled);

        await _tapVisible(tester, find.byKey(const Key('expense-amount-tile')));
        expect(find.byKey(const Key('expense-keypad')), findsOneWidget);
        await enterKeypadDigits(tester, '4500');
        expect(amountDisplayDigits(tester), '45.00');
        expect(keyedText(tester, 'split-allocated-user-1'), '€15.00');
        expect(keyedText(tester, 'split-allocated-bob'), '€15.00');
        expect(keyedText(tester, 'split-allocated-meera'), '€15.00');
        expect(
          keyedText(tester, 'expense-validation-note'),
          'Adds up to €45.00 · exact to the cent',
        );
        expect(_note(tester).style!.color, TeiloColors.acid);
        expect(_ctaState(tester), TeiloCtaState.idle);

        await tester.tap(find.byKey(const Key('teilo-keypad-delete')));
        await tester.pump();
        expect(amountDisplayDigits(tester), '4.50');
        expect(
          keyedText(tester, 'expense-validation-note'),
          'Adds up to €4.50 · exact to the cent',
        );

        await tester.tap(find.text('DONE'));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('expense-keypad')), findsNothing);
        expect(find.byKey(const Key('expense-amount-caret')), findsNothing);

        await _tapVisible(tester, find.byKey(const Key('expense-amount-tile')));
        expect(find.byKey(const Key('expense-keypad')), findsOneWidget);
        expect(find.byKey(const Key('expense-amount-caret')), findsOneWidget);
      },
    );

    testWidgets('keypad strips leading zeros and caps at ten digits', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedExpenseEditorGroup(db);
      await pumpExpenseSheet(
        tester,
        db: db,
        catalog: catalog,
        currency: catalog.lookup('EUR')!,
      );

      await tapKeypadDigit(tester, '0');
      await tapKeypadDigit(tester, '0');
      await tapKeypadDigit(tester, '5');
      expect(amountDisplayDigits(tester), '0.05');

      await tester.tap(find.byKey(const Key('teilo-keypad-delete')));
      await tester.pump();
      expect(amountDisplayDigits(tester), '0.00');
      await tester.tap(find.byKey(const Key('teilo-keypad-delete')));
      await tester.pump();
      expect(amountDisplayDigits(tester), '0.00');

      await tapKeypadDigit(tester, '1');
      for (var index = 0; index < 10; index++) {
        await tapKeypadDigit(tester, '0');
      }
      expect(amountDisplayDigits(tester), '10,000,000.00');
      await tapKeypadDigit(tester, '2');
      expect(amountDisplayDigits(tester), '10,000,000.00');
      expect(
        keyedText(tester, 'expense-validation-note'),
        'Adds up to €10,000,000.00 · exact to the cent',
      );
    });

    testWidgets('JPY sheet formats whole yen and exact-to-the-yen note', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedExpenseEditorGroup(
        db,
        groupId: 'g-jpy',
        name: 'Tokyo 2027',
        currency: 'JPY',
        memberIds: const <String>['user-1', 'kenji'],
        includeKenji: true,
      );
      await pumpExpenseSheet(
        tester,
        db: db,
        catalog: catalog,
        currency: catalog.lookup('JPY')!,
        groupId: 'g-jpy',
        groupName: 'Tokyo 2027',
        memberIds: const <String>['user-1', 'kenji'],
        profiles: editorProfiles(includeKenji: true),
      );

      expect(find.text('JPY · whole yen'), findsOneWidget);
      expect(find.text('Typed in yen · no decimals'), findsOneWidget);
      await _enterTitle(tester, 'Museum tickets');
      await _tapVisible(tester, find.byKey(const Key('expense-amount-tile')));
      await enterKeypadDigits(tester, '500');
      expect(amountDisplayDigits(tester), '500');
      expect(keyedText(tester, 'expense-amount-symbol'), '¥');
      expect(keyedText(tester, 'split-allocated-user-1'), '¥250');
      expect(keyedText(tester, 'split-allocated-kenji'), '¥250');
      expect(
        keyedText(tester, 'expense-validation-note'),
        'Adds up to ¥500 · exact to the yen',
      );
      expect(_ctaState(tester), TeiloCtaState.idle);
    });

    testWidgets('meta tiles cycle payer and category and pick a date', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedExpenseEditorGroup(db);
      await pumpExpenseSheet(
        tester,
        db: db,
        catalog: catalog,
        currency: catalog.lookup('EUR')!,
        initialDraft: titledDraft(),
      );
      await hideExpenseKeypad(tester);

      expect(keyedText(tester, 'expense-payer-value'), 'You');
      await _tapVisible(tester, find.byKey(const Key('expense-meta-paid-by')));
      expect(keyedText(tester, 'expense-payer-value'), 'Bob');
      await _tapVisible(tester, find.byKey(const Key('expense-meta-paid-by')));
      expect(keyedText(tester, 'expense-payer-value'), 'Meera');
      await _tapVisible(tester, find.byKey(const Key('expense-meta-paid-by')));
      expect(keyedText(tester, 'expense-payer-value'), 'You');

      expect(keyedText(tester, 'expense-category-value'), 'Food & drink');
      await _tapVisible(tester, find.byKey(const Key('expense-meta-category')));
      expect(keyedText(tester, 'expense-category-value'), 'Groceries');
      await _tapVisible(tester, find.byKey(const Key('expense-meta-category')));
      expect(keyedText(tester, 'expense-category-value'), 'Transport');

      expect(keyedText(tester, 'expense-date-value'), 'Today');
      await _tapVisible(tester, find.byKey(const Key('expense-meta-date')));
      await tester.pumpAndSettle();
      expect(find.byType(DatePickerDialog), findsOneWidget);
      await tester.tap(find.text('15'));
      await tester.pump();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(keyedText(tester, 'expense-date-value'), '15 Dec');
    });
  });

  group('AddExpenseSheet split modes', () {
    testWidgets(
      'equal and percent modes preview allocations, count selected people and '
      'validate sums',
      (tester) async {
        final db = openGroupsTestDb();
        await seedExpenseEditorGroup(db);
        await pumpExpenseSheet(
          tester,
          db: db,
          catalog: catalog,
          currency: catalog.lookup('EUR')!,
          initialDraft: titledDraft(),
        );
        await hideExpenseKeypad(tester);

        expect(find.text('3 people'), findsOneWidget);
        expect(keyedText(tester, 'split-allocated-user-1'), '€15.00');
        expect(keyedText(tester, 'split-allocated-bob'), '€15.00');
        expect(keyedText(tester, 'split-allocated-meera'), '€15.00');
        expect(
          keyedText(tester, 'expense-validation-note'),
          'Adds up to €45.00 · exact to the cent',
        );

        await _tapVisible(
          tester,
          find.byKey(const Key('split-participant-checkbox-meera')),
        );
        expect(find.text('2 people'), findsOneWidget);
        expect(keyedText(tester, 'split-allocated-user-1'), '€22.50');
        expect(keyedText(tester, 'split-allocated-bob'), '€22.50');
        expect(keyedText(tester, 'split-allocated-meera'), '—');
        expect(_ctaState(tester), TeiloCtaState.idle);

        await _tapVisible(
          tester,
          find.byKey(const Key('split-participant-checkbox-bob')),
        );
        expect(find.text('1 person'), findsOneWidget);
        expect(keyedText(tester, 'split-allocated-user-1'), '€45.00');

        await _tapVisible(
          tester,
          find.byKey(const Key('split-participant-checkbox-user-1')),
        );
        expect(find.text('0 people'), findsOneWidget);
        expect(
          keyedText(tester, 'expense-validation-note'),
          'Pick at least one person',
        );
        expect(_note(tester).style!.color, TeiloColors.rose);
        expect(_ctaState(tester), TeiloCtaState.disabled);

        await _tapVisible(
          tester,
          find.byKey(const Key('split-participant-checkbox-user-1')),
        );
        await _tapVisible(
          tester,
          find.byKey(const Key('split-participant-checkbox-bob')),
        );
        await _tapVisible(
          tester,
          find.byKey(const Key('split-participant-checkbox-meera')),
        );
        await _tapVisible(tester, find.text('PERCENT'));
        expect(keyedText(tester, 'split-allocated-user-1'), '€15.00');
        expect(keyedText(tester, 'split-allocated-bob'), '€15.00');
        expect(keyedText(tester, 'split-allocated-meera'), '€15.00');
        expect(
          stepperDisplay(tester, 'split-participant-stepper-user-1'),
          '33.34%',
        );
        expect(
          stepperDisplay(tester, 'split-participant-stepper-bob'),
          '33.33%',
        );

        await tapStepper(
          tester,
          'split-participant-stepper-user-1',
          increment: false,
        );
        expect(
          stepperDisplay(tester, 'split-participant-stepper-user-1'),
          '28.34%',
        );
        expect(
          keyedText(tester, 'expense-validation-note'),
          '5.00% left to assign',
        );
        expect(_note(tester).style!.color, TeiloColors.rose);
        expect(_ctaState(tester), TeiloCtaState.disabled);

        await tapStepper(
          tester,
          'split-participant-stepper-user-1',
          increment: true,
        );
        expect(
          keyedText(tester, 'expense-validation-note'),
          'Adds up to €45.00 · exact to the cent',
        );
        await tapStepper(
          tester,
          'split-participant-stepper-user-1',
          increment: true,
        );
        expect(keyedText(tester, 'expense-validation-note'), '5.00% over 100%');
        expect(_ctaState(tester), TeiloCtaState.disabled);
        await tapStepper(
          tester,
          'split-participant-stepper-user-1',
          increment: false,
        );
        expect(_ctaState(tester), TeiloCtaState.idle);
      },
    );

    testWidgets('shares mode previews 2:1:1 and validates positive sum', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedExpenseEditorGroup(db);
      await pumpExpenseSheet(
        tester,
        db: db,
        catalog: catalog,
        currency: catalog.lookup('EUR')!,
        initialDraft: titledDraft(amountMinor: 1000),
      );
      await hideExpenseKeypad(tester);
      await _tapVisible(tester, find.text('SHARES'));

      expect(stepperDisplay(tester, 'split-participant-stepper-user-1'), '1×');
      await tapStepper(
        tester,
        'split-participant-stepper-user-1',
        increment: true,
      );
      expect(stepperDisplay(tester, 'split-participant-stepper-user-1'), '2×');
      expect(keyedText(tester, 'split-allocated-user-1'), '€5.00');
      expect(keyedText(tester, 'split-allocated-bob'), '€2.50');
      expect(keyedText(tester, 'split-allocated-meera'), '€2.50');
      expect(
        keyedText(tester, 'expense-validation-note'),
        'Adds up to €10.00 · exact to the cent',
      );

      await tapStepper(
        tester,
        'split-participant-stepper-bob',
        increment: false,
      );
      await tapStepper(
        tester,
        'split-participant-stepper-meera',
        increment: false,
      );
      await tapStepper(
        tester,
        'split-participant-stepper-user-1',
        increment: false,
      );
      await tapStepper(
        tester,
        'split-participant-stepper-user-1',
        increment: false,
      );
      expect(stepperDisplay(tester, 'split-participant-stepper-user-1'), '0×');
      expect(
        keyedText(tester, 'expense-validation-note'),
        'Give someone at least one share',
      );
      expect(_ctaState(tester), TeiloCtaState.disabled);

      await tapStepper(
        tester,
        'split-participant-stepper-user-1',
        increment: true,
      );
      expect(keyedText(tester, 'split-allocated-user-1'), '€10.00');
      expect(keyedText(tester, 'split-allocated-bob'), '€0.00');
      expect(keyedText(tester, 'split-allocated-meera'), '€0.00');
      expect(_ctaState(tester), TeiloCtaState.idle);
    });

    testWidgets('exact mode seeds equal values and validates mismatch notes', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedExpenseEditorGroup(db);
      await pumpExpenseSheet(
        tester,
        db: db,
        catalog: catalog,
        currency: catalog.lookup('EUR')!,
        initialDraft: titledDraft(),
      );
      await hideExpenseKeypad(tester);
      await _tapVisible(tester, find.text('EXACT'));

      expect(
        stepperDisplay(tester, 'split-participant-stepper-user-1'),
        '€15.00',
      );
      expect(keyedText(tester, 'split-allocated-bob'), '€15.00');
      expect(
        keyedText(tester, 'expense-validation-note'),
        'Adds up to €45.00 · exact to the cent',
      );

      await tapStepper(
        tester,
        'split-participant-stepper-user-1',
        increment: true,
      );
      expect(
        stepperDisplay(tester, 'split-participant-stepper-user-1'),
        '€16.00',
      );
      expect(
        keyedText(tester, 'expense-validation-note'),
        '€1.00 over the total',
      );
      expect(_ctaState(tester), TeiloCtaState.disabled);

      await tapStepper(
        tester,
        'split-participant-stepper-user-1',
        increment: false,
      );
      await tapStepper(
        tester,
        'split-participant-stepper-user-1',
        increment: false,
      );
      expect(
        stepperDisplay(tester, 'split-participant-stepper-user-1'),
        '€14.00',
      );
      expect(
        keyedText(tester, 'expense-validation-note'),
        '€1.00 left to assign',
      );
      expect(_ctaState(tester), TeiloCtaState.disabled);
      await tapStepper(
        tester,
        'split-participant-stepper-user-1',
        increment: true,
      );
      expect(_ctaState(tester), TeiloCtaState.idle);
    });
  });

  group('AddExpenseSheet multi-payer', () {
    testWidgets(
      'toggle reveals payer steppers, validates payer sums and locks paid-by '
      'cycling',
      (tester) async {
        final db = openGroupsTestDb();
        await seedExpenseEditorGroup(db);
        await pumpExpenseSheet(
          tester,
          db: db,
          catalog: catalog,
          currency: catalog.lookup('EUR')!,
          initialDraft: titledDraft(),
        );
        await hideExpenseKeypad(tester);

        expect(find.byKey(const Key('payer-list')), findsNothing);
        await _tapVisible(
          tester,
          find.byKey(const Key('expense-multi-toggle')),
        );
        expect(find.byKey(const Key('payer-list')), findsOneWidget);
        expect(stepperDisplay(tester, 'payer-stepper-user-1'), '€45.00');
        expect(stepperDisplay(tester, 'payer-stepper-bob'), '€0.00');
        expect(stepperDisplay(tester, 'payer-stepper-meera'), '€0.00');
        expect(keyedText(tester, 'expense-payer-value'), 'Multiple payers');
        expect(
          keyedText(tester, 'expense-validation-note'),
          'Adds up to €45.00 · 1 payer',
        );
        await _tapVisible(
          tester,
          find.byKey(const Key('expense-meta-paid-by')),
        );
        expect(keyedText(tester, 'expense-payer-value'), 'Multiple payers');

        await tapStepper(tester, 'payer-stepper-user-1', increment: false);
        expect(stepperDisplay(tester, 'payer-stepper-user-1'), '€44.00');
        expect(
          keyedText(tester, 'expense-validation-note'),
          '€1.00 left to assign to payers',
        );
        expect(_ctaState(tester), TeiloCtaState.disabled);
        await tapStepper(tester, 'payer-stepper-user-1', increment: true);
        await tapStepper(tester, 'payer-stepper-bob', increment: true);
        expect(stepperDisplay(tester, 'payer-stepper-bob'), '€1.00');
        expect(
          keyedText(tester, 'expense-validation-note'),
          '€1.00 over the total in payers',
        );
        expect(_ctaState(tester), TeiloCtaState.disabled);
        await tapStepper(tester, 'payer-stepper-bob', increment: false);
        await tapStepper(tester, 'payer-stepper-user-1', increment: false);
        await tapStepper(tester, 'payer-stepper-bob', increment: true);
        expect(stepperDisplay(tester, 'payer-stepper-user-1'), '€44.00');
        expect(stepperDisplay(tester, 'payer-stepper-bob'), '€1.00');
        expect(
          keyedText(tester, 'expense-validation-note'),
          'Adds up to €45.00 · 2 payers',
        );
        expect(_ctaState(tester), TeiloCtaState.idle);

        await _tapVisible(
          tester,
          find.byKey(const Key('expense-multi-toggle')),
        );
        expect(find.byKey(const Key('payer-list')), findsNothing);
        expect(keyedText(tester, 'expense-payer-value'), 'You');
        expect(
          keyedText(tester, 'expense-validation-note'),
          'Adds up to €45.00 · exact to the cent',
        );
        expect(_ctaState(tester), TeiloCtaState.idle);
      },
    );
  });

  group('AddExpenseSheet validation and saving', () {
    testWidgets('disables CTA and validates title bounds and required errors', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedExpenseEditorGroup(db);
      await pumpExpenseSheet(
        tester,
        db: db,
        catalog: catalog,
        currency: catalog.lookup('EUR')!,
      );

      expect(_ctaState(tester), TeiloCtaState.disabled);
      await _enterTitle(tester, 'a' * 201);
      expect(find.text('Use 200 characters or fewer.'), findsOneWidget);
      expect(_ctaState(tester), TeiloCtaState.disabled);

      await _enterTitle(tester, 'a' * 200);
      expect(find.text('Use 200 characters or fewer.'), findsNothing);
      expect(_ctaState(tester), TeiloCtaState.disabled);

      await _enterTitle(tester, '');
      expect(find.text('Enter what this was for.'), findsOneWidget);
      expect(_ctaState(tester), TeiloCtaState.disabled);

      await _enterTitle(tester, '   ');
      expect(find.text('Enter what this was for.'), findsOneWidget);
      expect(_ctaState(tester), TeiloCtaState.disabled);

      await _enterTitle(tester, 'Dinner');
      await _tapVisible(tester, find.byKey(const Key('expense-amount-tile')));
      await enterKeypadDigits(tester, '1200');
      expect(_ctaState(tester), TeiloCtaState.idle);
    });

    testWidgets('saving shows busy then saved and dispatches local+sync', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedExpenseEditorGroup(db);
      final sync = TestSyncController(const SyncState());
      final gate = Completer<void>();
      final savedIds = <String>[];
      final container = await pumpExpenseSheet(
        tester,
        db: db,
        catalog: catalog,
        currency: catalog.lookup('EUR')!,
        syncController: sync,
        initialDraft: titledDraft(id: 'e-save'),
        onSaved: savedIds.add,
        extraOverrides: <Override>[
          expensesRepositoryProvider.overrideWith(
            (ref) => DelayedExpensesRepository(
              db: db,
              userId: 'user-1',
              clock: testGroupsClock(),
              writer: ref.watch(mutationWriterProvider),
              gate: gate,
            ),
          ),
        ],
      );
      await hideExpenseKeypad(tester);
      await _tapVisible(tester, find.byKey(const Key('expense-save-cta')));

      expect(_ctaState(tester), TeiloCtaState.busy);
      expect(find.text('SAVING…'), findsOneWidget);
      expect(await db.expensesDao.getExpenses('g-eur'), isEmpty);
      expect(await db.outboxDao.getAll(), isEmpty);
      expect(savedIds, isEmpty);

      gate.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1));
      expect(_ctaState(tester), TeiloCtaState.saved);
      expect(find.text('SAVED'), findsOneWidget);
      expect(find.byType(DrawCheck), findsOneWidget);
      expect(savedIds, isEmpty);
      expect(container.read(expenseFlashProvider), contains('e-save'));
      final rows = await db.expensesDao.getExpenses('g-eur');
      expect(rows, hasLength(1));
      expect(rows.single.id, 'e-save');
      final outbox = await db.outboxDao.get(
        OutboxScopeKeys.expense('g-eur', 'e-save'),
      );
      expect(outbox!.op, 'create');
      expect(sync.calls, contains('kick'));

      await tester.pump(const Duration(milliseconds: 620));
      await tester.pump();
      expect(savedIds, <String>['e-save']);
    });

    testWidgets('saving failure shows an inline error and re-enables CTA', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedExpenseEditorGroup(db);
      await pumpExpenseSheet(
        tester,
        db: db,
        catalog: catalog,
        currency: catalog.lookup('EUR')!,
        initialDraft: titledDraft(id: 'e-fail'),
        extraOverrides: <Override>[
          expensesRepositoryProvider.overrideWith(
            (ref) => FailingExpensesRepository(
              db: db,
              userId: 'user-1',
              clock: testGroupsClock(),
              writer: ref.watch(mutationWriterProvider),
            ),
          ),
        ],
      );
      await hideExpenseKeypad(tester);
      await _tapVisible(tester, find.byKey(const Key('expense-save-cta')));
      await tester.pump();
      expect(find.byKey(const Key('expense-save-error')), findsOneWidget);
      expect(find.text('Something went wrong. Try again.'), findsOneWidget);
      expect(_ctaState(tester), TeiloCtaState.idle);
    });

    testWidgets('renders at 200% text scale without overflow', (tester) async {
      final db = openGroupsTestDb();
      await seedExpenseEditorGroup(db);
      await pumpExpenseSheet(
        tester,
        db: db,
        catalog: catalog,
        currency: catalog.lookup('EUR')!,
        textScale: 2,
        initialDraft: titledDraft()
            .withSplitMode(SplitMode.shares)
            .withParticipant('user-1', shares: 2)
            .withMulti(true, memberIds: editorMemberIds)
            .withPayerAmount('user-1', 2500)
            .withPayerAmount('bob', 2000),
      );
      await hideExpenseKeypad(tester);
      expect(find.byKey(const Key('add-expense-sheet')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Expense routes and FAB', () {
    testWidgets(
      'FAB opens add sheet, saves locally and returns to Expenses with a '
      'pending row',
      (tester) async {
        final db = openGroupsTestDb();
        await seedGroupDetailFixture(db);
        final harness = await pumpTeiloRouter(
          tester,
          authState: const AuthState.signedIn('user-1'),
          bootState: const BootState.readyAuthenticated(testAuthUser),
          database: db,
          reducedMotion: true,
        );
        harness.router.go('/groups/g-eur');
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('group-fab')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('add-expense-sheet')), findsOneWidget);
        expect(find.byKey(const Key('expense-keypad')), findsOneWidget);

        await _enterTitle(tester, 'New rooftop dinner');
        await _tapVisible(tester, find.byKey(const Key('expense-amount-tile')));
        await enterKeypadDigits(tester, '1000');
        await _tapVisible(tester, find.text('DONE'));
        await _tapVisible(tester, find.byKey(const Key('expense-save-cta')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 700));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(find.byKey(const Key('add-expense-sheet')), findsNothing);
        expect(harness.path, '/groups/g-eur');
        expect(find.text('New rooftop dinner'), findsOneWidget);
        expect(find.text('Syncing · '), findsOneWidget);
        final expenses = await db.expensesDao.getExpenses('g-eur');
        expect(expenses, hasLength(5));
        expect(
          expenses.any(
            (expense) => expense.description == 'New rooftop dinner',
          ),
          isTrue,
        );
        final outbox = await db.outboxDao.getAll();
        expect(
          outbox.where(
            (row) =>
                row.entityType == OutboxEntityTypes.expense &&
                row.op == OutboxOps.create,
          ),
          hasLength(1),
        );
      },
    );

    testWidgets('FAB on Balances switches to Expenses after saving', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedGroupDetailFixture(db);
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedIn('user-1'),
        bootState: const BootState.readyAuthenticated(testAuthUser),
        database: db,
        reducedMotion: true,
      );
      harness.router.go('/groups/g-eur?tab=balances');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('group-tab-balances')), findsOneWidget);

      await tester.tap(find.byKey(const Key('group-fab')));
      await tester.pumpAndSettle();
      await _enterTitle(tester, 'Balance tab snack');
      await _tapVisible(tester, find.byKey(const Key('expense-amount-tile')));
      await enterKeypadDigits(tester, '500');
      await _tapVisible(tester, find.text('DONE'));
      await _tapVisible(tester, find.byKey(const Key('expense-save-cta')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byKey(const Key('add-expense-sheet')), findsNothing);
      expect(find.byKey(const Key('group-tab-expenses')), findsOneWidget);
      expect(find.text('Balance tab snack'), findsOneWidget);
    });

    testWidgets(
      'edit route from detail opens prefilled multi-payer sheet and retains '
      'payer assignment on save',
      (tester) async {
        final db = openGroupsTestDb();
        await seedGroupDetailFixture(db);
        await seedMultiPayerSharesExpense(db);
        final harness = await pumpTeiloRouter(
          tester,
          authState: const AuthState.signedIn('user-1'),
          bootState: const BootState.readyAuthenticated(testAuthUser),
          database: db,
          reducedMotion: true,
        );
        harness.router.go('/groups/g-eur/expenses/e-multi');
        await tester.pumpAndSettle();
        expect(find.byType(ExpenseDetailScreen), findsOneWidget);
        expect(
          TeiloRoutes.expenseEdit('g-eur', 'e-multi'),
          '/groups/g-eur/expenses/e-multi/edit',
        );

        await tester.tap(find.byKey(const Key('expense-detail-edit')));
        await tester.pumpAndSettle();
        expect(harness.path, '/groups/g-eur/expenses/e-multi/edit');
        expect(find.byKey(const Key('add-expense-sheet')), findsOneWidget);
        expect(find.text('Edit expense'), findsOneWidget);
        expect(find.text('SAVE CHANGES'), findsOneWidget);
        expect(find.byKey(const Key('expense-keypad')), findsNothing);

        final titleField = expenseFieldInput('expense-title-field');
        expect(
          tester.widget<TextField>(titleField).controller!.text,
          'Sunset drinks at Park Bar',
        );
        expect(amountDisplayDigits(tester), '10.01');
        expect(keyedText(tester, 'expense-payer-value'), 'Multiple payers');
        expect(find.byKey(const Key('payer-list')), findsOneWidget);
        expect(stepperDisplay(tester, 'payer-stepper-user-1'), '€4.01');
        expect(stepperDisplay(tester, 'payer-stepper-bob'), '€3.50');
        expect(stepperDisplay(tester, 'payer-stepper-meera'), '€2.50');
        expect(keyedText(tester, 'expense-category-value'), 'Food & drink');
        expect(keyedText(tester, 'expense-date-value'), 'Yesterday');
        expect(
          stepperDisplay(tester, 'split-participant-stepper-user-1'),
          '2×',
        );
        expect(stepperDisplay(tester, 'split-participant-stepper-bob'), '1×');
        expect(keyedText(tester, 'split-allocated-user-1'), '€5.01');
        expect(keyedText(tester, 'split-allocated-bob'), '€2.50');
        expect(keyedText(tester, 'split-allocated-meera'), '€2.50');
        expect(
          keyedText(tester, 'expense-validation-note'),
          'Adds up to €10.01 · 3 payers',
        );
        expect(_ctaState(tester), TeiloCtaState.idle);

        await _enterTitle(tester, 'Sunset drinks updated');
        await _tapVisible(tester, find.byKey(const Key('expense-save-cta')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 700));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pumpAndSettle();

        expect(harness.path, '/groups/g-eur/expenses/e-multi');
        expect(find.byType(ExpenseDetailScreen), findsOneWidget);
        final updated = (await db.expensesDao.getExpense('e-multi'))!;
        expect(updated.description, 'Sunset drinks updated');
        expect(updated.amountMinor, 1001);
        expect(updated.splitMode, 'shares');
        expect(
          <String, int>{
            for (final payer in await db.expensesDao.getPayers('e-multi'))
              payer.userId: payer.amountMinor,
          },
          <String, int>{'user-1': 401, 'bob': 350, 'meera': 250},
        );
        expect(
          <String, int>{
            for (final split in await db.expensesDao.getSplits('e-multi'))
              split.userId: split.amountMinor,
          },
          <String, int>{'user-1': 501, 'bob': 250, 'meera': 250},
        );
        expect(
          <String, int?>{
            for (final split in await db.expensesDao.getSplits('e-multi'))
              split.userId: split.inputValue,
          },
          <String, int?>{'user-1': 2, 'bob': 1, 'meera': 1},
        );
        final outbox = await db.outboxDao.get(
          OutboxScopeKeys.expense('g-eur', 'e-multi'),
        );
        expect(outbox!.op, 'update');
        expect(outbox.baseVersion, 2);
      },
    );

    testWidgets('edit route cancel pops back to detail without changes', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedGroupDetailFixture(db);
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedIn('user-1'),
        bootState: const BootState.readyAuthenticated(testAuthUser),
        database: db,
        reducedMotion: true,
      );
      harness.router.go('/groups/g-eur/expenses/e-dinner');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('expense-detail-edit')));
      await tester.pumpAndSettle();
      expect(harness.path, '/groups/g-eur/expenses/e-dinner/edit');
      final titleField = expenseFieldInput('expense-title-field');
      expect(
        tester.widget<TextField>(titleField).controller!.text,
        'Dinner at Time Out Market',
      );
      await _enterTitle(tester, 'Should not save');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(harness.path, '/groups/g-eur/expenses/e-dinner');
      expect(find.byType(ExpenseDetailScreen), findsOneWidget);
      final unchanged = (await db.expensesDao.getExpense('e-dinner'))!;
      expect(unchanged.description, 'Dinner at Time Out Market');
    });

    testWidgets('edited expense row highlights when flashed on Expenses', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedGroupDetailFixture(db);
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedIn('user-1'),
        bootState: const BootState.readyAuthenticated(testAuthUser),
        database: db,
      );
      harness.router.go('/groups/g-eur');
      await tester.pumpAndSettle();
      expect(
        find.byWidgetPredicate(
          (widget) => widget is FlashOnChange && widget.highlight,
        ),
        findsNothing,
      );

      harness.container.read(expenseFlashProvider.notifier).flash(<String>[
        'e-dinner',
      ]);
      await tester.pump();
      expect(
        find.byWidgetPredicate(
          (widget) => widget is FlashOnChange && widget.highlight,
        ),
        findsOneWidget,
      );
      await tester.pump();
      expect(harness.container.read(expenseFlashProvider), isEmpty);
    });

    testWidgets('edit route in a left group is not reachable', (tester) async {
      final db = openGroupsTestDb();
      await seedLeftGroupFixture(db);
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedIn('user-1'),
        bootState: const BootState.readyAuthenticated(testAuthUser),
        database: db,
        reducedMotion: true,
      );
      harness.router.go('/groups/g-left/expenses/e-tapas/edit');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('add-expense-sheet')), findsNothing);
      expect(harness.path, '/groups/g-left');
      expect(find.byKey(const Key('group-readonly-lock')), findsOneWidget);
    });
  });

  group('Add expense goldens', () {
    Future<void> settleAndHidePad(WidgetTester tester) async {
      await tester.pumpAndSettle();
      await hideExpenseKeypad(tester);
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump();
    }

    goldenTest(
      'add_expense_equal',
      (context) =>
          goldenExpenseSheetHost(catalog: catalog, draft: titledDraft()),
      platforms: const <TargetPlatform>[
        TargetPlatform.iOS,
        TargetPlatform.android,
      ],
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) => settleAndHidePad(tester),
    );

    goldenTest(
      'add_expense_equal_scale200',
      (context) =>
          goldenExpenseSheetHost(catalog: catalog, draft: titledDraft()),
      platforms: const <TargetPlatform>[
        TargetPlatform.iOS,
        TargetPlatform.android,
      ],
      textScale: 2,
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) => settleAndHidePad(tester),
    );

    goldenTest(
      'edit_expense',
      (context) => goldenExpenseSheetHost(catalog: catalog, draft: editDraft()),
      platforms: const <TargetPlatform>[
        TargetPlatform.iOS,
        TargetPlatform.android,
      ],
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) => settleAndHidePad(tester),
    );

    goldenTest(
      'add_expense_percent',
      (context) => goldenExpenseSheetHost(
        catalog: catalog,
        draft: titledDraft().withSplitMode(SplitMode.percent),
      ),
      platforms: const <TargetPlatform>[
        TargetPlatform.iOS,
        TargetPlatform.android,
      ],
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) => settleAndHidePad(tester),
    );

    goldenTest(
      'add_expense_shares',
      (context) => goldenExpenseSheetHost(
        catalog: catalog,
        draft: titledDraft()
            .withSplitMode(SplitMode.shares)
            .withParticipant('user-1', shares: 2),
      ),
      platforms: const <TargetPlatform>[
        TargetPlatform.iOS,
        TargetPlatform.android,
      ],
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) => settleAndHidePad(tester),
    );

    goldenTest(
      'add_expense_exact',
      (context) => goldenExpenseSheetHost(
        catalog: catalog,
        draft: titledDraft().withSplitMode(SplitMode.exact),
      ),
      platforms: const <TargetPlatform>[
        TargetPlatform.iOS,
        TargetPlatform.android,
      ],
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) => settleAndHidePad(tester),
    );

    goldenTest(
      'add_expense_multi_payer',
      (context) => goldenExpenseSheetHost(
        catalog: catalog,
        draft: titledDraft()
            .withMulti(true, memberIds: editorMemberIds)
            .withPayerAmount('user-1', 2000)
            .withPayerAmount('bob', 1500)
            .withPayerAmount('meera', 1000),
      ),
      platforms: const <TargetPlatform>[
        TargetPlatform.iOS,
        TargetPlatform.android,
      ],
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) => settleAndHidePad(tester),
    );

    goldenTest(
      'add_expense_validation_error',
      (context) => goldenExpenseSheetHost(
        catalog: catalog,
        draft: titledDraft()
            .withSplitMode(SplitMode.percent)
            .withParticipant('meera', percentBps: 0),
      ),
      platforms: const <TargetPlatform>[
        TargetPlatform.iOS,
        TargetPlatform.android,
      ],
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) async {
        await settleAndHidePad(tester);
        await tester.ensureVisible(
          find.byKey(const Key('expense-validation-note')),
        );
        await tester.pump();
      },
    );
  });
}

class FailingExpensesRepository extends ExpensesRepository {
  new({
    required super.db,
    required super.userId,
    required super.clock,
    required super.writer,
  });

  @override
  Future<String> create(ExpenseDraft draft) {
    throw const NetworkFailure();
  }
}
