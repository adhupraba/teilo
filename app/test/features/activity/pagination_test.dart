import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/api/api.dart' as api;
import 'package:teilo/core/api/api.dart' show NetworkFailure;
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/features/activity/data/activity_repository.dart';

import '../groups/groups_test_helpers.dart' show openGroupsTestDb;
import 'activity_test_helpers.dart';

Future<void> _seedLocalRows(
  AppDatabase db, {
  String groupId = 'g-eur',
  String prefix = 'a-local',
  int count = 16,
  String payload =
      '{"description":"Local dinner","amount_minor":1000,'
      ' "currency":"EUR","split_mode":"equal"}',
  String? expenseId = 'e-dinner',
}) async {
  final base = localUtc(2026, 12, 19);
  for (var index = 0; index < count; index++) {
    await seedActivityRow(
      db,
      id: '$prefix-$index',
      groupId: groupId,
      expenseId: expenseId,
      payload: payload,
      createdAt: base.subtract(Duration(minutes: index)),
    );
  }
}

api.Activity _olderActivity(
  String id, {
  String description = 'Older dinner',
  String groupId = 'g-eur',
}) {
  return apiActivity(
    id: id,
    groupId: groupId,
    expenseId: 'e-old-$id',
    payload: <String, dynamic>{
      'description': description,
      'amount_minor': 1200,
      'currency': groupId == 'g-jpy' ? 'JPY' : 'EUR',
      'split_mode': 'equal',
    },
    createdAt: localUtc(2026, 12, 16),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CurrencyCatalog catalog;
  setUpAll(() async {
    catalog = await CurrencyCatalog.fromAsset();
  });

  group('Activity pagination repository', () {
    test('oldest cursor ignores left groups, scopes by group and cache is a '
        'no-op for empty input', () async {
      final db = openGroupsTestDb();
      await seedActivityBaseFixture(db);
      final repository = ActivityRepository(
        db: db,
        userId: 'user-1',
        clock: testActivityClock(),
        api: null,
      );
      expect(await repository.oldestVisibleActivityId(), isNull);
      expect(
        await repository.oldestVisibleActivityId(groupId: 'g-jpy'),
        isNull,
      );
      await repository.cacheActivities(const <api.Activity>[]);
      expect(await db.select(db.activities).get(), isEmpty);

      await seedActivityRow(
        db,
        id: 'a-left-old',
        groupId: 'g-left',
        actorId: 'meera',
        createdAt: localUtc(2026, 12, 10, 8),
      );
      await seedActivityRow(
        db,
        id: 'a-eur-new',
        createdAt: localUtc(2026, 12, 19, 9),
      );
      await seedActivityRow(
        db,
        id: 'a-eur-old',
        createdAt: localUtc(2026, 12, 18, 9),
      );

      expect(await repository.oldestVisibleActivityId(), 'a-eur-old');
      expect(
        await repository.oldestVisibleActivityId(groupId: 'g-eur'),
        'a-eur-old',
      );
      expect(
        await repository.oldestVisibleActivityId(groupId: 'g-jpy'),
        isNull,
      );

      await expectLater(
        repository.loadOlder(groupId: 'g-eur'),
        throwsA(isA<NetworkFailure>()),
      );
      final pager = repository.createPager(groupId: 'g-eur');
      addTearDown(pager.dispose);
      await pager.loadMore();
      expect(pager.hasError, isTrue);
    });

    test(
      'pager anchors first fetch at oldest cursor and caches page',
      () async {
        final db = openGroupsTestDb();
        await seedActivityBaseFixture(db);
        await _seedLocalRows(db, count: 2);
        final client = ScriptedActivityApi()
          ..handler = ({groupId, expenseId, before, limit}) async {
            expect(before, 'a-local-1');
            return api.ActivityListResponse(
              items: <api.Activity>[
                _olderActivity('a-pager-old', description: 'Pager older'),
              ],
              nextBefore: null,
            );
          };
        final repository = ActivityRepository(
          db: db,
          userId: 'user-1',
          clock: testActivityClock(),
          api: client,
        );
        final pager = repository.createPager();
        addTearDown(pager.dispose);
        await pager.loadMore();
        expect(pager.hasError, isFalse);
        expect(pager.isLoading, isFalse);
        expect(pager.hasMore, isFalse);
        final cached = await db.select(db.activities).get();
        expect(cached.any((row) => row.id == 'a-pager-old'), isTrue);
      },
    );

    test(
      'loadOlder forwards group, before and limit, and cache upserts rows',
      () async {
        final db = openGroupsTestDb();
        await seedActivityBaseFixture(db);
        final client = ScriptedActivityApi()
          ..handler = ({groupId, expenseId, before, limit}) async {
            return api.ActivityListResponse(
              items: <api.Activity>[_olderActivity('a-old-1')],
              nextBefore: null,
            );
          };
        final repository = ActivityRepository(
          db: db,
          userId: 'user-1',
          clock: testActivityClock(),
          api: client,
        );
        final response = await repository.loadOlder(
          groupId: 'g-eur',
          before: 'a-cursor',
          limit: 25,
        );
        expect(response.items.single.id, 'a-old-1');
        expect(client.requests.single.groupId, 'g-eur');
        expect(client.requests.single.before, 'a-cursor');
        expect(client.requests.single.limit, 25);

        await repository.cacheActivities(response.items);
        await repository.cacheActivities(response.items);
        final rows = await db.select(db.activities).get();
        expect(rows.map((row) => row.id).toList(), <String>['a-old-1']);
        expect(rows.single.payload, contains('Older dinner'));
      },
    );
  });

  group('Activity feed history pagination', () {
    testWidgets(
      'scrolling to the oldest loads once with before = oldest local id, '
      'caches rows, honors has_more and never duplicates',
      (tester) async {
        final db = openGroupsTestDb();
        await seedActivityBaseFixture(db);
        await _seedLocalRows(db);
        final client = ScriptedActivityApi()
          ..handler = ({groupId, expenseId, before, limit}) async {
            if (groupId != null) {
              throw StateError('Unexpected group cursor: $groupId');
            }
            if (before == 'a-local-15') {
              return api.ActivityListResponse(
                items: <api.Activity>[
                  _olderActivity('a-old-1', description: 'Older dinner one'),
                  _olderActivity('a-old-2', description: 'Older dinner two'),
                ],
                nextBefore: 'a-old-2',
              );
            }
            if (before == 'a-old-2') {
              return api.ActivityListResponse(
                items: <api.Activity>[
                  _olderActivity('a-old-2', description: 'Older dinner two'),
                  _olderActivity('a-old-3', description: 'Older dinner three'),
                ],
                nextBefore: null,
              );
            }
            throw StateError('Unexpected before cursor: $before');
          };
        final container = await pumpActivityScreen(
          tester,
          db: db,
          catalog: catalog,
          apiClient: client,
        );

        expect(find.text('Bob added Local dinner'), findsWidgets);
        expect(client.requests, isEmpty);
        final pagerBefore = container.read(activityPagerProvider(''));

        await scrollActivityToBottom(tester);
        expect(client.requests, hasLength(1));
        expect(client.requests.single.before, 'a-local-15');
        expect(client.requests.single.limit, 50);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
        final pager = container.read(activityPagerProvider(''));
        expect(identical(pagerBefore, pager), isTrue);
        expect(pager.isLoading, isFalse);
        expect(pager.hasError, isFalse);

        final cached = await db.select(db.activities).get();
        expect(cached.any((row) => row.id == 'a-old-1'), isTrue);
        expect(cached.any((row) => row.id == 'a-old-2'), isTrue);
        await tester.pumpAndSettle();
        expect(client.requests, hasLength(1));
        await scrollActivityUntilFound(
          tester,
          find.text('Bob added Older dinner one'),
        );
        expect(client.requests.length, inInclusiveRange(1, 2));
        await scrollActivityUntilFound(
          tester,
          find.text('Bob added Older dinner two'),
        );

        await scrollActivityToBottom(tester);
        expect(client.requests, hasLength(2));
        expect(client.requests.first.before, 'a-local-15');
        expect(client.requests.last.before, 'a-old-2');
        await scrollActivityUntilFound(
          tester,
          find.text('Bob added Older dinner three'),
        );
        expect(
          find.byKey(const ValueKey<String>('activity-row-a-old-2')),
          findsOneWidget,
        );
        expect(pager.hasMore, isFalse);

        await scrollActivityToBottom(tester);
        expect(client.requests, hasLength(2));
      },
    );

    testWidgets(
      'shows the shared loading footer while an older page is in flight',
      (tester) async {
        final db = openGroupsTestDb();
        await seedActivityBaseFixture(db);
        await _seedLocalRows(db);
        final gate = Completer<api.ActivityListResponse>();
        final client = ScriptedActivityApi()
          ..handler = ({groupId, expenseId, before, limit}) => gate.future;

        await pumpActivityScreen(
          tester,
          db: db,
          catalog: catalog,
          apiClient: client,
        );
        expect(client.requests, isEmpty);

        await scrollActivityToBottom(tester);
        expect(client.requests, hasLength(1));
        expect(client.requests.single.before, 'a-local-15');
        expect(find.byKey(const Key('activity-pager-loading')), findsOneWidget);
        expect(find.text('Loading older activity…'), findsOneWidget);

        gate.complete(
          api.ActivityListResponse(
            items: <api.Activity>[
              _olderActivity('a-old-load', description: 'Loaded older dinner'),
            ],
            nextBefore: null,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('activity-pager-loading')), findsNothing);
        await scrollActivityUntilFound(
          tester,
          find.text('Bob added Loaded older dinner'),
        );
        expect(client.requests, hasLength(1));
      },
    );

    testWidgets(
      'error footer retries manually with the same cursor and does not loop',
      (tester) async {
        final db = openGroupsTestDb();
        await seedActivityBaseFixture(db);
        await _seedLocalRows(db);
        final client = ScriptedActivityApi()
          ..handler = ({groupId, expenseId, before, limit}) async {
            throw const NetworkFailure();
          };
        await pumpActivityScreen(
          tester,
          db: db,
          catalog: catalog,
          apiClient: client,
        );
        expect(client.requests, isEmpty);

        await scrollActivityToBottom(tester);
        expect(client.requests, hasLength(1));
        expect(client.requests.single.before, 'a-local-15');
        expect(find.byKey(const Key('activity-pager-error')), findsOneWidget);
        expect(find.text("Couldn't load older activity."), findsOneWidget);
        expect(find.byKey(const Key('activity-pager-retry')), findsOneWidget);

        await tester.pumpAndSettle();
        expect(client.requests, hasLength(1));

        client.handler = ({groupId, expenseId, before, limit}) async {
          return api.ActivityListResponse(
            items: <api.Activity>[
              _olderActivity('a-old-retry', description: 'Retried dinner'),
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
        expect(client.requests, hasLength(2));
        expect(client.requests.last.before, 'a-local-15');
        expect(find.byKey(const Key('activity-pager-error')), findsNothing);
        await scrollActivityUntilFound(
          tester,
          find.text('Bob added Retried dinner'),
        );
      },
    );

    testWidgets(
      'group filter paginates with the group id and its oldest cursor',
      (tester) async {
        final db = openGroupsTestDb();
        await seedActivityBaseFixture(db);
        await _seedLocalRows(db);
        await _seedLocalRows(
          db,
          groupId: 'g-jpy',
          prefix: 'j-local',
          count: 4,
          expenseId: 'e-ryokan',
          payload:
              '{"description":"Tokyo local","amount_minor":1000,'
              ' "currency":"JPY","split_mode":"equal"}',
        );
        final client = ScriptedActivityApi()
          ..handler = ({groupId, expenseId, before, limit}) async {
            if (groupId != 'g-eur' || before != 'a-local-15') {
              throw StateError('Unexpected request: $groupId / $before');
            }
            return api.ActivityListResponse(
              items: <api.Activity>[
                _olderActivity(
                  'a-old-group',
                  description: 'Older Lisbon dinner',
                ),
                _olderActivity(
                  'j-should-not-show',
                  description: 'Wrong group row',
                  groupId: 'g-jpy',
                ),
              ],
              nextBefore: null,
            );
          };
        await pumpActivityScreen(
          tester,
          db: db,
          catalog: catalog,
          apiClient: client,
        );

        await tester.ensureVisible(
          find.byKey(const Key('activity-filter-g-eur')),
        );
        await tester.tap(find.byKey(const Key('activity-filter-g-eur')));
        await tester.pumpAndSettle();
        expect(find.text('LISBON WEEKEND'), findsWidgets);
        expect(client.requests, isEmpty);

        await scrollActivityToBottom(tester);
        expect(client.requests, hasLength(1));
        expect(client.requests.single.groupId, 'g-eur');
        expect(client.requests.single.before, 'a-local-15');
        await scrollActivityUntilFound(
          tester,
          find.text('Bob added Older Lisbon dinner'),
        );
        expect(find.text('Bob added Wrong group row'), findsNothing);
        expect(client.requests, hasLength(1));
      },
    );
    testWidgets(
      'group filter with empty local cache loads the latest group page',
      (tester) async {
        final db = openGroupsTestDb();
        await seedActivityBaseFixture(db);
        final gate = Completer<api.ActivityListResponse>();
        final client = ScriptedActivityApi()
          ..handler = ({groupId, expenseId, before, limit}) {
            if (groupId != 'g-jpy' || before != null || limit != 50) {
              throw StateError('Unexpected request: $groupId / $before');
            }
            return gate.future;
          };
        await pumpActivityScreen(
          tester,
          db: db,
          catalog: catalog,
          apiClient: client,
        );
        expect(client.requests, isEmpty);

        await tester.ensureVisible(
          find.byKey(const Key('activity-filter-g-jpy')),
        );
        await tester.tap(find.byKey(const Key('activity-filter-g-jpy')));
        await tester.pump();
        await tester.pump();

        expect(client.requests, hasLength(1));
        expect(client.requests.single.groupId, 'g-jpy');
        expect(client.requests.single.before, isNull);
        expect(client.requests.single.limit, 50);
        expect(find.byKey(const Key('activity-pager-loading')), findsOneWidget);
        expect(find.text('Loading older activity…'), findsOneWidget);
        expect(find.byKey(const Key('activity-no-events')), findsNothing);

        gate.complete(
          api.ActivityListResponse(
            items: <api.Activity>[
              apiActivity(
                id: 'a-jpy-latest',
                groupId: 'g-jpy',
                expenseId: 'e-ryokan',
                payload: <String, dynamic>{
                  'description': 'Ryokan latest',
                  'amount_minor': 18000,
                  'currency': 'JPY',
                  'split_mode': 'equal',
                },
              ),
            ],
            nextBefore: null,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Bob added Ryokan latest'), findsOneWidget);
        expect(find.byKey(const Key('activity-no-events')), findsNothing);
        final cached = await db.select(db.activities).get();
        expect(cached.any((row) => row.id == 'a-jpy-latest'), isTrue);
      },
    );

    testWidgets(
      'empty cached group shows error footer, then no-events after retry',
      (tester) async {
        final db = openGroupsTestDb();
        await seedActivityBaseFixture(db);
        final client = ScriptedActivityApi()
          ..handler = ({groupId, expenseId, before, limit}) async {
            throw const NetworkFailure();
          };
        await pumpActivityScreen(
          tester,
          db: db,
          catalog: catalog,
          apiClient: client,
        );
        await tester.ensureVisible(
          find.byKey(const Key('activity-filter-g-jpy')),
        );
        await tester.tap(find.byKey(const Key('activity-filter-g-jpy')));
        await tester.pumpAndSettle();

        expect(client.requests, hasLength(1));
        expect(client.requests.single.groupId, 'g-jpy');
        expect(client.requests.single.before, isNull);
        expect(find.byKey(const Key('activity-pager-error')), findsOneWidget);
        expect(find.byKey(const Key('activity-pager-retry')), findsOneWidget);
        expect(find.byKey(const Key('activity-no-events')), findsNothing);

        client.handler = ({groupId, expenseId, before, limit}) async {
          if (groupId != 'g-jpy' || before != null) {
            throw StateError('Unexpected retry: $groupId / $before');
          }
          return const api.ActivityListResponse(
            items: <api.Activity>[],
            nextBefore: null,
          );
        };
        await tester.ensureVisible(
          find.byKey(const Key('activity-pager-retry')),
        );
        await tester.tap(find.byKey(const Key('activity-pager-retry')));
        await tester.pumpAndSettle();

        expect(client.requests, hasLength(2));
        expect(client.requests.last.groupId, 'g-jpy');
        expect(client.requests.last.before, isNull);
        expect(find.byKey(const Key('activity-pager-error')), findsNothing);
        expect(find.byKey(const Key('activity-no-events')), findsOneWidget);
        expect(find.text('Nothing in this group yet'), findsOneWidget);
      },
    );

    testWidgets(
      'switching from a long all-groups feed to a short group re-arms the '
      'footer auto-load',
      (tester) async {
        final db = openGroupsTestDb();
        await seedActivityBaseFixture(db);
        await _seedLocalRows(db, count: 20);
        await _seedLocalRows(
          db,
          groupId: 'g-jpy',
          prefix: 'j-local',
          count: 2,
          expenseId: 'e-ryokan',
          payload:
              '{"description":"Tokyo local","amount_minor":1000,'
              ' "currency":"JPY","split_mode":"equal"}',
        );
        final client = ScriptedActivityApi()
          ..handler = ({groupId, expenseId, before, limit}) async {
            if (groupId != 'g-jpy' || before != 'j-local-1') {
              throw StateError('Unexpected request: $groupId / $before');
            }
            return api.ActivityListResponse(
              items: <api.Activity>[
                _olderActivity(
                  'a-jpy-older',
                  description: 'Tokyo older',
                  groupId: 'g-jpy',
                ),
              ],
              nextBefore: null,
            );
          };
        await pumpActivityScreen(
          tester,
          db: db,
          platform: TargetPlatform.android,
          catalog: catalog,
          apiClient: client,
        );
        expect(client.requests, isEmpty);

        await tester.ensureVisible(
          find.byKey(const Key('activity-filter-g-jpy')),
        );
        await tester.tap(find.byKey(const Key('activity-filter-g-jpy')));
        await tester.pumpAndSettle();

        expect(client.requests, hasLength(1));
        expect(client.requests.single.groupId, 'g-jpy');
        expect(client.requests.single.before, 'j-local-1');
        await scrollActivityUntilFound(
          tester,
          find.text('Bob added Tokyo older'),
        );
      },
    );
  });
}
