import 'package:flutter_test/flutter_test.dart';
import 'package:teilo/core/api/api.dart' as api;
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/sync/conflict.dart';
import 'package:teilo/core/sync/group_snapshot_refresher.dart';
import 'package:teilo/core/sync/pull_engine.dart';
import 'package:teilo/core/sync/snapshot_loader.dart';

import '../../support/fake_api.dart';
import '../../support/fake_clock.dart';
import '../database/database_test_utils.dart';
import 'sync_test_helpers.dart';

void main() {
  late AppDatabase db;
  late FakeClock clock;
  late FakeApi fakeApi;
  late List<NoticeEvent> notices;

  setUp(() {
    db = openTestDatabase();
    clock = FakeClock(initialTime: testNow);
    fakeApi = FakeApi();
    notices = <NoticeEvent>[];
  });

  tearDown(() async {
    await db.close();
  });

  PullEngine makeEngine({String userId = 'u1'}) {
    return PullEngine(
      db: db,
      api: fakeApi,
      userId: userId,
      snapshotLoader: ApiSnapshotLoader(fakeApi),
      onNotice: notices.add,
      clock: clock,
    );
  }

  Future<void> seedBase() async {
    await seedProfile(db);
    await seedProfile(db, id: 'u2');
    await seedGroup(db);
    await seedMember(db);
    await seedMember(db, userId: 'u2', role: 'member');
    await seedExpense(db);
    await seedSettlement(db);
    await seedComment(db);
    await seedActivity(db);
    await db.localMetaDao.set(LocalMetaKeys.cursor, '0');
    await db.localMetaDao.set(LocalMetaKeys.userId, 'u1');
    await db.localMetaDao.set(LocalMetaKeys.bootstrapDone, 'true');
  }

  group('PullEngine apply', () {
    test('applies all entity types and loops pages while has_more', () async {
      await seedBase();
      fakeApi
        ..enqueueResult(
          'pullSync',
          api.SyncPullResponse(
            cursor: 5,
            hasMore: true,
            changes: <api.SyncChange>[
              testSyncChange(
                seq: 1,
                type: 'profile',
                id: 'u3',
                data: testPublicProfile(id: 'u3', displayName: 'Cleo').toJson(),
              ),
              testSyncChange(
                seq: 2,
                type: 'group',
                id: 'g1',
                version: 2,
                data: testGroupDto(name: 'Renamed', version: 2).toJson(),
              ),
              testSyncChange(
                seq: 3,
                type: 'group_member',
                id: 'u2',
                version: 2,
                data: testMemberDto(
                  userId: 'u2',
                  role: 'member',
                  muted: true,
                  version: 2,
                ).toJson(),
              ),
              testSyncChange(
                seq: 4,
                type: 'group_member',
                id: 'u3',
                data: testMemberDto(userId: 'u3', role: 'member').toJson(),
              ),
              testSyncChange(
                seq: 5,
                type: 'expense',
                id: 'e2',
                data: testExpenseDto(id: 'e2').toJson(),
              ),
              testSyncChange(
                seq: 6,
                type: 'settlement',
                id: 's2',
                data: testSettlementDto(id: 's2').toJson(),
              ),
              testSyncChange(
                seq: 7,
                type: 'comment',
                id: 'c2',
                data: testCommentDto(id: 'c2', expenseId: 'e2').toJson(),
              ),
              testSyncChange(
                seq: 8,
                type: 'activity',
                id: 'a2',
                data: testActivityDto(id: 'a2').toJson(),
              ),
            ],
          ),
        )
        ..enqueueResult(
          'pullSync',
          api.SyncPullResponse(
            cursor: 9,
            hasMore: false,
            changes: <api.SyncChange>[
              testSyncChange(
                seq: 9,
                type: 'expense',
                id: 'e1',
                version: 3,
                data: testExpenseDto(
                  description: 'Updated dinner',
                  version: 3,
                ).toJson(),
              ),
            ],
          ),
        );

      await makeEngine().pullOnce();

      expect(fakeApi.calls.map((call) => call.operation), [
        'pullSync',
        'pullSync',
      ]);
      expect(fakeApi.calls[0].query, <String, dynamic>{
        'cursor': 0,
        'limit': 500,
      });
      expect(fakeApi.calls[1].query, <String, dynamic>{
        'cursor': 5,
        'limit': 500,
      });
      expect(await db.localMetaDao.get(LocalMetaKeys.cursor), '9');

      final group = await db.groupsDao.getGroup('g1');
      expect(group!.name, 'Renamed');
      expect(group.serverVersion, 2);
      final member = await db.groupMembersDao.getMember('g1', 'u2');
      expect(member!.muted, isTrue);
      expect(member.serverVersion, 2);
      expect(await db.groupMembersDao.getMember('g1', 'u3'), isNotNull);
      expect(await db.profilesDao.getProfile('u3'), isNotNull);
      final profile = await db.profilesDao.getProfile('u3');
      expect(profile!.email, '');
      expect(profile.notificationPrefs, '{}');
      final expense = await db.expensesDao.getExpense('e1');
      expect(expense!.description, 'Updated dinner');
      expect(expense.serverVersion, 3);
      expect(await db.expensesDao.getExpense('e2'), isNotNull);
      expect(await db.expensesDao.getPayers('e2'), hasLength(1));
      expect(await db.expensesDao.getSplits('e2'), hasLength(1));
      expect(await db.settlementsDao.getSettlements('g1'), hasLength(2));
      expect(await db.commentsDao.getComments('g1'), hasLength(2));
      expect(await db.activitiesDao.getActivities('g1'), hasLength(2));
      expect(notices, isEmpty);
    });

    test('soft-delete stubs soft delete rows and remove activity', () async {
      await seedBase();
      fakeApi.enqueueResult(
        'pullSync',
        api.SyncPullResponse(
          cursor: 6,
          hasMore: false,
          changes: <api.SyncChange>[
            testSyncChange(
              seq: 1,
              type: 'expense',
              id: 'e1',
              op: 'delete',
              version: 2,
              data: testDeleteStub(2),
            ),
            testSyncChange(
              seq: 2,
              type: 'settlement',
              id: 's1',
              op: 'delete',
              version: 2,
              data: testDeleteStub(2),
            ),
            testSyncChange(
              seq: 3,
              type: 'comment',
              id: 'c1',
              op: 'delete',
              version: 2,
              data: testDeleteStub(2),
            ),
            testSyncChange(
              seq: 4,
              type: 'activity',
              id: 'a1',
              op: 'delete',
              data: testDeleteStub(1),
            ),
            testSyncChange(
              seq: 5,
              type: 'group',
              id: 'g1',
              op: 'delete',
              version: 2,
              data: testDeleteStub(2),
            ),
          ],
        ),
      );

      await makeEngine().pullOnce();

      final expense = await (db.select(
        db.expenses,
      )..where((row) => row.id.equals('e1'))).getSingle();
      expect(expense.deleted, isTrue);
      expect(expense.serverVersion, 2);
      final settlement = await (db.select(
        db.settlements,
      )..where((row) => row.id.equals('s1'))).getSingle();
      expect(settlement.deleted, isTrue);
      final comment = await (db.select(
        db.comments,
      )..where((row) => row.id.equals('c1'))).getSingle();
      expect(comment.deleted, isTrue);
      expect(await db.activitiesDao.getActivities('g1'), isEmpty);
      final group = await (db.select(
        db.groups,
      )..where((row) => row.id.equals('g1'))).getSingle();
      expect(group.deleted, isTrue);
      expect(await db.expensesDao.getExpense('e1'), isNull);
      expect(await db.settlementsDao.getSettlements('g1'), isEmpty);
      expect(await db.commentsDao.getComments('g1'), isEmpty);
      expect(await db.localMetaDao.get(LocalMetaKeys.cursor), '6');
    });

    test(
      'unknown group triggers one snapshot per group and merges rows',
      () async {
        await seedBase();
        final g2 = testGroupWithMemberships(
          group: testGroupDto(id: 'g2', name: 'New group'),
          memberships: <api.GroupMember>[testMemberDto(groupId: 'g2')],
        );
        fakeApi
          ..enqueueResult(
            'pullSync',
            api.SyncPullResponse(
              cursor: 3,
              hasMore: false,
              changes: <api.SyncChange>[
                testSyncChange(
                  seq: 1,
                  type: 'group_member',
                  id: 'u1',
                  groupId: 'g2',
                  data: testMemberDto(groupId: 'g2').toJson(),
                ),
                testSyncChange(
                  seq: 2,
                  type: 'expense',
                  id: 'e2',
                  groupId: 'g2',
                  data: testExpenseDto(id: 'e2', groupId: 'g2').toJson(),
                ),
                testSyncChange(
                  seq: 3,
                  type: 'comment',
                  id: 'c2',
                  groupId: 'g2',
                  data: testCommentDto(
                    id: 'c2',
                    groupId: 'g2',
                    expenseId: 'e2',
                  ).toJson(),
                ),
              ],
            ),
          )
          ..enqueueResult(
            'groupSnapshot',
            testSnapshotResponse(
              cursor: 20,
              group: g2,
              profiles: <api.PublicProfile>[
                testPublicProfile(id: 'u1', displayName: 'Ava'),
                testPublicProfile(),
              ],
              expenses: <api.Expense>[testExpenseDto(id: 'e2', groupId: 'g2')],
              settlements: <api.Settlement>[
                testSettlementDto(id: 's2', groupId: 'g2'),
              ],
              comments: <api.Comment>[
                testCommentDto(id: 'c2', groupId: 'g2', expenseId: 'e2'),
              ],
              activity: <api.Activity>[
                testActivityDto(id: 'a2', groupId: 'g2'),
              ],
            ),
          );

        await makeEngine().pullOnce();

        final snapshotCalls = fakeApi.calls
            .where((call) => call.operation == 'groupSnapshot')
            .toList();
        expect(snapshotCalls, hasLength(1));
        expect(snapshotCalls.single.path, '/v1/groups/g2/snapshot');
        expect((await db.groupsDao.getGroup('g2'))!.name, 'New group');
        expect(await db.groupMembersDao.getMember('g2', 'u1'), isNotNull);
        expect(await db.profilesDao.getProfile('u2'), isNotNull);
        expect(await db.expensesDao.getExpense('e2'), isNotNull);
        expect(await db.settlementsDao.getSettlements('g2'), hasLength(1));
        expect(await db.commentsDao.getComments('g2'), hasLength(1));
        expect(await db.activitiesDao.getActivities('g2'), hasLength(1));
        expect(await db.localMetaDao.get(LocalMetaKeys.cursor), '3');
      },
    );

    test('mid-batch DAO failure rolls back rows and cursor', () async {
      await seedBase();
      await db.localMetaDao.set(LocalMetaKeys.cursor, '5');
      await db.customStatement(
        'CREATE TRIGGER fail_expenses BEFORE INSERT ON expenses '
        "BEGIN SELECT RAISE(ABORT, 'boom'); END;",
      );
      fakeApi.enqueueResult(
        'pullSync',
        api.SyncPullResponse(
          cursor: 9,
          hasMore: false,
          changes: <api.SyncChange>[
            testSyncChange(
              seq: 6,
              type: 'group',
              id: 'g2',
              groupId: 'g2',
              data: testGroupDto(id: 'g2', name: 'New').toJson(),
            ),
            testSyncChange(
              seq: 7,
              type: 'group_member',
              id: 'u1',
              groupId: 'g2',
              data: testMemberDto(groupId: 'g2').toJson(),
            ),
            testSyncChange(
              seq: 8,
              type: 'expense',
              id: 'e2',
              groupId: 'g2',
              data: testExpenseDto(id: 'e2', groupId: 'g2').toJson(),
            ),
          ],
        ),
      );

      await expectLater(makeEngine().pullOnce(), throwsA(isA<Object>()));

      expect(await db.groupsDao.getGroup('g2'), isNull);
      expect(await db.groupMembersDao.getMember('g2', 'u1'), isNull);
      expect(await db.expensesDao.getExpense('e2'), isNull);
      expect(await db.localMetaDao.get(LocalMetaKeys.cursor), '5');
    });

    test('profile public data preserves self email and prefs', () async {
      await seedBase();
      await db.profilesDao.upsertProfile(
        ProfilesCompanion.insert(
          id: 'u1',
          email: 'real@example.com',
          displayName: 'Ava',
          avatarColor: 2,
          locale: 'en',
          notificationPrefs: '{"expense_added":false}',
          serverVersion: 3,
          updatedAt: testNow,
        ),
      );
      fakeApi.enqueueResult(
        'pullSync',
        api.SyncPullResponse(
          cursor: 4,
          hasMore: false,
          changes: <api.SyncChange>[
            testSyncChange(
              seq: 1,
              type: 'profile',
              id: 'u1',
              version: 5,
              data: testPublicProfile(
                id: 'u1',
                displayName: 'Ava Renamed',
                version: 5,
              ).toJson(),
            ),
            testSyncChange(
              seq: 2,
              type: 'profile',
              id: 'u9',
              data: testPublicProfile(id: 'u9', displayName: 'Zoe').toJson(),
            ),
          ],
        ),
      );

      await makeEngine().pullOnce();

      final self = await db.profilesDao.getProfile('u1');
      expect(self!.email, 'real@example.com');
      expect(self.notificationPrefs, '{"expense_added":false}');
      expect(self.displayName, 'Ava Renamed');
      expect(self.serverVersion, 5);
      final other = await db.profilesDao.getProfile('u9');
      expect(other!.email, '');
      expect(other.notificationPrefs, '{}');
    });

    test('other member delete sets leftAt and retains row', () async {
      await seedBase();
      fakeApi.enqueueResult(
        'pullSync',
        api.SyncPullResponse(
          cursor: 2,
          hasMore: false,
          changes: <api.SyncChange>[
            testSyncChange(
              seq: 1,
              type: 'group_member',
              id: 'u2',
              op: 'delete',
              version: 2,
              data: testDeleteStub(2),
            ),
          ],
        ),
      );

      await makeEngine().pullOnce();

      final other = await db.groupMembersDao.getMember('g1', 'u2');
      expect(other, isNotNull);
      expect(other!.leftAt, isNotNull);
      expect(other.leftAt!.toUtc(), testNow);
      expect(other.serverVersion, 2);
      expect(await db.groupMembersDao.getMembers('g1'), hasLength(1));
    });

    test(
      'own member delete sets leftAt, keeps history and drops pending rows',
      () async {
        await seedBase();
        await seedOutboxRow(
          db,
          scopeKey: 'group:g1',
          entityType: 'group',
          entityId: 'g1',
          op: 'update',
          groupId: 'g1',
          baseVersion: 1,
        );
        await seedOutboxRow(
          db,
          scopeKey: 'expense:g1:e1',
          entityType: 'expense',
          entityId: 'e1',
          op: 'update',
          groupId: 'g1',
          baseVersion: 1,
        );
        await addResyncGroupId(db, 'g1');
        fakeApi.enqueueResult(
          'pullSync',
          api.SyncPullResponse(
            cursor: 4,
            hasMore: false,
            changes: <api.SyncChange>[
              testSyncChange(
                seq: 1,
                type: 'group_member',
                id: 'u1',
                op: 'delete',
                version: 2,
                data: testDeleteStub(2),
              ),
              testSyncChange(
                seq: 2,
                type: 'group',
                id: 'g1',
                version: 5,
                data: testGroupDto(name: 'After leave', version: 5).toJson(),
              ),
              testSyncChange(
                seq: 3,
                type: 'expense',
                id: 'e3',
                data: testExpenseDto(id: 'e3').toJson(),
              ),
            ],
          ),
        );

        await makeEngine().pullOnce();

        expect(await db.outboxDao.getAll(), isEmpty);
        final leftNotices = notices.whereType<LeftGroupNotice>().toList();
        expect(leftNotices, hasLength(1));
        expect(leftNotices.single.groupId, 'g1');
        final own = await db.groupMembersDao.getMember('g1', 'u1');
        expect(own, isNotNull);
        expect(own!.leftAt, isNotNull);
        expect(own.leftAt!.toUtc(), testNow);
        expect(own.serverVersion, 2);
        expect(await db.groupMembersDao.getMember('g1', 'u2'), isNotNull);
        final group = await db.groupsDao.getGroup('g1');
        expect(group, isNotNull);
        expect(group!.name, 'Trip');
        expect(await db.expensesDao.getExpense('e1'), isNotNull);
        expect(await db.expensesDao.getExpense('e3'), isNull);
        expect(await db.localMetaDao.get(LocalMetaKeys.cursor), '4');
        expect(await readResyncGroupIds(db), isEmpty);
        expect(
          fakeApi.calls.where((call) => call.operation == 'groupSnapshot'),
          isEmpty,
        );
      },
    );

    test(
      'own delete for unknown group skips snapshot and drops pending rows',
      () async {
        await seedBase();
        await seedOutboxRow(
          db,
          scopeKey: 'expense:g99:e99',
          entityType: 'expense',
          entityId: 'e99',
          op: 'update',
          groupId: 'g99',
          baseVersion: 1,
        );
        fakeApi.enqueueResult(
          'pullSync',
          api.SyncPullResponse(
            cursor: 2,
            hasMore: false,
            changes: <api.SyncChange>[
              testSyncChange(
                seq: 1,
                type: 'group_member',
                id: 'u1',
                groupId: 'g99',
                op: 'delete',
                version: 2,
                data: testDeleteStub(2),
              ),
            ],
          ),
        );

        await makeEngine().pullOnce();

        expect(
          fakeApi.calls.where((call) => call.operation == 'groupSnapshot'),
          isEmpty,
        );
        expect(await db.outboxDao.getAll(), isEmpty);
        expect(await db.groupsDao.getGroup('g99'), isNull);
        expect(await db.localMetaDao.get(LocalMetaKeys.cursor), '2');
        expect(notices.whereType<LeftGroupNotice>(), hasLength(1));
      },
    );

    test('pending local entity is not overwritten by pull', () async {
      await seedBase();
      await seedOutboxRow(
        db,
        scopeKey: 'expense:g1:e1',
        entityType: 'expense',
        entityId: 'e1',
        op: 'update',
        groupId: 'g1',
        baseVersion: 1,
      );
      fakeApi.enqueueResult(
        'pullSync',
        api.SyncPullResponse(
          cursor: 5,
          hasMore: false,
          changes: <api.SyncChange>[
            testSyncChange(
              seq: 1,
              type: 'expense',
              id: 'e1',
              version: 4,
              data: testExpenseDto(
                description: 'Server version',
                version: 4,
              ).toJson(),
            ),
          ],
        ),
      );

      await makeEngine().pullOnce();

      final expense = await db.expensesDao.getExpense('e1');
      expect(expense!.description, 'Dinner');
      expect(expense.serverVersion, 1);
      expect(await db.localMetaDao.get(LocalMetaKeys.cursor), '5');
      expect(await db.outboxDao.getAll(), hasLength(1));
    });
    test(
      'coalesced changes for the same entity apply the latest batch row',
      () async {
        await seedBase();
        fakeApi.enqueueResult(
          'pullSync',
          api.SyncPullResponse(
            cursor: 2,
            hasMore: false,
            changes: <api.SyncChange>[
              testSyncChange(
                seq: 1,
                type: 'expense',
                id: 'e1',
                version: 2,
                data: testExpenseDto(description: 'Older', version: 2).toJson(),
              ),
              testSyncChange(
                seq: 2,
                type: 'expense',
                id: 'e1',
                version: 3,
                data: testExpenseDto(description: 'Newer', version: 3).toJson(),
              ),
            ],
          ),
        );

        await makeEngine().pullOnce();

        final expense = await db.expensesDao.getExpense('e1');
        expect(expense!.description, 'Newer');
        expect(expense.serverVersion, 3);
        expect(await db.localMetaDao.get(LocalMetaKeys.cursor), '2');
      },
    );
  });

  group('PullEngine cursor expired', () {
    test(
      'fetches bootstrap first then atomically replaces state and emits notice',
      () async {
        await seedBase();
        await seedGroup(db, id: 'g-old', name: 'Old');
        await seedOutboxRow(
          db,
          scopeKey: 'group:g-old',
          entityType: 'group',
          entityId: 'g-old',
          op: 'update',
          groupId: 'g-old',
        );
        await db.localMetaDao.set(LocalMetaKeys.cursor, '5');
        await db.localMetaDao.set(LocalMetaKeys.userId, 'u1');
        await db.localMetaDao.set(LocalMetaKeys.bootstrapDone, 'true');
        await db.localMetaDao.set(
          LocalMetaKeys.serverUrl,
          'https://self.example',
        );
        await db.localMetaDao.set(LocalMetaKeys.installationId, 'install-1');
        await db.localMetaDao.set(
          LocalMetaKeys.cachedConfigServerUrl,
          'https://self.example',
        );
        await db.localMetaDao.set(LocalMetaKeys.pushPromptRequested, 'true');
        await db.configDao.save(json: '{"cached":true}', fetchedAt: testNow);
        fakeApi
          ..enqueueError('pullSync', const api.CursorExpiredFailure())
          ..enqueueResult(
            'bootstrap',
            testBootstrapResponse(
              cursor: 77,
              me: testProfile(),
              groups: <api.GroupWithMemberships>[
                testGroupWithMemberships(
                  group: testGroupDto(name: 'Fresh', version: 2),
                  memberships: <api.GroupMember>[testMemberDto()],
                ),
              ],
              expenses: <api.Expense>[testExpenseDto()],
            ),
          );

        await makeEngine().pullOnce();

        expect(fakeApi.calls.map((call) => call.operation), [
          'pullSync',
          'bootstrap',
        ]);
        expect(await db.groupsDao.getGroup('g-old'), isNull);
        expect((await db.groupsDao.getGroup('g1'))!.name, 'Fresh');
        expect(await db.expensesDao.getExpense('e1'), isNotNull);
        expect(await db.outboxDao.getAll(), isEmpty);
        expect(await db.localMetaDao.get(LocalMetaKeys.cursor), '77');
        expect(await db.localMetaDao.get(LocalMetaKeys.userId), 'u1');
        expect(await db.localMetaDao.get(LocalMetaKeys.bootstrapDone), 'true');
        expect(
          await db.localMetaDao.get(LocalMetaKeys.serverUrl),
          'https://self.example',
        );
        expect(
          await db.localMetaDao.get(LocalMetaKeys.installationId),
          'install-1',
        );
        expect(
          await db.localMetaDao.get(LocalMetaKeys.cachedConfigServerUrl),
          'https://self.example',
        );
        expect(
          await db.localMetaDao.get(LocalMetaKeys.pushPromptRequested),
          'true',
        );
        expect(await db.configDao.get(), isNotNull);
        expect(await db.localMetaDao.get(LocalMetaKeys.resyncGroupIds), isNull);
        expect(notices.whereType<RefreshFromServerNotice>(), hasLength(1));
      },
    );

    test('bootstrap fetch failure does not wipe local state', () async {
      await seedBase();
      await seedOutboxRow(
        db,
        scopeKey: 'group:g1',
        entityType: 'group',
        entityId: 'g1',
        op: 'update',
        groupId: 'g1',
      );
      await db.localMetaDao.set(LocalMetaKeys.cursor, '5');
      fakeApi
        ..enqueueError('pullSync', const api.CursorExpiredFailure())
        ..enqueueError('bootstrap', const api.NetworkFailure());

      await expectLater(
        makeEngine().pullOnce(),
        throwsA(isA<api.NetworkFailure>()),
      );

      expect(fakeApi.calls.map((call) => call.operation), [
        'pullSync',
        'bootstrap',
      ]);
      expect((await db.groupsDao.getGroup('g1'))!.name, 'Trip');
      expect(await db.outboxDao.getAll(), hasLength(1));
      expect(await db.localMetaDao.get(LocalMetaKeys.cursor), '5');
      expect(notices, isEmpty);
    });
  });

  group('ApiGroupSnapshotRefresher', () {
    ApiGroupSnapshotRefresher makeRefresher() {
      return ApiGroupSnapshotRefresher(
        db: db,
        loader: ApiSnapshotLoader(fakeApi),
        userId: 'u1',
      );
    }

    test(
      'skips locally left group without fetching or changing history',
      () async {
        await seedBase();
        await db.groupMembersDao.markLeft(
          'g1',
          'u1',
          leftAt: testNow,
          updatedAt: testNow,
        );
        await addResyncGroupId(db, 'g1');

        await makeRefresher().refresh('g1');

        expect(
          fakeApi.calls.where((call) => call.operation == 'groupSnapshot'),
          isEmpty,
        );
        expect(await readResyncGroupIds(db), isEmpty);
        final own = await db.groupMembersDao.getMember('g1', 'u1');
        expect(own!.leftAt, isNotNull);
        expect(await db.groupsDao.getGroup('g1'), isNotNull);
        expect(await db.expensesDao.getExpense('e1'), isNotNull);
      },
    );

    test('snapshot apply is idempotent and never advances cursor', () async {
      await seedBase();
      await db.localMetaDao.set(LocalMetaKeys.cursor, '100');
      final snapshot = testSnapshotResponse(
        cursor: 150,
        group: testGroupWithMemberships(
          group: testGroupDto(id: 'g2', name: 'Snap'),
          memberships: <api.GroupMember>[testMemberDto(groupId: 'g2')],
        ),
        profiles: <api.PublicProfile>[testPublicProfile()],
        expenses: <api.Expense>[testExpenseDto(id: 'e2', groupId: 'g2')],
        settlements: <api.Settlement>[
          testSettlementDto(id: 's2', groupId: 'g2'),
        ],
        comments: <api.Comment>[
          testCommentDto(id: 'c2', groupId: 'g2', expenseId: 'e2'),
        ],
        activity: <api.Activity>[testActivityDto(id: 'a2', groupId: 'g2')],
      );
      fakeApi
        ..enqueueResult('groupSnapshot', snapshot)
        ..enqueueResult('groupSnapshot', snapshot);

      await makeRefresher().refresh('g2');
      final firstCounts = (
        await db.select(db.expenses).get(),
        await db.select(db.groupMembers).get(),
        await db.select(db.activities).get(),
      );
      await makeRefresher().refresh('g2');

      expect(
        (await db.select(db.expenses).get()).length,
        firstCounts.$1.length,
      );
      expect(
        (await db.select(db.groupMembers).get()).length,
        firstCounts.$2.length,
      );
      expect(
        await db.select(db.activities).get(),
        hasLength(firstCounts.$3.length),
      );
      expect(await db.localMetaDao.get(LocalMetaKeys.cursor), '100');
      expect(await db.expensesDao.getExpense('e2'), isNotNull);
      expect(await readResyncGroupIds(db), isEmpty);
    });

    test(
      'does not advance cursor and later pull still fetches old sequence',
      () async {
        await seedBase();
        await seedGroup(db, id: 'g2');
        await seedMember(db, groupId: 'g2');
        await db.localMetaDao.set(LocalMetaKeys.cursor, '100');
        fakeApi
          ..enqueueResult(
            'groupSnapshot',
            testSnapshotResponse(
              cursor: 150,
              group: testGroupWithMemberships(
                group: testGroupDto(name: 'Snapshot name', version: 2),
                memberships: <api.GroupMember>[testMemberDto()],
              ),
            ),
          )
          ..enqueueResult(
            'pullSync',
            api.SyncPullResponse(
              cursor: 120,
              hasMore: false,
              changes: <api.SyncChange>[
                testSyncChange(
                  seq: 120,
                  type: 'expense',
                  id: 'e-120',
                  groupId: 'g2',
                  data: testExpenseDto(
                    id: 'e-120',
                    groupId: 'g2',
                    description: 'Seq 120',
                  ).toJson(),
                ),
              ],
            ),
          );

        await makeRefresher().refresh('g1');

        expect(await db.localMetaDao.get(LocalMetaKeys.cursor), '100');
        expect((await db.groupsDao.getGroup('g1'))!.name, 'Snapshot name');

        await makeEngine().pullOnce();

        expect(fakeApi.calls.last.operation, 'pullSync');
        expect(fakeApi.calls.last.query, <String, dynamic>{
          'cursor': 100,
          'limit': 500,
        });
        expect(await db.expensesDao.getExpense('e-120'), isNotNull);
        expect(await db.localMetaDao.get(LocalMetaKeys.cursor), '120');
      },
    );

    test(
      'removes stale group rows and queues resync on fetch failure',
      () async {
        await seedBase();
        await seedSettlement(db, id: 's-stale');
        fakeApi
          ..enqueueResult(
            'groupSnapshot',
            testSnapshotResponse(
              cursor: 20,
              group: testGroupWithMemberships(
                group: testGroupDto(name: 'Fresh', version: 2),
                memberships: <api.GroupMember>[
                  testMemberDto(),
                  testMemberDto(userId: 'u2', role: 'member'),
                ],
              ),
              expenses: <api.Expense>[testExpenseDto()],
              comments: <api.Comment>[testCommentDto()],
            ),
          )
          ..enqueueError('groupSnapshot', const api.NetworkFailure());

        await makeRefresher().refresh('g1');

        expect(await db.settlementsDao.getSettlements('g1'), isEmpty);
        expect(await db.expensesDao.getExpense('e1'), isNotNull);
        expect(await readResyncGroupIds(db), isEmpty);

        await expectLater(
          makeRefresher().refresh('g1'),
          throwsA(isA<api.NetworkFailure>()),
        );
        expect(await readResyncGroupIds(db), ['g1']);
      },
    );

    test('terminal membership or forbidden snapshot failure clears queue and '
        'marks caller left', () async {
      for (final failure in const <api.ApiFailure>[
        api.MemberFailure(),
        api.ForbiddenFailure(),
      ]) {
        await seedBase();
        await addResyncGroupId(db, 'g1');
        fakeApi.enqueueError('groupSnapshot', failure);
        await expectLater(
          makeRefresher().refresh('g1'),
          throwsA(isA<api.ApiFailure>()),
        );
        expect(await readResyncGroupIds(db), isEmpty);
        final own = await db.groupMembersDao.getMember('g1', 'u1');
        expect(own!.leftAt, isNotNull);
        expect(await db.groupsDao.getGroup('g1'), isNotNull);
        await db.localMetaDao.set(LocalMetaKeys.resyncGroupIds, '');
      }
    });

    test(
      'not_found snapshot failure removes absent local group and dependents',
      () async {
        await seedBase();
        await addResyncGroupId(db, 'g1');
        fakeApi.enqueueError(
          'groupSnapshot',
          const api.NotFoundFailure(code: 'not_found'),
        );

        await expectLater(
          makeRefresher().refresh('g1'),
          throwsA(isA<api.NotFoundFailure>()),
        );

        expect(await readResyncGroupIds(db), isEmpty);
        expect(await db.groupsDao.getGroup('g1'), isNull);
        expect(await db.groupMembersDao.getMember('g1', 'u1'), isNull);
        expect(
          await (db.select(
            db.expenses,
          )..where((row) => row.groupId.equals('g1'))).get(),
          isEmpty,
        );
        expect(
          await (db.select(
            db.settlements,
          )..where((row) => row.groupId.equals('g1'))).get(),
          isEmpty,
        );
        expect(
          await (db.select(
            db.comments,
          )..where((row) => row.groupId.equals('g1'))).get(),
          isEmpty,
        );
        expect(
          await (db.select(
            db.activities,
          )..where((row) => row.groupId.equals('g1'))).get(),
          isEmpty,
        );
      },
    );

    test('skips pending entities and queues resync', () async {
      await seedBase();
      await seedExpense(db, id: 'e-new', description: 'Local edit');
      await seedOutboxRow(
        db,
        scopeKey: 'expense:g1:e1',
        entityType: 'expense',
        entityId: 'e1',
        op: 'update',
        groupId: 'g1',
        baseVersion: 1,
      );
      fakeApi.enqueueResult(
        'groupSnapshot',
        testSnapshotResponse(
          cursor: 30,
          group: testGroupWithMemberships(
            group: testGroupDto(version: 3),
            memberships: <api.GroupMember>[
              testMemberDto(),
              testMemberDto(userId: 'u2', role: 'member'),
            ],
          ),
          expenses: <api.Expense>[
            testExpenseDto(description: 'Server edit', version: 5),
          ],
        ),
      );

      await makeRefresher().refresh('g1');

      final expense = await db.expensesDao.getExpense('e1');
      expect(expense!.description, 'Dinner');
      expect(expense.serverVersion, 1);
      expect(await db.expensesDao.getExpense('e-new'), isNull);
      expect(await readResyncGroupIds(db), ['g1']);
    });
  });
}
