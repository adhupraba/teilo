import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/api/api.dart' as api;
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/sync/notice_controller.dart';
import 'package:teilo/core/sync/outbox.dart';
import 'package:teilo/core/sync/push_engine.dart';
import 'package:teilo/core/sync/sync_controller.dart'
    show syncApiClientProvider;
import 'package:teilo/core/sync/sync_state.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/common/presentation/activity_pager.dart';
import 'package:teilo/features/common/presentation/confirm_sheet.dart';
import 'package:teilo/features/expenses/data/expense_history_repository.dart';
import 'package:teilo/features/expenses/data/expenses_repository.dart';
import 'package:teilo/features/expenses/presentation/expense_detail_screen.dart';
import 'package:teilo/features/expenses/presentation/widgets/split_breakdown.dart';
import 'package:teilo/features/groups/presentation/widgets/expense_row.dart';

import '../../app/router_test_helpers.dart';
import '../../core/sync/sync_test_helpers.dart' show FakeGroupSnapshotRefresher;
import '../../support/fake_api.dart';
import '../../support/fake_clock.dart';
import '../../support/pump.dart';
import '../groups/groups_test_helpers.dart';
import '../settle/settle_test_helpers.dart' show goldenLisbonDetail;

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _enterVisible(
  WidgetTester tester,
  Finder finder,
  String text,
) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.enterText(finder, text);
  await tester.pump();
}

Future<void> _waitUntil(bool Function() predicate) async {
  for (var attempt = 0; attempt < 400; attempt++) {
    if (predicate()) {
      return;
    }
    await Future<void>.delayed(const Duration(milliseconds: 2));
  }
  fail('Timed out waiting for provider state');
}

ActivityPager _donePager({List<api.Activity> items = const <api.Activity>[]}) {
  return ActivityPager(
    fetchPage: (_) async =>
        api.ActivityListResponse(items: items, nextBefore: null),
  );
}

Future<ProviderContainer> _pumpDetailScreen(
  WidgetTester tester, {
  required AppDatabase db,
  required CurrencyCatalog catalog,
  String groupId = 'g-eur',
  String expenseId = 'e-dinner',
  ActivityPager? pager,
  TestSyncController? syncController,
  double textScale = 1,
  bool reducedMotion = true,
  TargetPlatform platform = TargetPlatform.iOS,
  List<Override> extraOverrides = const <Override>[],
}) async {
  final clock = testGroupsClock();
  final resolvedPager = pager ?? _donePager();
  final container = ProviderContainer(
    overrides: <Override>[
      ...groupDetailOverrides(
        db: db,
        catalog: catalog,
        clock: clock,
        syncController: syncController,
      ),
      expenseHistoryPagerProvider(expenseId).overrideWithValue(resolvedPager),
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
    resolvedPager.dispose();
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
          body: ExpenseDetailScreen(groupId: groupId, expenseId: expenseId),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

Future<void> _seedExpenseWithParts(
  AppDatabase db, {
  required String id,
  String groupId = 'g-eur',
  String description = 'Dinner at Time Out Market',
  int amountMinor = 4500,
  String category = 'food_drink',
  String expenseDate = '2026-12-19',
  String splitMode = 'equal',
  String? notes,
  String createdBy = 'user-1',
  int serverVersion = 1,
  DateTime? updatedAt,
  Map<String, int> payers = const <String, int>{'user-1': 4500},
  Map<String, int> splits = const <String, int>{
    'user-1': 1500,
    'bob': 1500,
    'meera': 1500,
  },
  Map<String, int?> inputValues = const <String, int?>{},
}) {
  return db.expensesDao.upsertExpenseWithParts(
    id,
    ExpensesCompanion.insert(
      id: id,
      groupId: groupId,
      description: description,
      amountMinor: amountMinor,
      currency: 'EUR',
      category: category,
      expenseDate: expenseDate,
      notes: Value(notes),
      splitMode: splitMode,
      createdBy: createdBy,
      serverVersion: serverVersion,
      updatedAt: updatedAt ?? DateTime.utc(2026, 12, 19, 9),
      deleted: const Value(false),
    ),
    payers: <ExpensePayersCompanion>[
      for (final entry in payers.entries)
        ExpensePayersCompanion.insert(
          expenseId: id,
          userId: entry.key,
          amountMinor: entry.value,
        ),
    ],
    splits: <ExpenseSplitsCompanion>[
      for (final entry in splits.entries)
        ExpenseSplitsCompanion.insert(
          expenseId: id,
          userId: entry.key,
          amountMinor: entry.value,
          inputValue: Value(inputValues[entry.key]),
        ),
    ],
  );
}

Future<void> _seedComment(
  AppDatabase db, {
  required String id,
  required String authorId,
  required String body,
  String groupId = 'g-eur',
  String expenseId = 'e-dinner',
  int version = 1,
  DateTime? createdAt,
}) {
  final stamp = createdAt ?? DateTime.utc(2026, 12, 19, 10);
  return db.commentsDao.upsertComment(
    CommentsCompanion.insert(
      id: id,
      groupId: groupId,
      expenseId: expenseId,
      authorId: authorId,
      body: body,
      serverVersion: version,
      createdAt: stamp,
      updatedAt: stamp,
      deleted: const Value(false),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CurrencyCatalog catalog;
  setUpAll(() async {
    catalog = await CurrencyCatalog.fromAsset();
  });

  group('Expense comment repository', () {
    test(
      'creates, updates and deletes own comments with local rows, outbox and '
      'pending markers',
      () async {
        final db = openGroupsTestDb();
        await seedGroupDetailFixture(db);
        await _seedComment(
          db,
          id: 'c-synced',
          authorId: 'user-1',
          body: 'I will book it.',
          version: 2,
        );
        final sync = TestSyncController(const SyncState());
        final container = createGroupDetailContainer(
          db: db,
          catalog: catalog,
          clock: testGroupsClock(),
          syncController: sync,
        );
        addTearDown(container.dispose);
        final sub = container.listen(
          expenseCommentsProvider('e-dinner'),
          (_, _) {},
        );
        addTearDown(sub.close);
        await _waitUntil(
          () =>
              container.read(expenseCommentsProvider('e-dinner')).value != null,
        );
        final repo = container.read(expensesRepositoryProvider);

        final id = await repo.createComment(
          'e-dinner',
          '  Same table on Sunday?  ',
        );
        final created = await (db.select(
          db.comments,
        )..where((row) => row.id.equals(id))).getSingle();
        expect(created.groupId, 'g-eur');
        expect(created.expenseId, 'e-dinner');
        expect(created.authorId, 'user-1');
        expect(created.body, 'Same table on Sunday?');
        expect(created.serverVersion, 1);
        expect(created.deleted, isFalse);
        final createOutbox = await db.outboxDao.get(
          OutboxScopeKeys.comment('g-eur', id),
        );
        expect(createOutbox!.op, 'create');
        expect(createOutbox.entityType, OutboxEntityTypes.comment);
        expect(createOutbox.groupId, 'g-eur');
        expect(createOutbox.baseVersion, isNull);
        final createPayload =
            jsonDecode(createOutbox.payload!) as Map<String, dynamic>;
        expect(createPayload['id'], id);
        expect(createPayload['body'], 'Same table on Sunday?');
        await _waitUntil(() {
          final rows = container
              .read(expenseCommentsProvider('e-dinner'))
              .value;
          return rows != null &&
              rows.any((row) => row.comment.id == id && row.pending);
        });
        expect(sync.calls, contains('kick'));

        await repo.updateComment('c-synced', '  I booked it.  ', 2);
        final updated = await (db.select(
          db.comments,
        )..where((row) => row.id.equals('c-synced'))).getSingle();
        expect(updated.body, 'I booked it.');
        final updateOutbox = await db.outboxDao.get(
          OutboxScopeKeys.comment('g-eur', 'c-synced'),
        );
        expect(updateOutbox!.op, 'update');
        expect(updateOutbox.baseVersion, 2);
        final updatePayload =
            jsonDecode(updateOutbox.payload!) as Map<String, dynamic>;
        expect(updatePayload['body'], 'I booked it.');
        expect(updatePayload['base_version'], 2);

        await repo.updateComment(id, 'Updated before sync', 1);
        final mergedOutbox = await db.outboxDao.get(
          OutboxScopeKeys.comment('g-eur', id),
        );
        expect(mergedOutbox!.op, 'create');
        final mergedPayload =
            jsonDecode(mergedOutbox.payload!) as Map<String, dynamic>;
        expect(mergedPayload['id'], id);
        expect(mergedPayload['body'], 'Updated before sync');
        expect(mergedPayload.containsKey('base_version'), isFalse);

        await repo.deleteComment('c-synced', 2);
        final deleted = await (db.select(
          db.comments,
        )..where((row) => row.id.equals('c-synced'))).getSingle();
        expect(deleted.deleted, isTrue);
        final deleteOutbox = await db.outboxDao.get(
          OutboxScopeKeys.comment('g-eur', 'c-synced'),
        );
        expect(deleteOutbox!.op, 'delete');
        expect(deleteOutbox.baseVersion, 2);

        await repo.deleteComment(id, 1);
        final pendingCreate = await db.outboxDao.get(
          OutboxScopeKeys.comment('g-eur', id),
        );
        expect(pendingCreate, isNull);
        final gone = await (db.select(
          db.comments,
        )..where((row) => row.id.equals(id))).getSingleOrNull();
        expect(gone, isNull);
        expect(sync.calls.where((call) => call == 'kick').length, 4);
      },
    );

    test('rejects empty and over-long comment bodies locally', () async {
      final db = openGroupsTestDb();
      await seedGroupDetailFixture(db);
      final container = createGroupDetailContainer(
        db: db,
        catalog: catalog,
        clock: testGroupsClock(),
      );
      addTearDown(container.dispose);
      final repo = container.read(expensesRepositoryProvider);
      await expectLater(
        repo.createComment('e-dinner', '   '),
        throwsStateError,
      );
      await expectLater(
        repo.createComment('e-dinner', 'a' * 2001),
        throwsStateError,
      );
      await expectLater(repo.updateComment('missing', '', 1), throwsStateError);
      expect(await db.outboxDao.getAll(), isEmpty);
    });

    test(
      'edited comment conflict drops outbox and emits ConflictNotice',
      () async {
        final db = openGroupsTestDb();
        await seedGroupDetailFixture(db);
        await _seedComment(
          db,
          id: 'c-conflict',
          authorId: 'user-1',
          body: 'Original',
        );
        final apiClient = FakeApi();
        final clock = FakeClock(initialTime: DateTime(2026, 12, 19, 12));
        final refresher = FakeGroupSnapshotRefresher();
        final container = createGroupDetailContainer(
          db: db,
          catalog: catalog,
          clock: clock,
          apiClient: apiClient,
        );
        addTearDown(container.dispose);
        final sub = container.listen(
          expenseCommentsProvider('e-dinner'),
          (_, _) {},
        );
        addTearDown(sub.close);
        await _waitUntil(
          () =>
              container.read(expenseCommentsProvider('e-dinner')).value != null,
        );

        await container
            .read(expensesRepositoryProvider)
            .updateComment('c-conflict', 'Edited locally', 1);
        await _waitUntil(() {
          final rows = container
              .read(expenseCommentsProvider('e-dinner'))
              .value;
          return rows != null &&
              rows.any((row) => row.comment.id == 'c-conflict' && row.pending);
        });
        apiClient.enqueueError(
          'updateComment',
          const api.ConflictFailure(
            problem: api.Problem(
              type: 'https://teilo.app/problems/conflict_version',
              title: 'Conflict',
              status: 409,
              code: 'conflict_version',
              actorId: 'bob',
              currentVersion: 2,
              currentDeleted: false,
            ),
            actorId: 'bob',
            currentVersion: 2,
            currentDeleted: false,
          ),
        );
        final engine = PushEngine(
          db: db,
          api: apiClient,
          userId: 'user-1',
          clock: clock,
          refresher: refresher,
          onNotice: container.read(noticeControllerProvider.notifier).enqueue,
        );
        await engine.drain();

        expect(await db.outboxDao.getAll(), isEmpty);
        expect(refresher.calls, <String>['g-eur']);
        final notice = container.read(noticeControllerProvider).current;
        expect(notice, isA<ConflictNotice>());
        final conflict = notice! as ConflictNotice;
        expect(conflict.entityType, 'comment');
        expect(conflict.actorUserId, 'bob');
        expect(conflict.currentVersion, 2);
        expect(conflict.groupId, 'g-eur');
        expect(conflict.entityId, 'c-conflict');
      },
    );
  });

  test('expense deleted notice is scoped to a group id and dismisses', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final sub = container.listen(expenseDeletedNoticeProvider, (_, _) {});
    addTearDown(sub.close);
    final notifier = container.read(expenseDeletedNoticeProvider.notifier);
    expect(container.read(expenseDeletedNoticeProvider), isNull);
    notifier.show('g-a');
    expect(container.read(expenseDeletedNoticeProvider), 'g-a');
    notifier.dismiss();
    expect(container.read(expenseDeletedNoticeProvider), isNull);
    notifier.show('g-b');
    expect(container.read(expenseDeletedNoticeProvider), 'g-b');
  });

  group('SplitBreakdown rendering modes', () {
    GroupExpenseRowData rowFor({
      required Map<String, int> payers,
      required Map<String, int> splits,
      String splitMode = 'equal',
      Map<String, int?> inputValues = const <String, int?>{},
    }) {
      return GroupExpenseRowData(
        expense: Expense(
          id: 'e-split',
          groupId: 'g-eur',
          description: 'Dinner',
          amountMinor: 4500,
          currency: 'EUR',
          category: 'food_drink',
          expenseDate: '2026-12-19',
          splitMode: splitMode,
          createdBy: 'user-1',
          serverVersion: 1,
          updatedAt: DateTime.utc(2026, 12, 19, 9),
          deleted: false,
        ),
        payers: payers,
        splits: splits,
        payerIds: payers.keys.toList(),
        yourEffectMinor: 0,
        pending: false,
        splitInputValues: inputValues,
      );
    }

    Widget host(GroupExpenseRowData row) {
      final profiles = goldenLisbonDetail(catalog).profiles;
      return ProviderScope(
        child: Scaffold(
          backgroundColor: TeiloColors.graphite,
          body: SplitBreakdown(
            row: row,
            currency: catalog.lookup('EUR')!,
            profiles: profiles,
            currentUserId: 'user-1',
            memberIds: const <String>['user-1', 'bob', 'meera'],
          ),
        ),
      );
    }

    testWidgets('percent mode shows paid and percent extras', (tester) async {
      await pumpTeilo(
        tester,
        host(
          rowFor(
            splitMode: 'percent',
            payers: const <String, int>{'user-1': 3000, 'bob': 1500},
            splits: const <String, int>{
              'user-1': 1500,
              'bob': 2250,
              'meera': 750,
            },
            inputValues: const <String, int?>{
              'user-1': 3333,
              'bob': 5000,
              'meera': 1667,
            },
          ),
        ),
        reducedMotion: true,
      );
      expect(find.text('SPLIT BY PERCENT'), findsOneWidget);
      expect(find.text('3 PARTICIPANTS'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('split-participant-extra-user-1')),
        findsOneWidget,
      );
      expect(find.text('PAID €30.00 · 33.33%'), findsOneWidget);
      expect(find.text('PAID €15.00 · 50.00%'), findsOneWidget);
      expect(find.text('· 16.67%'), findsOneWidget);
      expect(find.text('€15.00'), findsOneWidget);
      expect(find.text('€22.50'), findsOneWidget);
      expect(find.text('€7.50'), findsOneWidget);
      expect(
        tester
            .widget<Text>(
              find.byKey(
                const ValueKey<String>('split-participant-amount-meera'),
              ),
            )
            .style!
            .fontFeatures,
        contains(const FontFeature.tabularFigures()),
      );
    });

    testWidgets('shares, exact and equal modes label extras', (tester) async {
      await pumpTeilo(
        tester,
        host(
          rowFor(
            splitMode: 'shares',
            payers: const <String, int>{'user-1': 4500},
            splits: const <String, int>{
              'user-1': 2250,
              'bob': 1125,
              'meera': 1125,
            },
            inputValues: const <String, int?>{
              'user-1': 2,
              'bob': 1,
              'meera': 1,
            },
          ),
        ),
        reducedMotion: true,
      );
      expect(find.text('SPLIT BY SHARES'), findsOneWidget);
      expect(find.text('PAID €45.00 · 2×'), findsOneWidget);
      expect(find.text('· 1×'), findsNWidgets(2));
      final total = find.byKey(const Key('split-total-amount'));
      expect(tester.widget<Text>(total).style!.color, TeiloColors.signal);

      await pumpTeilo(
        tester,
        host(
          rowFor(
            splitMode: 'exact',
            payers: const <String, int>{'user-1': 4500},
            splits: const <String, int>{'user-1': 3000, 'bob': 1500},
          ),
        ),
        reducedMotion: true,
      );
      expect(find.text('EXACT AMOUNTS'), findsOneWidget);
      expect(find.text('2 PARTICIPANTS'), findsOneWidget);
      expect(find.text('PAID €45.00'), findsOneWidget);

      await pumpTeilo(
        tester,
        host(
          rowFor(
            payers: const <String, int>{'user-1': 4500},
            splits: const <String, int>{
              'user-1': 1500,
              'bob': 1500,
              'meera': 1500,
            },
          ),
        ),
        reducedMotion: true,
      );
      expect(find.text('SPLIT EQUALLY'), findsOneWidget);
      expect(find.text('PAID €45.00 · 1×'), findsOneWidget);
      expect(find.text('· 1×'), findsNWidgets(2));
    });
  });

  group('Expense detail widget', () {
    testWidgets('renders content hero, split, note, comments and history', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedGroupDetailFixture(db);
      await _seedExpenseWithParts(
        db,
        id: 'e-dinner',
        notes: 'Booked the long table by the window.',
      );
      await _seedComment(
        db,
        id: 'c-bob',
        authorId: 'bob',
        body: 'Same table on Sunday? I can book it.',
      );
      await _seedComment(
        db,
        id: 'c-own',
        authorId: 'user-1',
        body: "I'll book it.",
        version: 2,
      );
      await _seedActivity(
        db,
        id: 'a-created',
        type: 'expense_added',
        actorId: 'user-1',
        createdAt: DateTime(2026, 12, 19, 18, 14),
      );
      await _pumpDetailScreen(tester, db: db, catalog: catalog);

      expect(find.byKey(const Key('expense-detail-screen')), findsOneWidget);
      expect(find.text('EXPENSE · LISBON WEEKEND'), findsOneWidget);
      expect(find.byKey(const Key('expense-detail-edit')), findsOneWidget);
      expect(
        find.byKey(const Key('expense-detail-readonly-lock')),
        findsNothing,
      );
      expect(find.byKey(const Key('expense-detail-hero')), findsOneWidget);
      expect(find.text('FOOD & DRINK · TODAY'), findsOneWidget);
      expect(find.text('FD'), findsOneWidget);
      expect(find.text('Dinner at Time Out Market'), findsOneWidget);
      expect(find.text('€45.00'), findsWidgets);
      expect(find.text('PAID BY YOU'), findsOneWidget);
      expect(find.text('SYNCED'), findsOneWidget);
      expect(find.byKey(const Key('expense-detail-split')), findsOneWidget);
      expect(find.text('SPLIT EQUALLY'), findsOneWidget);
      expect(find.text('3 PARTICIPANTS'), findsOneWidget);
      expect(find.byKey(const Key('expense-detail-total')), findsOneWidget);
      expect(find.text('TOTAL'), findsOneWidget);
      expect(find.byKey(const Key('expense-detail-note-card')), findsOneWidget);
      expect(find.text('NOTE'), findsOneWidget);
      expect(find.text('Booked the long table by the window.'), findsOneWidget);
      expect(find.byKey(const Key('expense-detail-comments')), findsOneWidget);
      expect(find.text('COMMENTS'), findsOneWidget);
      expect(find.text('02'), findsOneWidget);
      expect(find.text('Same table on Sunday? I can book it.'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('comment-edit-c-bob')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey<String>('comment-delete-c-bob')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey<String>('comment-edit-c-own')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('comment-delete-c-own')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('expense-detail-history')), findsOneWidget);
      expect(find.text('HISTORY'), findsOneWidget);
      expect(find.text('You added this expense'), findsOneWidget);
      expect(find.text('SAT 19 DEC · 18:14'), findsOneWidget);
      expect(find.byKey(const Key('expense-detail-delete')), findsOneWidget);
    });

    testWidgets('note card is hidden when expense has no note', (tester) async {
      final db = openGroupsTestDb();
      await seedGroupDetailFixture(db);
      await _pumpDetailScreen(tester, db: db, catalog: catalog);
      expect(find.byKey(const Key('expense-detail-note-card')), findsNothing);
    });

    testWidgets('multi-payer shares hero and participant paid labels render', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedGroupDetailFixture(db);
      await _seedExpenseWithParts(
        db,
        id: 'e-dinner',
        amountMinor: 1001,
        splitMode: 'shares',
        payers: const <String, int>{'user-1': 501, 'bob': 500},
        splits: const <String, int>{'user-1': 501, 'bob': 250, 'meera': 250},
        inputValues: const <String, int?>{'user-1': 2, 'bob': 1, 'meera': 1},
      );
      await _pumpDetailScreen(tester, db: db, catalog: catalog);
      expect(find.text('PAID BY YOU & BOB'), findsOneWidget);
      expect(find.text('SPLIT BY SHARES'), findsOneWidget);
      expect(find.text('PAID €5.01 · 2×'), findsOneWidget);
      expect(find.text('PAID €5.00 · 1×'), findsOneWidget);
      expect(find.text('· 1×'), findsOneWidget);
    });

    testWidgets(
      'comment add/edit/delete own works locally with pending marker and outbox',
      (tester) async {
        final db = openGroupsTestDb();
        await seedGroupDetailFixture(db);
        await _seedComment(
          db,
          id: 'c-own',
          authorId: 'user-1',
          body: 'I will book it.',
          version: 2,
        );
        final sync = TestSyncController(const SyncState());
        await _pumpDetailScreen(
          tester,
          db: db,
          catalog: catalog,
          syncController: sync,
        );

        final postKey = find.byKey(const Key('comment-post'));
        expect(tester.widget<TeiloKey>(postKey).enabled, isFalse);
        await _enterVisible(
          tester,
          find.byKey(const Key('comment-input')),
          'Same table on Sunday?',
        );
        expect(tester.widget<TeiloKey>(postKey).enabled, isTrue);
        await _tapVisible(tester, postKey);

        expect(find.text('Same table on Sunday?'), findsOneWidget);
        final createdRows = await db.select(db.comments).get();
        final created = createdRows.firstWhere(
          (row) => row.body == 'Same table on Sunday?',
        );
        expect(created.authorId, 'user-1');
        expect(
          find.byKey(ValueKey<String>('comment-pending-${created.id}')),
          findsOneWidget,
        );
        final createOutbox = await db.outboxDao.get(
          OutboxScopeKeys.comment('g-eur', created.id),
        );
        expect(createOutbox!.op, 'create');
        expect(find.text('SYNCING'), findsOneWidget);
        expect(sync.calls, contains('kick'));

        await _tapVisible(
          tester,
          find.byKey(ValueKey<String>('comment-edit-${created.id}')),
        );
        await _enterVisible(
          tester,
          find.byKey(const Key('comment-edit-input')),
          'Same table on Sunday — booked.',
        );
        await _tapVisible(tester, find.byKey(const Key('comment-edit-save')));
        expect(find.text('Same table on Sunday — booked.'), findsOneWidget);
        final edited = await (db.select(
          db.comments,
        )..where((row) => row.id.equals(created.id))).getSingle();
        expect(edited.body, 'Same table on Sunday — booked.');
        final mergedOutbox = await db.outboxDao.get(
          OutboxScopeKeys.comment('g-eur', created.id),
        );
        expect(mergedOutbox!.op, 'create');
        expect(
          (jsonDecode(mergedOutbox.payload!) as Map<String, dynamic>)['body'],
          'Same table on Sunday — booked.',
        );

        await _tapVisible(
          tester,
          find.byKey(ValueKey<String>('comment-delete-${created.id}')),
        );
        expect(find.text('Same table on Sunday — booked.'), findsNothing);
        expect(
          await (db.select(
            db.comments,
          )..where((row) => row.id.equals(created.id))).getSingleOrNull(),
          isNull,
        );
        expect(
          await db.outboxDao.get(OutboxScopeKeys.comment('g-eur', created.id)),
          isNull,
        );

        await _tapVisible(
          tester,
          find.byKey(const ValueKey<String>('comment-delete-c-own')),
        );
        expect(find.text('I will book it.'), findsNothing);
        final rawOwn = await (db.select(
          db.comments,
        )..where((row) => row.id.equals('c-own'))).getSingle();
        expect(rawOwn.deleted, isTrue);
        final ownDelete = await db.outboxDao.get(
          OutboxScopeKeys.comment('g-eur', 'c-own'),
        );
        expect(ownDelete!.op, 'delete');
        expect(ownDelete.baseVersion, 2);
      },
    );

    testWidgets('edit own existing comment is version-gated and cancellable', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedGroupDetailFixture(db);
      await _seedComment(
        db,
        id: 'c-own',
        authorId: 'user-1',
        body: 'I will book it.',
        version: 3,
      );
      await _pumpDetailScreen(tester, db: db, catalog: catalog);
      await _tapVisible(
        tester,
        find.byKey(const ValueKey<String>('comment-edit-c-own')),
      );
      expect(find.byKey(const Key('comment-edit-input')), findsOneWidget);
      await _enterVisible(
        tester,
        find.byKey(const Key('comment-edit-input')),
        'Changed my mind',
      );
      await _tapVisible(tester, find.byKey(const Key('comment-edit-cancel')));
      expect(find.text('I will book it.'), findsOneWidget);
      expect(find.text('Changed my mind'), findsNothing);

      await _tapVisible(
        tester,
        find.byKey(const ValueKey<String>('comment-edit-c-own')),
      );
      await _enterVisible(
        tester,
        find.byKey(const Key('comment-edit-input')),
        'I booked it.',
      );
      await _tapVisible(tester, find.byKey(const Key('comment-edit-save')));
      expect(find.text('I booked it.'), findsOneWidget);
      final outbox = await db.outboxDao.get(
        OutboxScopeKeys.comment('g-eur', 'c-own'),
      );
      expect(outbox!.op, 'update');
      expect(outbox.baseVersion, 3);
      expect(
        (jsonDecode(outbox.payload!) as Map<String, dynamic>)['base_version'],
        3,
      );
    });

    testWidgets('pending expense shows Saved · syncing and edit syncing', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedGroupDetailFixture(db);
      await seedPendingExpense(db, groupId: 'g-eur', expenseId: 'e-dinner');
      await _pumpDetailScreen(tester, db: db, catalog: catalog);
      expect(find.text('SAVED · SYNCING'), findsOneWidget);
      expect(
        find.text('You added this expense · edit syncing'),
        findsOneWidget,
      );
    });

    testWidgets('comment insert and delete animate when motion is on', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedGroupDetailFixture(db);
      await _seedComment(
        db,
        id: 'c-own',
        authorId: 'user-1',
        body: 'I will book it.',
      );
      await _pumpDetailScreen(
        tester,
        db: db,
        catalog: catalog,
        reducedMotion: false,
      );

      await _enterVisible(
        tester,
        find.byKey(const Key('comment-input')),
        'New comment while moving',
      );
      await tester.ensureVisible(find.byKey(const Key('comment-post')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('comment-post')));
      await tester.pump();
      await tester.pumpAndSettle();
      expect(find.text('New comment while moving'), findsOneWidget);

      final deleteButton = find.byKey(
        const ValueKey<String>('comment-delete-c-own'),
      );
      await tester.ensureVisible(deleteButton);
      await tester.pumpAndSettle();
      await tester.tap(deleteButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      expect(
        find.byKey(const ValueKey<String>('comment-row-c-own')),
        findsOneWidget,
      );
      expect(
        find.ancestor(
          of: find.byKey(const ValueKey<String>('comment-row-c-own')),
          matching: find.byType(SizeTransition),
        ),
        findsWidgets,
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey<String>('comment-row-c-own')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders note, comments and edit at 200% text scale', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedGroupDetailFixture(db);
      await _seedExpenseWithParts(
        db,
        id: 'e-dinner',
        notes: 'Booked the long table by the window.',
      );
      await _seedComment(
        db,
        id: 'c-bob',
        authorId: 'bob',
        body: 'Same table on Sunday? I can book it.',
      );
      await _seedComment(
        db,
        id: 'c-own',
        authorId: 'user-1',
        body: 'I will book it.',
      );
      await _pumpDetailScreen(tester, db: db, catalog: catalog, textScale: 2);
      expect(find.byKey(const Key('expense-detail-screen')), findsOneWidget);
      expect(find.byKey(const Key('expense-detail-note')), findsOneWidget);
      expect(find.text('I will book it.'), findsOneWidget);
      await _tapVisible(
        tester,
        find.byKey(const ValueKey<String>('comment-edit-c-own')),
      );
      expect(find.byKey(const Key('comment-edit-input')), findsOneWidget);
      expect(find.byKey(const Key('comment-edit-save')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _tapVisible(tester, find.byKey(const Key('comment-edit-cancel')));
      expect(find.text('I will book it.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('left read-only note renders at 200% text scale', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedLeftGroupFixture(db);
      await _pumpDetailScreen(
        tester,
        db: db,
        catalog: catalog,
        groupId: 'g-left',
        expenseId: 'e-tapas',
        textScale: 2,
      );
      expect(find.byKey(const Key('expense-detail-screen')), findsOneWidget);
      expect(find.byKey(const Key('comments-readonly-note')), findsOneWidget);
      expect(
        find.text('Comments are read-only after leaving the group.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('read-only transition clears an open comment edit field', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedGroupDetailFixture(db);
      await _seedComment(
        db,
        id: 'c-own',
        authorId: 'user-1',
        body: 'I will book it.',
      );
      await _pumpDetailScreen(tester, db: db, catalog: catalog);
      await _tapVisible(
        tester,
        find.byKey(const ValueKey<String>('comment-edit-c-own')),
      );
      expect(find.byKey(const Key('comment-edit-input')), findsOneWidget);

      await db.groupMembersDao.markLeft(
        'g-eur',
        'user-1',
        leftAt: DateTime.utc(2026, 12, 19, 12),
        updatedAt: DateTime.utc(2026, 12, 19, 12),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('comment-edit-input')), findsNothing);
      expect(find.byKey(const Key('comment-edit-save')), findsNothing);
      expect(find.byKey(const Key('comment-input')), findsNothing);
      expect(find.byKey(const Key('comments-readonly-note')), findsOneWidget);
      expect(
        find.byKey(const Key('expense-detail-readonly-lock')),
        findsOneWidget,
      );
      expect(find.text('I will book it.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Expense detail routes and states', () {
    testWidgets('left group is read-only and hides edit, delete and input', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedLeftGroupFixture(db);
      final pager = _donePager();
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedIn('user-1'),
        bootState: const BootState.readyAuthenticated(testAuthUser),
        database: db,
        reducedMotion: true,
        extraOverrides: <Override>[
          expenseHistoryPagerProvider('e-tapas').overrideWithValue(pager),
        ],
      );
      addTearDown(pager.dispose);
      harness.router.go('/groups/g-left/expenses/e-tapas');
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('expense-detail-edit')), findsNothing);
      expect(
        find.byKey(const Key('expense-detail-readonly-lock')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('expense-detail-delete')), findsNothing);
      expect(find.byKey(const Key('comment-input')), findsNothing);
      expect(find.byKey(const Key('comment-post')), findsNothing);
      expect(find.byKey(const Key('comments-readonly-note')), findsOneWidget);
      expect(
        find.text('Comments are read-only after leaving the group.'),
        findsOneWidget,
      );
      expect(find.text('READ-ONLY'), findsOneWidget);
      expect(find.text('Tapas at El Born'), findsOneWidget);
      expect(find.byKey(const Key('expense-history-pager')), findsNothing);
    });

    testWidgets(
      'left group renders cached history without activity requests or retry',
      (tester) async {
        final db = openGroupsTestDb();
        await seedLeftGroupFixture(db);
        await _seedActivity(
          db,
          id: 'a-left-edit',
          groupId: 'g-left',
          expenseId: 'e-tapas',
          type: 'expense_updated',
          actorId: 'meera',
        );
        final apiClient = FakeApi();
        final harness = await pumpTeiloRouter(
          tester,
          authState: const AuthState.signedIn('user-1'),
          bootState: const BootState.readyAuthenticated(testAuthUser),
          database: db,
          reducedMotion: true,
          extraOverrides: <Override>[
            syncApiClientProvider.overrideWithValue(apiClient),
          ],
        );
        harness.router.go('/groups/g-left/expenses/e-tapas');
        await tester.pumpAndSettle();

        expect(
          apiClient.calls.where((call) => call.operation == 'activity'),
          isEmpty,
        );
        expect(find.text('Meera edited this expense'), findsOneWidget);
        expect(find.byKey(const Key('expense-history-pager')), findsNothing);
        expect(find.byKey(const Key('activity-pager-loading')), findsNothing);
        expect(find.byKey(const Key('activity-pager-error')), findsNothing);
        expect(find.byKey(const Key('activity-pager-retry')), findsNothing);
        expect(find.byKey(const Key('expense-detail-delete')), findsNothing);
      },
    );

    testWidgets(
      'delete confirm soft-deletes locally, returns to Expenses with notice',
      (tester) async {
        final db = openGroupsTestDb();
        await seedGroupDetailFixture(db);
        final pager = _donePager();
        final harness = await pumpTeiloRouter(
          tester,
          authState: const AuthState.signedIn('user-1'),
          bootState: const BootState.readyAuthenticated(testAuthUser),
          database: db,
          reducedMotion: true,
          extraOverrides: <Override>[
            expenseHistoryPagerProvider('e-dinner').overrideWithValue(pager),
          ],
        );
        addTearDown(pager.dispose);
        harness.router.go('/groups/g-eur/expenses/e-dinner');
        await tester.pumpAndSettle();
        expect(find.text('Dinner at Time Out Market'), findsOneWidget);

        await tester.ensureVisible(
          find.byKey(const Key('expense-detail-delete')),
        );
        await tester.tap(find.byKey(const Key('expense-detail-delete')));
        await tester.pumpAndSettle();
        expect(find.byType(ConfirmSheet), findsOneWidget);
        final sheet = tester.widget<ConfirmSheet>(find.byType(ConfirmSheet));
        expect(sheet.kind, ConfirmKind.deleteExpense);
        expect(find.text('Delete this expense?'), findsOneWidget);
        expect(
          find.text(
            'The expense disappears from lists and balances for everyone. '
            'Its history entry stays as deleted.',
          ),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const Key('confirm-cta')));
        await tester.pumpAndSettle();

        expect(harness.path, '/groups/g-eur');
        expect(find.byKey(const Key('group-tab-expenses')), findsOneWidget);
        expect(find.text('Dinner at Time Out Market'), findsNothing);
        final raw = await (db.select(
          db.expenses,
        )..where((row) => row.id.equals('e-dinner'))).getSingle();
        expect(raw.deleted, isTrue);
        final outbox = await db.outboxDao.get(
          OutboxScopeKeys.expense('g-eur', 'e-dinner'),
        );
        expect(outbox!.op, 'delete');
        expect(outbox.baseVersion, 1);
        expect(find.byKey(const Key('expense-deleted-notice')), findsOneWidget);
        expect(find.text('Expense deleted.'), findsOneWidget);
      },
    );

    testWidgets('cancel delete keeps expense and stays on detail', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedGroupDetailFixture(db);
      final pager = _donePager();
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedIn('user-1'),
        bootState: const BootState.readyAuthenticated(testAuthUser),
        database: db,
        reducedMotion: true,
        extraOverrides: <Override>[
          expenseHistoryPagerProvider('e-dinner').overrideWithValue(pager),
        ],
      );
      addTearDown(pager.dispose);
      harness.router.go('/groups/g-eur/expenses/e-dinner');
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('expense-detail-delete')),
      );
      await tester.tap(find.byKey(const Key('expense-detail-delete')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm-cancel')));
      await tester.pumpAndSettle();
      expect(harness.path, '/groups/g-eur/expenses/e-dinner');
      expect(find.byType(ConfirmSheet), findsNothing);
      final raw = (await db.expensesDao.getExpense('e-dinner'))!;
      expect(raw.deleted, isFalse);
      expect(await db.outboxDao.getAll(), isEmpty);
    });

    testWidgets('missing expense shows fallback with working Back key', (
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
      harness.router.go('/groups/g-eur/expenses/e-missing');
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('expense-not-found')), findsOneWidget);
      expect(find.text('Expense not found in this group'), findsOneWidget);
      expect(find.text('EXPENSE · LISBON WEEKEND'), findsOneWidget);
      await tester.tap(find.byKey(const Key('expense-not-found-back')));
      await tester.pumpAndSettle();
      expect(harness.path, '/groups/g-eur');
      expect(find.byKey(const Key('group-tab-expenses')), findsOneWidget);
    });

    testWidgets('edit key pushes the prefilled edit route', (tester) async {
      final db = openGroupsTestDb();
      await seedGroupDetailFixture(db);
      final pager = _donePager();
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedIn('user-1'),
        bootState: const BootState.readyAuthenticated(testAuthUser),
        database: db,
        reducedMotion: true,
        extraOverrides: <Override>[
          expenseHistoryPagerProvider('e-dinner').overrideWithValue(pager),
        ],
      );
      addTearDown(pager.dispose);
      harness.router.go('/groups/g-eur/expenses/e-dinner');
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.byKey(const Key('expense-detail-edit')));
      expect(harness.path, '/groups/g-eur/expenses/e-dinner/edit');
      expect(find.byKey(const Key('add-expense-sheet')), findsOneWidget);
      expect(find.text('Edit expense'), findsOneWidget);
    });

    testWidgets('Hero amount is shared with the expense row and tabular', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedGroupDetailFixture(db);
      final profiles = goldenLisbonDetail(catalog).profiles;
      final row = GroupExpenseRowData(
        expense: Expense(
          id: 'e-dinner',
          groupId: 'g-eur',
          description: 'Dinner at Time Out Market',
          amountMinor: 4500,
          currency: 'EUR',
          category: 'food_drink',
          expenseDate: '2026-12-19',
          splitMode: 'equal',
          createdBy: 'user-1',
          serverVersion: 1,
          updatedAt: DateTime.utc(2026, 12, 19, 9),
          deleted: false,
        ),
        payers: const <String, int>{'user-1': 4500},
        splits: const <String, int>{'user-1': 1500, 'bob': 1500, 'meera': 1500},
        payerIds: const <String>['user-1'],
        yourEffectMinor: 3000,
        pending: false,
      );

      await pumpTeilo(
        tester,
        Scaffold(
          backgroundColor: TeiloColors.graphite,
          body: ExpenseRow(
            row: row,
            currency: catalog.lookup('EUR')!,
            profiles: profiles,
            currentUserId: 'user-1',
            onTap: () {},
          ),
        ),
        reducedMotion: true,
      );
      final rowHero = tester.widget<Hero>(
        find.descendant(
          of: find.byType(ExpenseRow),
          matching: find.byType(Hero),
        ),
      );
      expect(rowHero.tag, expenseAmountHeroTag('e-dinner'));
      expect(rowHero.flightShuttleBuilder, isNotNull);
      final rowAmount = find.descendant(
        of: find.byType(ExpenseRow),
        matching: find.text('€45.00'),
      );
      expect(
        tester.widget<Text>(rowAmount).style!.fontFeatures,
        contains(const FontFeature.tabularFigures()),
      );

      await _pumpDetailScreen(tester, db: db, catalog: catalog);
      final detailHero = tester.widget<Hero>(
        find.descendant(
          of: find.byKey(const Key('expense-detail-hero')),
          matching: find.byType(Hero),
        ),
      );
      expect(detailHero.tag, expenseAmountHeroTag('e-dinner'));
      expect(detailHero.flightShuttleBuilder, isNotNull);
      final amountText = tester.widget<Text>(
        find.byKey(const Key('expense-detail-amount')),
      );
      expect(
        amountText.style!.fontFeatures,
        contains(const FontFeature.tabularFigures()),
      );
    });

    testWidgets('Hero transition between row and detail completes on push', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedGroupDetailFixture(db);
      final pager = _donePager();
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedIn('user-1'),
        bootState: const BootState.readyAuthenticated(testAuthUser),
        database: db,
        extraOverrides: <Override>[
          expenseHistoryPagerProvider('e-dinner').overrideWithValue(pager),
        ],
      );
      addTearDown(pager.dispose);
      harness.router.go('/groups/g-eur');
      await tester.pumpAndSettle();
      expect(find.text('Dinner at Time Out Market'), findsOneWidget);

      await tester.tap(find.text('Dinner at Time Out Market'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();
      expect(harness.path, '/groups/g-eur/expenses/e-dinner');
      expect(find.byKey(const Key('expense-detail-screen')), findsOneWidget);
    });
  });
}

Future<void> _seedActivity(
  AppDatabase db, {
  required String id,
  required String type,
  required String actorId,
  String groupId = 'g-eur',
  String expenseId = 'e-dinner',
  String payload = '{}',
  DateTime? createdAt,
}) {
  return db.activitiesDao.upsertActivity(
    ActivitiesCompanion.insert(
      id: id,
      groupId: groupId,
      type: type,
      actorId: actorId,
      expenseId: Value(expenseId),
      settlementId: const Value(null),
      commentId: const Value(null),
      payload: payload,
      createdAt: createdAt ?? DateTime.utc(2026, 12, 19, 10),
    ),
  );
}
