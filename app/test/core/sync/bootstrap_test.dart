import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teilo/core/api/api.dart' as api;
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/auth/auth_gateway.dart';
import 'package:teilo/core/auth/secure_session_store.dart';
import 'package:teilo/core/auth/supabase_auth_gateway.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/core/config/config_repository.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/database/providers.dart';
import 'package:teilo/core/sync/bootstrap_engine.dart';
import 'package:teilo/core/sync/connectivity_gateway.dart';
import 'package:teilo/core/sync/sync_controller.dart';

import '../../support/fake_api.dart';
import '../../support/fake_auth_gateway.dart';
import '../../support/fake_clock.dart';
import '../../support/fake_connectivity.dart';
import '../../support/fake_secure_storage.dart';
import '../../support/fake_sse_connection.dart';
import '../api/test_helpers.dart';
import '../config/test_config_fixtures.dart';
import '../database/database_test_utils.dart';
import 'sync_test_helpers.dart';

const AuthSession _session = AuthSession(
  userId: 'u1',
  accessToken: 'access-token-1',
  refreshToken: 'refresh-token-1',
  email: 'u1@example.com',
);

api.BootstrapResponse _populatedBootstrap({int cursor = 42}) {
  return testBootstrapResponse(
    cursor: cursor,
    me: testProfile(),
    groups: <api.GroupWithMemberships>[
      testGroupWithMemberships(
        group: testGroupDto(name: 'Populated', version: 2),
        memberships: <api.GroupMember>[
          testMemberDto(),
          testMemberDto(userId: 'u2', role: 'member'),
        ],
      ),
    ],
    profiles: <api.PublicProfile>[
      testPublicProfile(id: 'u1', displayName: 'Ava Public'),
      testPublicProfile(),
    ],
    expenses: <api.Expense>[testExpenseDto()],
    settlements: <api.Settlement>[testSettlementDto()],
    comments: <api.Comment>[testCommentDto()],
    activity: <api.Activity>[testActivityDto()],
  );
}

Future<void> _seedOldLocalData(AppDatabase db) async {
  await seedProfile(db, displayName: 'Old');
  await db.profilesDao.upsertProfile(
    ProfilesCompanion.insert(
      id: 'u1',
      email: 'u1@example.com',
      displayName: 'Old',
      avatarColor: 2,
      locale: 'en',
      notificationPrefs: '{"stale":true}',
      serverVersion: 1,
      updatedAt: testNow,
    ),
  );
  await seedGroup(db, id: 'g-old', name: 'Old group');
  await seedMember(db, groupId: 'g-old');
  await seedExpense(db, id: 'e-old', groupId: 'g-old');
  await seedOutboxRow(
    db,
    scopeKey: 'group:g-old',
    entityType: 'group',
    entityId: 'g-old',
    op: 'update',
    groupId: 'g-old',
  );
  await db.localMetaDao.set(LocalMetaKeys.serverUrl, 'https://self.example');
  await db.localMetaDao.set(LocalMetaKeys.installationId, 'install-1');
  await db.localMetaDao.set(
    LocalMetaKeys.cachedConfigServerUrl,
    'https://self.example',
  );
  await db.localMetaDao.set(LocalMetaKeys.pushPromptRequested, 'true');
  await db.localMetaDao.set(LocalMetaKeys.cursor, '7');
  await db.localMetaDao.set(LocalMetaKeys.userId, 'old-user');
  await db.localMetaDao.set(LocalMetaKeys.bootstrapDone, 'true');
  await db.localMetaDao.set(LocalMetaKeys.resyncGroupIds, '["g-old"]');
  await db.configDao.save(json: '{"cached":true}', fetchedAt: testNow);
}

void main() {
  late AppDatabase db;
  late FakeClock clock;
  late FakeApi fakeApi;

  setUp(() {
    db = openTestDatabase();
    clock = FakeClock(initialTime: testNow);
    fakeApi = FakeApi();
  });

  tearDown(() async {
    await db.close();
  });

  BootstrapEngine makeEngine({String userId = 'u1'}) {
    return BootstrapEngine(db: db, api: fakeApi, userId: userId);
  }

  group('BootstrapEngine populated', () {
    test(
      'populates entities, cursor, marker and preserves device meta',
      () async {
        await _seedOldLocalData(db);
        fakeApi.enqueueResult('bootstrap', _populatedBootstrap());

        await makeEngine().ensureBootstrapped();

        expect(fakeApi.calls.map((call) => call.operation), ['bootstrap']);
        expect(await db.localMetaDao.get(LocalMetaKeys.cursor), '42');
        expect(await db.localMetaDao.get(LocalMetaKeys.userId), 'u1');
        expect(await db.localMetaDao.get(LocalMetaKeys.bootstrapDone), 'true');

        // Device metadata and cached config survive.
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
        expect(await db.outboxDao.getAll(), isEmpty);

        // Old rows replaced with server state.
        final groups = await db.select(db.groups).get();
        expect(groups.map((row) => row.id), ['g1']);
        expect(groups.single.name, 'Populated');
        expect(await db.groupMembersDao.getMember('g1', 'u1'), isNotNull);
        expect(await db.groupMembersDao.getMember('g1', 'u2'), isNotNull);
        expect(await db.expensesDao.getExpense('e1'), isNotNull);
        expect(await db.expensesDao.getPayers('e1'), hasLength(1));
        expect(await db.expensesDao.getSplits('e1'), hasLength(1));
        expect(await db.settlementsDao.getSettlements('g1'), hasLength(1));
        expect(await db.commentsDao.getComments('g1'), hasLength(1));
        expect(await db.activitiesDao.getActivities('g1'), hasLength(1));

        // Self profile has server email + prefs; co-member has empty email.
        final me = await db.profilesDao.getProfile('u1');
        expect(me, isNotNull);
        expect(me!.email, 'u1@example.com');
        expect(me.displayName, 'Ava');
        expect(jsonDecode(me.notificationPrefs), testPrefs.toJson());
        final other = await db.profilesDao.getProfile('u2');
        expect(other, isNotNull);
        expect(other!.email, '');
        expect(other.notificationPrefs, '{}');
      },
    );

    test(
      'always uses server me notification preferences on bootstrap',
      () async {
        await seedProfile(db);
        await db.profilesDao.upsertProfile(
          ProfilesCompanion.insert(
            id: 'u1',
            email: 'u1@example.com',
            displayName: 'Local',
            avatarColor: 2,
            locale: 'en',
            notificationPrefs: '{"expense_added":false}',
            serverVersion: 9,
            updatedAt: testNow,
          ),
        );
        fakeApi.enqueueResult(
          'bootstrap',
          testBootstrapResponse(me: testProfile(version: 4)),
        );

        await makeEngine().ensureBootstrapped();

        final me = await db.profilesDao.getProfile('u1');
        expect(jsonDecode(me!.notificationPrefs), testPrefs.toJson());
        expect(me.serverVersion, 4);
      },
    );

    test(
      'empty bootstrap sets marker and cursor with only self profile',
      () async {
        fakeApi.enqueueResult(
          'bootstrap',
          testBootstrapResponse(cursor: 0, me: testProfile()),
        );

        await makeEngine().ensureBootstrapped();

        expect(await db.localMetaDao.get(LocalMetaKeys.bootstrapDone), 'true');
        expect(await db.localMetaDao.get(LocalMetaKeys.cursor), '0');
        expect(await db.select(db.groups).get(), isEmpty);
        expect(await db.select(db.expenses).get(), isEmpty);
        expect(await db.profilesDao.getProfile('u1'), isNotNull);
      },
    );
  });

  group('BootstrapEngine failures and restarts', () {
    test('fetch failure leaves existing local state untouched', () async {
      await seedProfile(db);
      await seedGroup(db, id: 'g-old');
      await seedOutboxRow(
        db,
        scopeKey: 'group:g-old',
        entityType: 'group',
        entityId: 'g-old',
        op: 'update',
        groupId: 'g-old',
      );
      await db.localMetaDao.set(
        LocalMetaKeys.serverUrl,
        'https://self.example',
      );
      await db.localMetaDao.set(LocalMetaKeys.cursor, '7');
      await db.localMetaDao.set(LocalMetaKeys.bootstrapDone, 'true');
      await db.localMetaDao.set(LocalMetaKeys.userId, 'old-user');
      fakeApi.enqueueError('bootstrap', const api.NetworkFailure());

      await expectLater(
        makeEngine().ensureBootstrapped(),
        throwsA(isA<api.NetworkFailure>()),
      );

      expect((await db.groupsDao.getActiveGroups()).single.id, 'g-old');
      expect(await db.outboxDao.getAll(), hasLength(1));
      expect(await db.localMetaDao.get(LocalMetaKeys.cursor), '7');
      expect(await db.localMetaDao.get(LocalMetaKeys.bootstrapDone), 'true');
      expect(
        await db.localMetaDao.get(LocalMetaKeys.serverUrl),
        'https://self.example',
      );
    });

    test('transaction failure mid-apply rolls back all changes', () async {
      await seedProfile(db);
      await seedGroup(db, id: 'g-old');
      await seedOutboxRow(
        db,
        scopeKey: 'group:g-old',
        entityType: 'group',
        entityId: 'g-old',
        op: 'update',
        groupId: 'g-old',
      );
      await db.localMetaDao.set(LocalMetaKeys.cursor, '7');
      await db.localMetaDao.set(LocalMetaKeys.userId, 'u1');
      await db.customStatement(
        'CREATE TRIGGER fail_expenses BEFORE INSERT ON expenses '
        "BEGIN SELECT RAISE(ABORT, 'boom'); END;",
      );
      fakeApi.enqueueResult('bootstrap', _populatedBootstrap());

      await expectLater(
        makeEngine().ensureBootstrapped(),
        throwsA(isA<Object>()),
      );

      expect((await db.groupsDao.getActiveGroups()).single.id, 'g-old');
      expect(await db.expensesDao.getExpense('e1'), isNull);
      expect(await db.outboxDao.getAll(), hasLength(1));
      expect(await db.localMetaDao.get(LocalMetaKeys.cursor), '7');
      expect(await db.localMetaDao.get(LocalMetaKeys.bootstrapDone), isNull);
    });

    test('restart with same user and marker skips fetch', () async {
      fakeApi.enqueueResult('bootstrap', _populatedBootstrap());
      await makeEngine().ensureBootstrapped();
      fakeApi.calls.clear();

      await makeEngine().ensureBootstrapped();

      expect(fakeApi.calls, isEmpty);
      expect((await db.groupsDao.getActiveGroups()).single.id, 'g1');
      expect(await db.localMetaDao.get(LocalMetaKeys.cursor), '42');
    });

    test('absent cursor triggers bootstrap again', () async {
      fakeApi.enqueueResult('bootstrap', _populatedBootstrap());
      await makeEngine().ensureBootstrapped();
      await db.localMetaDao.remove(LocalMetaKeys.cursor);
      fakeApi.calls.clear();
      fakeApi.enqueueResult(
        'bootstrap',
        testBootstrapResponse(cursor: 99, me: testProfile()),
      );

      await makeEngine().ensureBootstrapped();

      expect(fakeApi.calls.map((call) => call.operation), ['bootstrap']);
      expect(await db.localMetaDao.get(LocalMetaKeys.cursor), '99');
      expect(await db.select(db.groups).get(), isEmpty);
    });

    test('user switch wipes old rows and bootstraps new user', () async {
      await db.localMetaDao.set(
        LocalMetaKeys.serverUrl,
        'https://self.example',
      );
      await db.localMetaDao.set(LocalMetaKeys.installationId, 'install-1');
      await db.localMetaDao.set(LocalMetaKeys.cursor, '42');
      await db.localMetaDao.set(LocalMetaKeys.userId, 'u1');
      await db.localMetaDao.set(LocalMetaKeys.bootstrapDone, 'true');
      await seedProfile(db);
      await seedGroup(db, id: 'g-old');
      await seedOutboxRow(
        db,
        scopeKey: 'group:g-old',
        entityType: 'group',
        entityId: 'g-old',
        op: 'update',
        groupId: 'g-old',
      );
      fakeApi.enqueueResult(
        'bootstrap',
        testBootstrapResponse(
          cursor: 100,
          me: testProfile(id: 'u2'),
          groups: <api.GroupWithMemberships>[
            testGroupWithMemberships(
              group: testGroupDto(id: 'g2', name: 'New', createdBy: 'u2'),
              memberships: <api.GroupMember>[
                testMemberDto(groupId: 'g2', userId: 'u2'),
              ],
            ),
          ],
        ),
      );

      await makeEngine(userId: 'u2').ensureBootstrapped();

      expect((await db.groupsDao.getActiveGroups()).single.id, 'g2');
      expect(await db.expensesDao.getExpense('e-old'), isNull);
      expect(await db.profilesDao.getProfile('u1'), isNull);
      expect(await db.outboxDao.getAll(), isEmpty);
      expect(await db.localMetaDao.get(LocalMetaKeys.userId), 'u2');
      expect(await db.localMetaDao.get(LocalMetaKeys.cursor), '100');
      expect(
        await db.localMetaDao.get(LocalMetaKeys.serverUrl),
        'https://self.example',
      );
      expect(
        await db.localMetaDao.get(LocalMetaKeys.installationId),
        'install-1',
      );
    });
  });

  group('Boot gating', () {
    test(
      'signed-in boot awaits default bootstrap runner before ready',
      () async {
        final adapter = TestApiAdapter();
        final dio = Dio()..httpClientAdapter = adapter;
        final repository = ConfigRepository(
          configDao: db.configDao,
          localMetaDao: db.localMetaDao,
          dio: dio,
          clock: clock,
        );
        final store = SecureSessionStore(storage: InMemorySecureStorage());
        final gatedApi = _GatedBootstrapApi();
        final fakeConnectivity = FakeConnectivity();
        final fakeSse = FakeSseConnection();
        adapter.enqueueJson(validConfigJson());
        final factory = FakeAuthGatewayFactory(
          builder: (_) => FakeAuthGateway(restoredSession: _session),
        );
        gatedApi.enqueueResult('bootstrap', _populatedBootstrap());
        final container = ProviderContainer(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            configRepositoryProvider.overrideWithValue(repository),
            secureSessionStoreProvider.overrideWithValue(store),
            authGatewayFactoryProvider.overrideWithValue(factory),
            apiBaseUrlProvider.overrideWithValue(apiBaseUrl),
            apiClientFactoryProvider.overrideWithValue(
              (baseUrl, tokenProvider, onSignOut) => gatedApi,
            ),
            deviceUnregistererProvider.overrideWithValue(
              ({
                required baseUrl,
                required installationId,
                required accessToken,
              }) async {},
            ),
            connectivityGatewayProvider.overrideWithValue(fakeConnectivity),
            syncClockProvider.overrideWithValue(clock),
            syncTimersProvider.overrideWithValue(clock.timers),
            syncSseConnectionProvider.overrideWithValue(fakeSse),
          ],
        );
        addTearDown(container.dispose);
        addTearDown(fakeConnectivity.dispose);
        addTearDown(fakeSse.dispose);

        final boot = container.read(bootControllerProvider.notifier).boot();
        await gatedApi.started.future;

        expect(
          container.read(bootControllerProvider),
          const BootState.loading(),
        );
        expect(await db.select(db.groups).get(), isEmpty);

        gatedApi.release.complete();
        await boot;

        final state = container.read(bootControllerProvider);
        expect(state, isA<BootReadyAuthenticated>());
        expect((state as BootReadyAuthenticated).user.userId, 'u1');
        expect(await db.localMetaDao.get(LocalMetaKeys.bootstrapDone), 'true');
        expect(await db.localMetaDao.get(LocalMetaKeys.cursor), '42');
        expect((await db.groupsDao.getActiveGroups()).single.id, 'g1');
      },
    );
  });
}

class _GatedBootstrapApi extends FakeApi {
  final Completer<void> started = Completer<void>();
  final Completer<void> release = Completer<void>();

  @override
  Future<api.BootstrapResponse> bootstrap() async {
    if (!started.isCompleted) {
      started.complete();
    }
    await release.future;
    final result = await super.bootstrap();
    return result;
  }
}
