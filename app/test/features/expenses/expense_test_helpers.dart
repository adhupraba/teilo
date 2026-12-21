import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/expenses/domain/expense_draft.dart';
import 'package:teilo/features/expenses/presentation/add_expense_sheet.dart';
import 'package:teilo/features/groups/data/groups_repository.dart';

import '../../support/pump.dart';
import '../groups/groups_test_helpers.dart';

/// Shared member ids for the standard three-person editor fixture.
const List<String> editorMemberIds = <String>['user-1', 'bob', 'meera'];

/// Builds cached profile rows for the standard editor fixture.
Map<String, Profile> editorProfiles({bool includeKenji = false}) {
  final stamp = DateTime.utc(2026, 12, 19);
  Profile profile({
    required String id,
    required String displayName,
    required int color,
  }) {
    return Profile(
      id: id,
      email: '',
      displayName: displayName,
      avatarColor: color,
      locale: 'en',
      notificationPrefs: '{}',
      serverVersion: 1,
      updatedAt: stamp,
      deleted: false,
    );
  }

  return <String, Profile>{
    'user-1': profile(id: 'user-1', displayName: 'Alice', color: 0),
    'bob': profile(id: 'bob', displayName: 'Bob', color: 1),
    'meera': profile(id: 'meera', displayName: 'Meera', color: 2),
    if (includeKenji)
      'kenji': profile(id: 'kenji', displayName: 'Kenji', color: 3),
  };
}

/// Seeds profiles, a group and active members for editor tests.
Future<void> seedExpenseEditorGroup(
  AppDatabase db, {
  String groupId = 'g-eur',
  String name = 'Lisbon Weekend',
  String currency = 'EUR',
  List<String> memberIds = editorMemberIds,
  bool includeKenji = false,
}) async {
  await seedProfile(db, id: 'user-1', displayName: 'Alice');
  await seedProfile(db, id: 'bob', displayName: 'Bob');
  await seedProfile(db, id: 'meera', displayName: 'Meera');
  if (includeKenji) {
    await seedProfile(db, id: 'kenji', displayName: 'Kenji');
  }
  await seedGroup(
    db,
    id: groupId,
    name: name,
    currency: currency,
    icon: 'plane',
    color: 0,
  );
  for (final id in memberIds) {
    await seedMember(
      db,
      groupId: groupId,
      userId: id,
      role: id == 'user-1' ? 'owner' : 'member',
    );
  }
}

/// Seeds an existing multi-payer shares expense directly in Drift.
Future<void> seedMultiPayerSharesExpense(
  AppDatabase db, {
  String groupId = 'g-eur',
  String expenseId = 'e-multi',
}) {
  return db.expensesDao.upsertExpenseWithParts(
    expenseId,
    ExpensesCompanion.insert(
      id: expenseId,
      groupId: groupId,
      description: 'Sunset drinks at Park Bar',
      amountMinor: 1001,
      currency: 'EUR',
      category: 'food_drink',
      expenseDate: '2026-12-18',
      notes: const Value('Rooftop'),
      splitMode: 'shares',
      createdBy: 'user-1',
      serverVersion: 2,
      updatedAt: DateTime.utc(2026, 12, 18, 20),
      deleted: const Value(false),
    ),
    payers: <ExpensePayersCompanion>[
      ExpensePayersCompanion.insert(
        expenseId: expenseId,
        userId: 'user-1',
        amountMinor: 401,
      ),
      ExpensePayersCompanion.insert(
        expenseId: expenseId,
        userId: 'bob',
        amountMinor: 350,
      ),
      ExpensePayersCompanion.insert(
        expenseId: expenseId,
        userId: 'meera',
        amountMinor: 250,
      ),
    ],
    splits: <ExpenseSplitsCompanion>[
      ExpenseSplitsCompanion.insert(
        expenseId: expenseId,
        userId: 'user-1',
        amountMinor: 501,
        inputValue: const Value(2),
      ),
      ExpenseSplitsCompanion.insert(
        expenseId: expenseId,
        userId: 'bob',
        amountMinor: 250,
        inputValue: const Value(1),
      ),
      ExpenseSplitsCompanion.insert(
        expenseId: expenseId,
        userId: 'meera',
        amountMinor: 250,
        inputValue: const Value(1),
      ),
    ],
  );
}

/// Builds a titled new draft for widget tests.
ExpenseDraft titledDraft({
  String id = 'e-new',
  String groupId = 'g-eur',
  String title = 'Dinner at Time Out Market',
  int amountMinor = 4500,
  List<String> memberIds = editorMemberIds,
  String date = '2026-12-19',
  String category = 'food_drink',
}) {
  return ExpenseDraft.newExpense(
    id: id,
    groupId: groupId,
    memberIds: memberIds,
    currentUserId: 'user-1',
    date: date,
  ).withTitle(title).withAmountMinor(amountMinor).withCategory(category);
}

/// Builds a prefilled multi-payer edit draft for golden tests.
ExpenseDraft editDraft() {
  final stamp = DateTime.utc(2026, 12, 18, 20);
  final expense = Expense(
    id: 'e-edit',
    groupId: 'g-eur',
    description: 'Sunset drinks at Park Bar',
    amountMinor: 1001,
    currency: 'EUR',
    category: 'food_drink',
    expenseDate: '2026-12-18',
    notes: 'Rooftop',
    splitMode: 'shares',
    createdBy: 'user-1',
    serverVersion: 2,
    updatedAt: stamp,
    deleted: false,
  );
  return ExpenseDraft.fromExpense(
    expense: expense,
    payers: const <String, int>{'user-1': 401, 'bob': 350, 'meera': 250},
    splits: const <String, int>{'user-1': 501, 'bob': 250, 'meera': 250},
    splitInputValues: const <String, int?>{'user-1': 2, 'bob': 1, 'meera': 1},
    memberIds: editorMemberIds,
    currentUserId: 'user-1',
  );
}

/// Pumps [AddExpenseSheet] directly inside the test host with real providers.
Future<ProviderContainer> pumpExpenseSheet(
  WidgetTester tester, {
  required AppDatabase db,
  required CurrencyCatalog catalog,
  required Currency currency,
  String groupId = 'g-eur',
  String groupName = 'Lisbon Weekend',
  List<String> memberIds = editorMemberIds,
  Map<String, Profile>? profiles,
  String currentUserId = 'user-1',
  ExpenseDraft? initialDraft,
  ValueChanged<String>? onSaved,
  VoidCallback? onCancel,
  TestSyncController? syncController,
  TargetPlatform platform = TargetPlatform.iOS,
  bool reducedMotion = true,
  double textScale = 1,
  List<Override> extraOverrides = const <Override>[],
}) async {
  final clock = testGroupsClock();
  final container = ProviderContainer(
    overrides: <Override>[
      ...groupDetailOverrides(
        db: db,
        catalog: catalog,
        clock: clock,
        syncController: syncController,
      ),
      groupsClockProvider.overrideWithValue(clock),
      ...extraOverrides,
    ],
  );
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.idle();
    container.dispose();
    await tester.idle();
    await tester.pump(const Duration(milliseconds: 1));
    await tester.idle();
  });
  debugDefaultTargetPlatformOverride = platform;
  addTearDown(() {
    debugDefaultTargetPlatformOverride = null;
  });
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: TeiloTestHost(
        platform: platform,
        textScale: textScale,
        reducedMotion: reducedMotion,
        child: Scaffold(
          backgroundColor: TeiloColors.graphite,
          body: AddExpenseSheet(
            groupId: groupId,
            groupName: groupName,
            currency: currency,
            memberIds: memberIds,
            profiles: profiles ?? editorProfiles(),
            currentUserId: currentUserId,
            initialDraft: initialDraft,
            onCancel: onCancel ?? () {},
            onSaved: onSaved ?? (_) {},
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

/// Hides the keypad with its Done key when it is open.
Future<void> hideExpenseKeypad(WidgetTester tester) async {
  if (find.byKey(const Key('expense-keypad')).evaluate().isEmpty) {
    return;
  }
  await tester.tap(find.text('DONE'));
  await tester.pumpAndSettle();
}

/// Taps a single amount keypad digit key.
Future<void> tapKeypadDigit(WidgetTester tester, String label) async {
  await tester.tap(find.byKey(ValueKey<String>('teilo-keypad-$label')));
  await tester.pump();
}

/// Enters a sequence of amount keypad digits.
Future<void> enterKeypadDigits(WidgetTester tester, String digits) async {
  for (final rune in digits.runes) {
    await tapKeypadDigit(tester, String.fromCharCode(rune));
  }
}

/// Reads the amount tile digits text.
String amountDisplayDigits(WidgetTester tester) {
  return tester
      .widget<Text>(find.byKey(const Key('expense-amount-display')))
      .data!;
}

/// Reads the text value of a keyed widget.
String keyedText(WidgetTester tester, String key) {
  return tester.widget<Text>(find.byKey(Key(key))).data!;
}

/// Finds the text field inside TeiloField keyed by [key].
Finder expenseFieldInput(String key) {
  return find.descendant(
    of: find.byKey(Key(key)),
    matching: find.byType(TextField),
  );
}

/// Reads the display value inside a keyed TeiloStepper.
String stepperDisplay(WidgetTester tester, String key) {
  final stepper = find.byKey(Key(key));
  final text = find.descendant(of: stepper, matching: find.byType(Text));
  return tester.widget<Text>(text.first).data!;
}

/// Taps a stepper increment or decrement control inside [key].
Future<void> tapStepper(
  WidgetTester tester,
  String key, {
  required bool increment,
}) async {
  final control = find.descendant(
    of: find.byKey(Key(key)),
    matching: find.byKey(
      Key(increment ? 'teilo-stepper-inc' : 'teilo-stepper-dec'),
    ),
  );
  await tester.ensureVisible(control);
  await tester.tap(control);
  await tester.pumpAndSettle();
}

/// Reads the right-hand allocated amount for [userId].
String splitAllocated(WidgetTester tester, String userId) {
  return keyedText(tester, 'split-allocated-$userId');
}

/// Builds a golden host wrapping [AddExpenseSheet] with provider overrides.
Widget goldenExpenseSheetHost({
  required CurrencyCatalog catalog,
  required ExpenseDraft draft,
  String currencyCode = 'EUR',
  List<String> memberIds = editorMemberIds,
  Map<String, Profile>? profiles,
  double textScale = 1,
}) {
  return ProviderScope(
    overrides: <Override>[
      groupsClockProvider.overrideWithValue(testGroupsClock()),
    ],
    child: Scaffold(
      backgroundColor: TeiloColors.graphite,
      body: AddExpenseSheet(
        groupId: draft.groupId,
        groupName: 'Lisbon Weekend',
        currency: catalog.lookup(currencyCode)!,
        memberIds: memberIds,
        profiles:
            profiles ?? editorProfiles(includeKenji: currencyCode == 'JPY'),
        currentUserId: 'user-1',
        initialDraft: draft,
        onCancel: () {},
        onSaved: (_) {},
      ),
    ),
  );
}
