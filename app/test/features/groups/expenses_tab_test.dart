import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/api/models/models.dart'
    show InviteCreateResponse, InviteListResponse;
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/expenses/data/expenses_repository.dart';
import 'package:teilo/features/expenses/presentation/expense_detail_placeholder.dart';
import 'package:teilo/features/groups/data/group_detail_repository.dart';
import 'package:teilo/features/groups/presentation/share_invite_sheet.dart';

import '../../app/router_test_helpers.dart';
import '../../support/fake_api.dart';
import 'groups_test_helpers.dart';

class RecordingClipboardWriter implements ClipboardWriter {
  final List<String> writes = <String>[];

  @override
  Future<void> writeText(String text) async {
    writes.add(text);
  }
}

GroupExpenseRowData _rowFor({
  required String id,
  required String title,
  required int amountMinor,
  required String category,
  required String date,
  required Map<String, int> payers,
  required Map<String, int> splits,
  required int effect,
  bool pending = false,
}) {
  final payerIds =
      payers.entries
          .where((entry) => entry.value > 0)
          .map((entry) => entry.key)
          .toList()
        ..sort((a, b) {
          if (a == 'user-1') return -1;
          if (b == 'user-1') return 1;
          return a.compareTo(b);
        });
  return GroupExpenseRowData(
    expense: Expense(
      id: id,
      groupId: 'g-eur',
      description: title,
      amountMinor: amountMinor,
      currency: 'EUR',
      category: category,
      expenseDate: date,
      splitMode: 'equal',
      createdBy: payers.keys.first,
      serverVersion: 1,
      updatedAt: DateTime.utc(2026, 12, 19, 9),
      deleted: false,
    ),
    payers: payers,
    splits: splits,
    payerIds: payerIds,
    yourEffectMinor: effect,
    pending: pending,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CurrencyCatalog catalog;
  setUpAll(() async {
    catalog = await CurrencyCatalog.fromAsset();
  });

  group('groupExpensesProvider', () {
    test('computes payer, non-payer, multi-payer, square, not involved and '
        'just-you effects', () async {
      final db = openGroupsTestDb();
      final clock = testGroupsClock();
      await seedProfile(db, id: 'user-1', displayName: 'Alice');
      await seedProfile(db, id: 'bob', displayName: 'Bob');
      await seedProfile(db, id: 'meera', displayName: 'Meera');
      await seedGroup(db, id: 'g-eur', name: 'Lisbon Weekend');
      await seedMember(db, groupId: 'g-eur', userId: 'user-1', role: 'owner');
      await seedMember(db, groupId: 'g-eur', userId: 'bob');
      await seedMember(db, groupId: 'g-eur', userId: 'meera');
      await seedGroup(db, id: 'g-other', name: 'Other');
      await seedMember(db, groupId: 'g-other', userId: 'user-1');
      await seedMember(db, groupId: 'g-other', userId: 'bob');

      await seedExpense(
        db,
        id: 'e-payer',
        groupId: 'g-eur',
        description: 'Payer dinner',
        amountMinor: 4500,
        category: 'food_drink',
        payers: const <String, int>{'user-1': 4500},
        splits: const <String, int>{'user-1': 1500, 'bob': 1500, 'meera': 1500},
        updatedAt: DateTime.utc(2026, 12, 19, 9),
      );
      await seedExpense(
        db,
        id: 'e-nonpayer',
        groupId: 'g-eur',
        description: 'Non payer tickets',
        amountMinor: 5400,
        category: 'entertainment',
        expenseDate: '2026-12-18',
        payers: const <String, int>{'bob': 5400},
        splits: const <String, int>{'user-1': 1800, 'bob': 1800, 'meera': 1800},
        updatedAt: DateTime.utc(2026, 12, 18, 20),
      );
      await seedExpense(
        db,
        id: 'e-multi',
        groupId: 'g-eur',
        description: 'Multi payer taxi',
        amountMinor: 5000,
        category: 'transport',
        expenseDate: '2026-12-17',
        payers: const <String, int>{'user-1': 3000, 'bob': 2000},
        splits: const <String, int>{'user-1': 2500, 'bob': 2500},
        updatedAt: DateTime.utc(2026, 12, 17, 9),
      );
      await seedExpense(
        db,
        id: 'e-square',
        groupId: 'g-eur',
        description: 'Square split',
        amountMinor: 1000,
        category: 'food_drink',
        expenseDate: '2026-12-16',
        payers: const <String, int>{'user-1': 500, 'bob': 500},
        splits: const <String, int>{'user-1': 500, 'bob': 500},
        updatedAt: DateTime.utc(2026, 12, 16, 9),
      );
      await seedExpense(
        db,
        id: 'e-notinv',
        groupId: 'g-eur',
        description: 'Bob only',
        amountMinor: 1000,
        category: 'general',
        expenseDate: '2026-12-15',
        payers: const <String, int>{'bob': 1000},
        splits: const <String, int>{'bob': 1000},
        updatedAt: DateTime.utc(2026, 12, 15, 9),
      );
      await seedExpense(
        db,
        id: 'e-justyou',
        groupId: 'g-eur',
        description: 'Just me',
        amountMinor: 1000,
        category: 'general',
        expenseDate: '2026-12-14',
        payers: const <String, int>{'user-1': 1000},
        splits: const <String, int>{'user-1': 1000},
        updatedAt: DateTime.utc(2026, 12, 14, 9),
      );
      await seedExpense(
        db,
        id: 'e-deleted',
        groupId: 'g-eur',
        description: 'Deleted expense',
        amountMinor: 1000,
        payers: const <String, int>{'user-1': 1000},
        splits: const <String, int>{'user-1': 1000},
      );
      await db.expensesDao.softDeleteExpense(
        'e-deleted',
        serverVersion: 2,
        updatedAt: DateTime.utc(2026, 12, 19, 10),
      );
      await seedExpense(
        db,
        id: 'e-other',
        groupId: 'g-other',
        description: 'Other group',
        amountMinor: 1000,
        payers: const <String, int>{'user-1': 1000},
        splits: const <String, int>{'user-1': 1000},
      );
      await seedPendingExpense(db, groupId: 'g-eur', expenseId: 'e-payer');

      final container = createGroupDetailContainer(
        db: db,
        catalog: catalog,
        clock: clock,
      );
      addTearDown(container.dispose);
      final sub = container.listen(groupExpensesProvider('g-eur'), (_, _) {});
      addTearDown(sub.close);
      final rows = await container.read(groupExpensesProvider('g-eur').future);
      final byId = <String, GroupExpenseRowData>{
        for (final row in rows) row.expense.id: row,
      };

      expect(rows, hasLength(6));
      expect(byId.containsKey('e-deleted'), isFalse);
      expect(byId.containsKey('e-other'), isFalse);

      expect(byId['e-payer']!.yourEffectMinor, 3000);
      expect(byId['e-payer']!.payerIds, <String>['user-1']);
      expect(byId['e-payer']!.pending, isTrue);

      expect(byId['e-nonpayer']!.yourEffectMinor, -1800);
      expect(byId['e-nonpayer']!.payerIds, <String>['bob']);
      expect(byId['e-nonpayer']!.pending, isFalse);

      expect(byId['e-multi']!.yourEffectMinor, 500);
      expect(byId['e-multi']!.payerIds, <String>['user-1', 'bob']);

      expect(byId['e-square']!.yourEffectMinor, 0);
      expect(byId['e-square']!.payerIds, <String>['user-1', 'bob']);

      expect(byId['e-notinv']!.yourEffectMinor, 0);
      expect(byId['e-justyou']!.yourEffectMinor, 0);

      expect(rows.map((row) => row.expense.id).toList(), <String>[
        'e-payer',
        'e-nonpayer',
        'e-multi',
        'e-square',
        'e-notinv',
        'e-justyou',
      ]);
    });

    test('filters case-insensitively and groups by local calendar day', () {
      final rows = <GroupExpenseRowData>[
        _rowFor(
          id: 'a',
          title: 'Dinner at Time Out Market',
          amountMinor: 4500,
          category: 'food_drink',
          date: '2026-12-19',
          payers: const <String, int>{'user-1': 4500},
          splits: const <String, int>{'user-1': 1500, 'bob': 3000},
          effect: 3000,
        ),
        _rowFor(
          id: 'b',
          title: 'Fado night tickets',
          amountMinor: 5400,
          category: 'entertainment',
          date: '2026-12-18',
          payers: const <String, int>{'bob': 5400},
          splits: const <String, int>{'user-1': 1800, 'bob': 3600},
          effect: -1800,
        ),
        _rowFor(
          id: 'c',
          title: 'Tram 28 tickets',
          amountMinor: 1890,
          category: 'transport',
          date: '2026-12-17',
          payers: const <String, int>{'bob': 1890},
          splits: const <String, int>{'user-1': 630, 'bob': 1260},
          effect: -630,
        ),
      ];

      expect(
        filterExpenseRows(rows, '  FADO ').map((row) => row.expense.id),
        <String>['b'],
      );
      expect(filterExpenseRows(rows, 'zzz'), isEmpty);
      expect(filterExpenseRows(rows, '   '), hasLength(3));

      final sections = groupExpenseRowsByLocalDay(
        rows,
        DateTime(2026, 12, 19, 12),
      );
      expect(sections.map((section) => section.label).toList(), <String>[
        'Today · 19 Dec',
        'Yesterday · 18 Dec',
        'Thursday · 17 Dec',
      ]);
      expect(
        sections.map((section) => section.rows.single.expense.id).toList(),
        <String>['a', 'b', 'c'],
      );
      expect(
        groupExpenseRowsByLocalDay(rows, DateTime(2026, 12, 20, 9)).first.label,
        'Yesterday · 19 Dec',
      );
    });
  });

  group('ExpensesTab', () {
    testWidgets('renders day sections, row metas, effects and pending marker', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedGroupDetailFixture(db);
      await seedPendingExpense(db, groupId: 'g-eur', expenseId: 'e-dinner');
      await pumpGroupDetailScreen(
        tester,
        db: db,
        catalog: catalog,
        groupId: 'g-eur',
        reducedMotion: true,
      );

      expect(find.byKey(const Key('expenses-tab')), findsOneWidget);
      expect(find.byKey(const Key('expenses-search')), findsOneWidget);
      expect(find.text('TODAY · 19 DEC'), findsOneWidget);
      expect(find.text('YESTERDAY · 18 DEC'), findsOneWidget);
      expect(find.text('THURSDAY · 17 DEC'), findsOneWidget);

      expect(find.text('Dinner at Time Out Market'), findsOneWidget);
      expect(find.text('Fado night tickets'), findsOneWidget);
      expect(find.text('Tram 28 tickets'), findsOneWidget);
      expect(find.text('Pastéis & coffee'), findsOneWidget);

      expect(find.text('€45.00'), findsOneWidget);
      expect(find.text('€54.00'), findsOneWidget);
      expect(find.text('€18.90'), findsOneWidget);
      expect(find.text('€30.00'), findsOneWidget);

      expect(find.text('+€30.00'), findsOneWidget);
      expect(find.text('−€18.00'), findsOneWidget);
      expect(find.text('−€6.30'), findsOneWidget);
      expect(find.text('+€15.00'), findsOneWidget);
      final positive = tester.widget<Text>(find.text('+€30.00'));
      final negative = tester.widget<Text>(find.text('−€18.00'));
      expect(positive.style!.color, TeiloColors.acid);
      expect(negative.style!.color, TeiloColors.rose);

      expect(find.text('PAID BY YOU · FOOD & DRINK'), findsNWidgets(2));
      expect(find.text('PAID BY BOB · ENTERTAINMENT'), findsOneWidget);
      expect(find.text('PAID BY BOB · TRANSPORT'), findsOneWidget);

      expect(find.text('Syncing · '), findsOneWidget);
      expect(find.byType(TeiloCategoryTile), findsNWidgets(4));
      expect(find.text('FD'), findsNWidgets(2));
      expect(find.text('EN'), findsOneWidget);
      expect(find.text('TR'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('expense-row-e-dinner')),
        findsOneWidget,
      );
    });

    testWidgets('renders Square, Not involved and Just you sublines', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedProfile(db, id: 'user-1', displayName: 'Alice');
      await seedProfile(db, id: 'bob', displayName: 'Bob');
      await seedGroup(db, id: 'g-sq', name: 'Subline Group');
      await seedMember(db, groupId: 'g-sq', userId: 'user-1', role: 'owner');
      await seedMember(db, groupId: 'g-sq', userId: 'bob');
      await seedExpense(
        db,
        id: 'e-square',
        groupId: 'g-sq',
        description: 'Square expense',
        amountMinor: 1000,
        category: 'food_drink',
        payers: const <String, int>{'user-1': 500, 'bob': 500},
        splits: const <String, int>{'user-1': 500, 'bob': 500},
      );
      await seedExpense(
        db,
        id: 'e-notinv',
        groupId: 'g-sq',
        description: 'Not involved expense',
        amountMinor: 1000,
        category: 'general',
        expenseDate: '2026-12-18',
        payers: const <String, int>{'bob': 1000},
        splits: const <String, int>{'bob': 1000},
      );
      await seedExpense(
        db,
        id: 'e-justyou',
        groupId: 'g-sq',
        description: 'Just you expense',
        amountMinor: 1000,
        category: 'general',
        expenseDate: '2026-12-17',
        payers: const <String, int>{'user-1': 1000},
        splits: const <String, int>{'user-1': 1000},
      );

      await pumpGroupDetailScreen(
        tester,
        db: db,
        catalog: catalog,
        groupId: 'g-sq',
        reducedMotion: true,
      );

      expect(find.text('SQUARE'), findsOneWidget);
      expect(find.text('NOT INVOLVED'), findsOneWidget);
      expect(find.text('JUST YOU'), findsOneWidget);
    });

    testWidgets('search filters rows live and shows no-hits line', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedGroupDetailFixture(db);
      await pumpGroupDetailScreen(
        tester,
        db: db,
        catalog: catalog,
        groupId: 'g-eur',
        reducedMotion: true,
      );

      final field = find.descendant(
        of: find.byKey(const Key('expenses-search')),
        matching: find.byType(TextField),
      );
      expect(field, findsOneWidget);

      await tester.enterText(field, 'FADO');
      await tester.pump();
      expect(find.text('Fado night tickets'), findsOneWidget);
      expect(find.text('Dinner at Time Out Market'), findsNothing);
      expect(find.text('TODAY · 19 DEC'), findsNothing);
      expect(find.text('YESTERDAY · 18 DEC'), findsOneWidget);

      await tester.enterText(field, 'zzz');
      await tester.pump();
      expect(find.text('No expenses match “zzz”'), findsOneWidget);
      expect(find.byKey(const Key('expenses-no-hits')), findsOneWidget);
      expect(find.text('Fado night tickets'), findsNothing);
      expect(find.text('YESTERDAY · 18 DEC'), findsNothing);

      await tester.enterText(field, '  dinner  ');
      await tester.pump();
      expect(find.text('Dinner at Time Out Market'), findsOneWidget);
      expect(find.text('No expenses match'), findsNothing);
    });

    testWidgets('empty group shows invite CTA and opens ShareInviteSheet', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedEmptyGroupFixture(db);
      final api = FakeApi()
        ..enqueueResult('listInvites', const InviteListResponse(invites: []))
        ..enqueueResult(
          'createInvite',
          InviteCreateResponse(
            id: 'inv-1',
            token: 'secret-invite-token',
            url: 'https://teilo.example.com/join/secret-invite-token',
            expiresAt: testGroupsClock().now().add(const Duration(days: 7)),
            maxUses: 10,
            uses: 0,
          ),
        );
      final clipboard = RecordingClipboardWriter();
      await pumpGroupDetailScreen(
        tester,
        db: db,
        catalog: catalog,
        groupId: 'g-empty',
        apiClient: api,
        clipboardWriter: clipboard,
        reducedMotion: true,
      );

      expect(find.text('NO EXPENSES YET'), findsOneWidget);
      expect(
        find.text(
          'Share an invite link so people can join, then add the first '
          'expense with the orange button.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('expenses-share-invite')), findsOneWidget);
      expect(find.byKey(const Key('expenses-search')), findsNothing);

      await tester.tap(find.byKey(const Key('expenses-share-invite')));
      await tester.pumpAndSettle();
      expect(find.byType(ShareInviteSheet), findsOneWidget);
      expect(find.text('Invite to group'), findsOneWidget);
      expect(
        find.text('https://teilo.example.com/join/secret-invite-token'),
        findsOneWidget,
      );
      expect(
        api.calls.where((call) => call.operation == 'createInvite'),
        hasLength(1),
      );

      await tester.tap(find.byKey(const Key('share-invite-copy')));
      await tester.pump();
      expect(clipboard.writes, <String>[
        'https://teilo.example.com/join/secret-invite-token',
      ]);
      expect(find.text('LINK COPIED'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.byType(ShareInviteSheet), findsNothing);
      expect(find.text('SHARE INVITE LINK'), findsOneWidget);
      expect(find.text('LINK COPIED · VALID 7 DAYS'), findsNothing);
    });

    testWidgets('left group empty state has no invite CTA or FAB', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedProfile(db, id: 'user-1', displayName: 'Alice');
      await seedProfile(db, id: 'meera', displayName: 'Meera');
      await seedGroup(db, id: 'g-left-empty', name: 'Old Trip');
      await seedMember(
        db,
        groupId: 'g-left-empty',
        userId: 'user-1',
        leftAt: DateTime.utc(2026, 11, 30),
      );
      await seedMember(db, groupId: 'g-left-empty', userId: 'meera');
      await pumpGroupDetailScreen(
        tester,
        db: db,
        catalog: catalog,
        groupId: 'g-left-empty',
        reducedMotion: true,
      );

      expect(find.text('NO EXPENSES YET'), findsOneWidget);
      expect(find.byKey(const Key('expenses-share-invite')), findsNothing);
      expect(find.byKey(const Key('group-fab')), findsNothing);
      expect(find.byKey(const Key('group-settings')), findsNothing);
      expect(find.byKey(const Key('group-readonly-lock')), findsOneWidget);
    });

    testWidgets('row tap navigates to expense detail', (tester) async {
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

      await tester.tap(find.text('Dinner at Time Out Market'));
      await tester.pumpAndSettle();
      expect(harness.path, '/groups/g-eur/expenses/e-dinner');
      expect(find.byType(ExpenseDetailPlaceholderScreen), findsOneWidget);
    });

    testWidgets('left group shows rows read-only without FAB', (tester) async {
      final db = openGroupsTestDb();
      await seedLeftGroupFixture(db);
      await pumpGroupDetailScreen(
        tester,
        db: db,
        catalog: catalog,
        groupId: 'g-left',
        reducedMotion: true,
      );
      expect(find.text('Tapas at El Born'), findsOneWidget);
      expect(find.text('−€21.00'), findsOneWidget);
      expect(find.byKey(const Key('group-fab')), findsNothing);
    });
  });
}
