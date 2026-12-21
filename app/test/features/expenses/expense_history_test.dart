import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/api/api.dart' as api;
import 'package:teilo/core/api/api.dart' show NetworkFailure;
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/sync/sync_controller.dart';
import 'package:teilo/core/sync/sync_state.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/common/presentation/activity_pager.dart';
import 'package:teilo/features/expenses/data/expense_history_repository.dart';
import 'package:teilo/features/expenses/data/expenses_repository.dart';
import 'package:teilo/features/expenses/presentation/expense_detail_screen.dart';
import 'package:teilo/features/groups/data/group_detail_repository.dart';
import 'package:teilo/features/groups/data/groups_repository.dart';

import '../../support/fake_api.dart';
import '../../support/golden.dart';
import '../../support/pump.dart';
import '../groups/groups_test_helpers.dart';
import '../settle/settle_test_helpers.dart' show goldenLisbonDetail;

api.Activity _apiActivity(
  String id, {
  String type = 'expense_updated',
  String groupId = 'g-eur',
  String expenseId = 'e-dinner',
  String actorId = 'bob',
  Map<String, dynamic> payload = const <String, dynamic>{},
  DateTime? createdAt,
}) {
  return api.Activity(
    id: id,
    groupId: groupId,
    type: type,
    actorId: actorId,
    expenseId: expenseId,
    settlementId: null,
    commentId: null,
    payload: payload,
    createdAt: createdAt ?? DateTime(2026, 12, 19, 10),
  );
}

class _ScriptedActivityApi extends FakeApi {
  final List<({String? expenseId, String? before, int? limit})> requests =
      <({String? expenseId, String? before, int? limit})>[];
  Future<api.ActivityListResponse> Function({
    String? expenseId,
    String? before,
    int? limit,
  })?
  handler;

  @override
  Future<api.ActivityListResponse> activity({
    String? groupId,
    String? expenseId,
    String? before,
    int? limit,
  }) async {
    requests.add((expenseId: expenseId, before: before, limit: limit));
    final current = handler;
    if (current != null) {
      return await current(expenseId: expenseId, before: before, limit: limit);
    }
    return const api.ActivityListResponse(
      items: <api.Activity>[],
      nextBefore: null,
    );
  }
}

Future<void> _seedLocalActivity(
  AppDatabase db, {
  String id = 'a-local',
  String groupId = 'g-eur',
  String expenseId = 'e-dinner',
  String type = 'expense_updated',
  String actorId = 'bob',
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
      createdAt: createdAt ?? DateTime(2026, 12, 19, 12),
    ),
  );
}

Future<void> _scrollToHistoryEnd(WidgetTester tester) async {
  final scrollable = tester.state<ScrollableState>(
    find.byType(Scrollable).first,
  );
  scrollable.position.jumpTo(scrollable.position.maxScrollExtent);
  await tester.pump();
  await tester.pump();
  await tester.pumpAndSettle();
}

Future<ProviderContainer> _pumpHistoryScreen(
  WidgetTester tester, {
  required AppDatabase db,
  required CurrencyCatalog catalog,
  String groupId = 'g-eur',
  String expenseId = 'e-dinner',
  api.ApiClient? apiClient,
  ActivityPager? pager,
  double textScale = 1,
  bool reducedMotion = true,
  TargetPlatform platform = TargetPlatform.iOS,
}) async {
  final clock = testGroupsClock();
  final container = ProviderContainer(
    overrides: <Override>[
      ...groupDetailOverrides(
        db: db,
        catalog: catalog,
        clock: clock,
        apiClient: apiClient,
      ),
      if (pager != null)
        expenseHistoryPagerProvider(expenseId).overrideWithValue(pager),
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
          body: ExpenseDetailScreen(groupId: groupId, expenseId: expenseId),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CurrencyCatalog catalog;
  setUpAll(() async {
    catalog = await CurrencyCatalog.fromAsset();
  });

  group('ActivityPager shared contract', () {
    test('loads one page at a time, passes the cursor, caches items and stops '
        'when next_before is null', () async {
      final requests = <String?>[];
      final cached = <String>[];
      final pager = ActivityPager(
        fetchPage: (before) async {
          requests.add(before);
          if (before == null) {
            return api.ActivityListResponse(
              items: <api.Activity>[_apiActivity('a3'), _apiActivity('a2')],
              nextBefore: 'a2',
            );
          }
          return api.ActivityListResponse(
            items: <api.Activity>[_apiActivity('a1')],
            nextBefore: null,
          );
        },
        cache: (items) async {
          cached.addAll(items.map((item) => item.id));
        },
      );
      addTearDown(pager.dispose);
      expect(pager.hasMore, isTrue);
      expect(pager.isLoading, isFalse);
      expect(pager.hasError, isFalse);

      await Future.wait(<Future<void>>[pager.loadMore(), pager.loadMore()]);
      expect(requests, <String?>[null]);
      expect(cached, <String>['a3', 'a2']);
      expect(pager.hasMore, isTrue);
      expect(pager.nextBefore, 'a2');
      expect(pager.pagesLoaded, 1);
      expect(pager.isLoading, isFalse);

      await pager.loadMore();
      expect(requests, <String?>[null, 'a2']);
      expect(cached, <String>['a3', 'a2', 'a1']);
      expect(pager.hasMore, isFalse);
      expect(pager.nextBefore, isNull);
      expect(pager.pagesLoaded, 2);

      await pager.loadMore();
      expect(requests, hasLength(2));
    });

    test('exposes loading, error and retry states without throwing', () async {
      final first = Completer<api.ActivityListResponse>();
      var call = 0;
      final pager = ActivityPager(
        fetchPage: (before) async {
          call++;
          if (call == 1) {
            return await first.future;
          }
          return api.ActivityListResponse(
            items: <api.Activity>[_apiActivity('a1')],
            nextBefore: null,
          );
        },
      );
      addTearDown(pager.dispose);
      final pending = pager.loadMore();
      expect(pager.isLoading, isTrue);
      expect(pager.hasMore, isTrue);
      expect(pager.hasError, isFalse);
      first.completeError(const NetworkFailure());
      await pending;
      expect(pager.isLoading, isFalse);
      expect(pager.hasError, isTrue);
      expect(pager.hasMore, isTrue);

      await pager.loadMore();
      expect(pager.hasError, isFalse);
      expect(pager.isLoading, isFalse);
      expect(pager.hasMore, isFalse);
      expect(pager.pagesLoaded, 1);
    });

    test(
      'reset ignores an in-flight page and restores initial state',
      () async {
        final gate = Completer<api.ActivityListResponse>();
        final pager = ActivityPager(fetchPage: (before) => gate.future);
        addTearDown(pager.dispose);
        final pending = pager.loadMore();
        pager.reset();
        expect(pager.isLoading, isFalse);
        expect(pager.hasMore, isTrue);
        expect(pager.nextBefore, isNull);
        expect(pager.pagesLoaded, 0);
        gate.complete(
          api.ActivityListResponse(
            items: <api.Activity>[_apiActivity('a1')],
            nextBefore: 'a1',
          ),
        );
        await pending;
        expect(pager.hasMore, isTrue);
        expect(pager.pagesLoaded, 0);
        expect(pager.nextBefore, isNull);
      },
    );
  });

  group('ExpenseHistoryRepository', () {
    test(
      'fetches by expense id and before cursor, then caches Activity rows in '
      'Drift',
      () async {
        final db = openGroupsTestDb();
        await seedGroupDetailFixture(db);
        final apiClient = _ScriptedActivityApi()
          ..handler = ({expenseId, before, limit}) async {
            return api.ActivityListResponse(
              items: <api.Activity>[
                _apiActivity(
                  '0190f5e0-7a3b-7c4d-8e5f-000000000001',
                  type: 'comment_added',
                  payload: const <String, dynamic>{
                    'expense_id': 'e-dinner',
                    'body': 'Same table on Sunday?',
                  },
                  createdAt: DateTime.utc(2026, 12, 19, 8),
                ),
              ],
              nextBefore: null,
            );
          };
        final repository = ExpenseHistoryRepository(db: db, api: apiClient);
        final pager = repository.createPager('e-dinner', limit: 25);
        addTearDown(pager.dispose);

        await pager.loadMore();
        expect(apiClient.requests, hasLength(1));
        expect(apiClient.requests.single.expenseId, 'e-dinner');
        expect(apiClient.requests.single.before, isNull);
        expect(apiClient.requests.single.limit, 25);

        final cached = await db.select(db.activities).get();
        expect(cached, hasLength(1));
        final row = cached.single;
        expect(row.id, '0190f5e0-7a3b-7c4d-8e5f-000000000001');
        expect(row.groupId, 'g-eur');
        expect(row.expenseId, 'e-dinner');
        expect(row.type, 'comment_added');
        expect(row.actorId, 'bob');
        expect(row.createdAt.toUtc(), DateTime.utc(2026, 12, 19, 8));
        expect(jsonDecode(row.payload), <String, dynamic>{
          'expense_id': 'e-dinner',
          'body': 'Same table on Sunday?',
        });

        final watched = await repository
            .watchExpenseActivities('e-dinner')
            .first;
        expect(watched.map((item) => item.id), <String>[
          '0190f5e0-7a3b-7c4d-8e5f-000000000001',
        ]);

        // A second fetch with cursor forwards `before` and upserts without
        // duplicating cached rows.
        apiClient.handler = ({expenseId, before, limit}) async {
          return api.ActivityListResponse(
            items: <api.Activity>[
              _apiActivity(
                '0190f5e0-7a3b-7c4d-8e5f-000000000000',
                type: 'expense_added',
                createdAt: DateTime.utc(2026, 12, 19, 7),
              ),
            ],
            nextBefore: null,
          );
        };
        await repository.loadOlder(
          expenseId: 'e-dinner',
          before: '0190f5e0-7a3b-7c4d-8e5f-000000000001',
        );
        await repository.cacheActivities(
          await repository
              .loadOlder(expenseId: 'e-dinner')
              .then((response) => response.items),
        );
        expect(apiClient.requests.last.before, isNull);
        final all = await db.select(db.activities).get();
        expect(all.map((item) => item.id).toSet(), hasLength(2));
      },
    );

    test('uses NetworkFailure when no API client is attached', () async {
      final db = openGroupsTestDb();
      await seedGroupDetailFixture(db);
      final repository = ExpenseHistoryRepository(db: db, api: null);
      await expectLater(
        repository.loadOlder(expenseId: 'e-dinner'),
        throwsA(isA<NetworkFailure>()),
      );
    });
  });

  group('Expense history widget', () {
    testWidgets(
      'shows local rows and auto-loads older history into the cache',
      (tester) async {
        final db = openGroupsTestDb();
        await seedGroupDetailFixture(db);
        await _seedLocalActivity(db, createdAt: DateTime.utc(2026, 12, 19, 12));
        final apiClient = _ScriptedActivityApi()
          ..handler = ({expenseId, before, limit}) async {
            return api.ActivityListResponse(
              items: <api.Activity>[
                _apiActivity(
                  'a-older',
                  type: 'comment_added',
                  payload: const <String, dynamic>{
                    'expense_id': 'e-dinner',
                    'body': 'Same table on Sunday?',
                  },
                  createdAt: DateTime.utc(2026, 12, 18, 20),
                ),
              ],
              nextBefore: null,
            );
          };
        await _pumpHistoryScreen(
          tester,
          db: db,
          catalog: catalog,
          apiClient: apiClient,
        );

        expect(find.text('Bob edited this expense'), findsOneWidget);
        expect(apiClient.requests, isEmpty);
        expect(
          find.text('Bob commented: “Same table on Sunday?”'),
          findsNothing,
        );

        await _scrollToHistoryEnd(tester);
        expect(
          find.text('Bob commented: “Same table on Sunday?”'),
          findsOneWidget,
        );
        expect(apiClient.requests, hasLength(1));
        expect(apiClient.requests.single.expenseId, 'e-dinner');
        expect(apiClient.requests.single.before, isNull);
        final cached = await db.select(db.activities).get();
        expect(cached.any((row) => row.id == 'a-older'), isTrue);
        expect(find.byKey(const Key('activity-pager-loading')), findsNothing);
        expect(find.byKey(const Key('activity-pager-error')), findsNothing);
      },
    );

    testWidgets('history shows loading footer while older page is in flight', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedGroupDetailFixture(db);
      await _seedLocalActivity(db);
      final gate = Completer<api.ActivityListResponse>();
      final apiClient = _ScriptedActivityApi()
        ..handler = ({expenseId, before, limit}) => gate.future;
      await _pumpHistoryScreen(
        tester,
        db: db,
        catalog: catalog,
        apiClient: apiClient,
      );
      expect(find.text('Bob edited this expense'), findsOneWidget);
      expect(find.byKey(const Key('activity-pager-loading')), findsNothing);
      expect(apiClient.requests, isEmpty);

      await _scrollToHistoryEnd(tester);
      expect(find.byKey(const Key('activity-pager-loading')), findsOneWidget);
      expect(find.text('Loading older activity…'), findsOneWidget);
      expect(apiClient.requests, hasLength(1));

      gate.complete(
        api.ActivityListResponse(
          items: <api.Activity>[
            _apiActivity(
              'a-older',
              type: 'expense_deleted',
              createdAt: DateTime.utc(2026, 12, 18, 10),
            ),
          ],
          nextBefore: null,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('activity-pager-loading')), findsNothing);
      expect(find.text('Bob deleted this expense'), findsOneWidget);
    });

    testWidgets(
      'history error footer retries manually, caches rows and does not loop',
      (tester) async {
        final db = openGroupsTestDb();
        await seedGroupDetailFixture(db);
        await _seedLocalActivity(db);
        final apiClient = _ScriptedActivityApi()
          ..handler = ({expenseId, before, limit}) async {
            throw const NetworkFailure();
          };
        await _pumpHistoryScreen(
          tester,
          db: db,
          catalog: catalog,
          apiClient: apiClient,
        );
        expect(find.byKey(const Key('activity-pager-error')), findsNothing);
        expect(apiClient.requests, isEmpty);

        await _scrollToHistoryEnd(tester);
        expect(find.byKey(const Key('activity-pager-error')), findsOneWidget);
        expect(find.text("Couldn't load older activity."), findsOneWidget);
        expect(find.byKey(const Key('activity-pager-retry')), findsOneWidget);
        expect(apiClient.requests, hasLength(1));

        apiClient.handler = ({expenseId, before, limit}) async {
          return api.ActivityListResponse(
            items: <api.Activity>[
              _apiActivity(
                'a-older',
                type: 'expense_deleted',
                createdAt: DateTime.utc(2026, 12, 18, 10),
              ),
            ],
            nextBefore: null,
          );
        };
        await tester.ensureVisible(
          find.byKey(const Key('activity-pager-retry')),
        );
        await tester.pump();
        await tester.tap(find.byKey(const Key('activity-pager-retry')));
        await tester.pumpAndSettle();
        expect(apiClient.requests, hasLength(2));
        expect(apiClient.requests.last.before, isNull);
        expect(find.byKey(const Key('activity-pager-error')), findsNothing);
        expect(find.text('Bob deleted this expense'), findsOneWidget);
        final cached = await db.select(db.activities).get();
        expect(cached.any((row) => row.id == 'a-older'), isTrue);
      },
    );

    testWidgets(
      'pending edit shows created line syncing and timeline event copy',
      (tester) async {
        final db = openGroupsTestDb();
        await seedGroupDetailFixture(db);
        await seedPendingExpense(db, groupId: 'g-eur', expenseId: 'e-dinner');
        await _seedLocalActivity(
          db,
          id: 'a-created',
          type: 'expense_added',
          actorId: 'user-1',
          createdAt: DateTime(2026, 12, 19, 18, 14),
        );
        await _seedLocalActivity(
          db,
          id: 'a-edit',
          createdAt: DateTime(2026, 12, 19, 19),
        );
        await _seedLocalActivity(
          db,
          id: 'a-comment',
          type: 'comment_added',
          payload: jsonEncode(const <String, dynamic>{
            'expense_id': 'e-dinner',
            'body': 'Same table on Sunday?',
          }),
          createdAt: DateTime(2026, 12, 19, 20),
        );
        await _pumpHistoryScreen(tester, db: db, catalog: catalog);

        expect(
          find.text('You added this expense · edit syncing'),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('expense-history-created-time')),
          findsOneWidget,
        );
        expect(find.text('SAT 19 DEC · 18:14'), findsOneWidget);
        expect(find.text('Bob edited this expense'), findsOneWidget);
        expect(
          find.text('Bob commented: “Same table on Sunday?”'),
          findsOneWidget,
        );
        // expense_added is represented by the created line, not duplicated.
        expect(find.text('You added this expense'), findsNothing);
      },
    );

    testWidgets('created line uses expense creator name for other members', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedProfile(db, id: 'user-1', displayName: 'Alice');
      await seedProfile(db, id: 'bob', displayName: 'Bob');
      await seedProfile(db, id: 'meera', displayName: 'Meera');
      await seedGroup(db, id: 'g-eur', name: 'Lisbon Weekend');
      await seedMember(db, groupId: 'g-eur', userId: 'user-1', role: 'owner');
      await seedMember(db, groupId: 'g-eur', userId: 'bob');
      await seedMember(db, groupId: 'g-eur', userId: 'meera');
      await seedExpense(
        db,
        id: 'e-dinner',
        groupId: 'g-eur',
        description: 'Dinner at Time Out Market',
        amountMinor: 4500,
        payers: const <String, int>{'bob': 4500},
        splits: const <String, int>{'user-1': 1500, 'bob': 1500, 'meera': 1500},
        createdBy: 'bob',
        updatedAt: DateTime(2026, 12, 18, 21),
      );
      await _seedLocalActivity(
        db,
        id: 'a-created',
        type: 'expense_added',
        createdAt: DateTime(2026, 12, 18, 21),
      );
      await _pumpHistoryScreen(tester, db: db, catalog: catalog);

      expect(find.text('Bob added this expense'), findsOneWidget);
      expect(find.text('PAID BY BOB'), findsOneWidget);
      expect(find.text('FRI 18 DEC · 21:00'), findsOneWidget);
    });
  });

  group('Expense detail goldens', () {
    GroupDetailData detailFor({bool left = false}) {
      return goldenLisbonDetail(catalog, left: left);
    }

    GroupExpenseRowData rowFor({
      bool pending = false,
      String? notes,
      String createdBy = 'user-1',
      int amountMinor = 4500,
    }) {
      return GroupExpenseRowData(
        expense: Expense(
          id: 'e-dinner',
          groupId: 'g-eur',
          description: 'Dinner at Time Out Market',
          amountMinor: amountMinor,
          currency: 'EUR',
          category: 'food_drink',
          expenseDate: '2026-12-19',
          notes: notes,
          splitMode: 'equal',
          createdBy: createdBy,
          serverVersion: 1,
          updatedAt: DateTime.utc(2026, 12, 19, 9),
          deleted: false,
        ),
        payers: const <String, int>{'user-1': 4500},
        splits: const <String, int>{'user-1': 1500, 'bob': 1500, 'meera': 1500},
        payerIds: const <String>['user-1'],
        yourEffectMinor: 3000,
        pending: pending,
      );
    }

    List<ExpenseCommentRowData> commentsFor({bool pending = false}) {
      return <ExpenseCommentRowData>[
        ExpenseCommentRowData(
          comment: Comment(
            id: 'c-bob',
            groupId: 'g-eur',
            expenseId: 'e-dinner',
            authorId: 'bob',
            body: 'Same table on Sunday? I can book it.',
            serverVersion: 1,
            createdAt: DateTime(2026, 12, 19, 10),
            updatedAt: DateTime(2026, 12, 19, 10),
            deleted: false,
          ),
          pending: pending,
        ),
      ];
    }

    List<Activity> activitiesFor() {
      return <Activity>[
        Activity(
          id: 'a-created',
          groupId: 'g-eur',
          type: 'expense_added',
          actorId: 'user-1',
          expenseId: 'e-dinner',
          payload: '{}',
          createdAt: DateTime(2026, 12, 19, 18, 14),
        ),
        Activity(
          id: 'a-edit',
          groupId: 'g-eur',
          expenseId: 'e-dinner',
          type: 'expense_updated',
          actorId: 'bob',
          payload: '{}',
          createdAt: DateTime(2026, 12, 19, 19),
        ),
      ];
    }

    Widget host({
      required GroupDetailData detail,
      required GroupExpenseRowData row,
      required List<ExpenseCommentRowData> comments,
      required List<Activity> activities,
      required ActivityPager pager,
    }) {
      return ProviderScope(
        overrides: <Override>[
          groupDetailProvider.overrideWithBuild(
            (ref, notifier) => GroupDetailState(data: detail),
          ),
          groupExpensesProvider(detail.group.id).overrideWithValue(
            AsyncValue<List<GroupExpenseRowData>>.data(<GroupExpenseRowData>[
              row,
            ]),
          ),
          expenseCommentsProvider(row.expense.id).overrideWithValue(
            AsyncValue<List<ExpenseCommentRowData>>.data(comments),
          ),
          expenseActivitiesProvider(row.expense.id)
              .overrideWithValue(AsyncValue<List<Activity>>.data(activities)),
          expenseHistoryPagerProvider(row.expense.id).overrideWithValue(pager),
          syncControllerProvider.overrideWith(
            () => TestSyncController(const SyncState()),
          ),
          groupsClockProvider.overrideWithValue(testGroupsClock()),
        ],
        child: ExpenseDetailScreen(
          groupId: detail.group.id,
          expenseId: row.expense.id,
        ),
      );
    }

    ActivityPager donePager() {
      final pager = ActivityPager(
        fetchPage: (_) async => const api.ActivityListResponse(
          items: <api.Activity>[],
          nextBefore: null,
        ),
      );
      addTearDown(pager.dispose);
      return pager;
    }

    Future<void> settle(WidgetTester tester, double phase) async {
      await tester.pumpAndSettle();
    }

    Future<void> settleAtBottom(
      WidgetTester tester,
      double phase, {
      required Key target,
    }) async {
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(target));
      await tester.pumpAndSettle();
    }

    Future<void> settleAtHistoryEnd(
      WidgetTester tester,
      double phase, {
      required Key target,
    }) async {
      await tester.pumpAndSettle();
      final scrollable = tester.state<ScrollableState>(
        find.byType(Scrollable).first,
      );
      scrollable.position.jumpTo(scrollable.position.maxScrollExtent);
      await tester.pump();
      await tester.pumpAndSettle();
      if (find.byKey(target).evaluate().isNotEmpty) {
        await tester.ensureVisible(find.byKey(target));
        await tester.pumpAndSettle();
      }
    }

    goldenTest(
      'expense_detail_content',
      (context) => host(
        detail: detailFor(),
        row: rowFor(),
        comments: commentsFor(),
        activities: activitiesFor(),
        pager: donePager(),
      ),
      platforms: const <TargetPlatform>[
        TargetPlatform.iOS,
        TargetPlatform.android,
      ],
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: settle,
    );

    goldenTest(
      'expense_detail_content_scale200',
      (context) => host(
        detail: detailFor(),
        row: rowFor(),
        comments: commentsFor(),
        activities: activitiesFor(),
        pager: donePager(),
      ),
      platforms: const <TargetPlatform>[
        TargetPlatform.iOS,
        TargetPlatform.android,
      ],
      textScale: 2,
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: settle,
    );

    goldenTest(
      'expense_detail_note',
      (context) => host(
        detail: detailFor(),
        row: rowFor(notes: 'Booked the long table by the window.'),
        comments: commentsFor(),
        activities: activitiesFor(),
        pager: donePager(),
      ),
      platforms: const <TargetPlatform>[
        TargetPlatform.iOS,
        TargetPlatform.android,
      ],
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) => settleAtBottom(
        tester,
        phase,
        target: const Key('expense-detail-note-card'),
      ),
    );

    goldenTest(
      'expense_detail_pending',
      (context) => host(
        detail: detailFor(),
        row: rowFor(pending: true),
        comments: commentsFor(pending: true),
        activities: activitiesFor(),
        pager: donePager(),
      ),
      platforms: const <TargetPlatform>[
        TargetPlatform.iOS,
        TargetPlatform.android,
      ],
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: settle,
    );

    goldenTest(
      'expense_detail_left',
      (context) => host(
        detail: detailFor(left: true),
        row: rowFor(),
        comments: commentsFor(),
        activities: activitiesFor(),
        pager: donePager(),
      ),
      platforms: const <TargetPlatform>[
        TargetPlatform.iOS,
        TargetPlatform.android,
      ],
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: settle,
    );

    goldenTest(
      'expense_detail_history_loading',
      (context) {
        final gate = Completer<api.ActivityListResponse>();
        final pager = ActivityPager(fetchPage: (_) => gate.future);
        addTearDown(() {
          pager.dispose();
          if (!gate.isCompleted) {
            gate.complete(
              const api.ActivityListResponse(
                items: <api.Activity>[],
                nextBefore: null,
              ),
            );
          }
        });
        return host(
          detail: detailFor(),
          row: rowFor(),
          comments: commentsFor(),
          activities: activitiesFor(),
          pager: pager,
        );
      },
      platforms: const <TargetPlatform>[
        TargetPlatform.iOS,
        TargetPlatform.android,
      ],
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) => settleAtHistoryEnd(
        tester,
        phase,
        target: const Key('activity-pager-loading'),
      ),
    );

    goldenTest(
      'expense_detail_history_error',
      (context) {
        final pager = ActivityPager(
          fetchPage: (_) async => throw const NetworkFailure(),
        );
        addTearDown(pager.dispose);
        return host(
          detail: detailFor(),
          row: rowFor(),
          comments: commentsFor(),
          activities: activitiesFor(),
          pager: pager,
        );
      },
      platforms: const <TargetPlatform>[
        TargetPlatform.iOS,
        TargetPlatform.android,
      ],
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) => settleAtHistoryEnd(
        tester,
        phase,
        target: const Key('activity-pager-error'),
      ),
    );
  });
}
