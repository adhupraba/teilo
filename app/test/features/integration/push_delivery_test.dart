import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/api/api.dart' as api;
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/auth/auth_gateway.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/database/providers.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/push/notification_router.dart';
import 'package:teilo/core/push/push_service.dart';
import 'package:teilo/core/sync/connectivity_gateway.dart';
import 'package:teilo/core/sync/notice_controller.dart';
import 'package:teilo/core/sync/sync_controller.dart';
import 'package:teilo/core/sync/sync_state.dart';
import 'package:teilo/features/account/presentation/notification_settings_screen.dart';
import 'package:teilo/features/groups/data/groups_repository.dart';

import '../../app/router_test_helpers.dart';
import '../../core/database/database_test_utils.dart';
import '../../core/sync/sync_test_helpers.dart'
    hide seedExpense, seedGroup, seedMember, seedProfile, seedSettlement;
import '../../support/fake_api.dart';
import '../../support/fake_auth_gateway.dart';
import '../../support/fake_clock.dart';
import '../../support/fake_connectivity.dart';
import '../../support/fake_push_service.dart';
import '../../support/fake_sse_connection.dart';
import '../../support/pump.dart';
import '../account/account_test_helpers.dart';
import '../auth/auth_test_helpers.dart';
import '../groups/groups_test_helpers.dart';

const AuthSession _session = AuthSession(
  userId: 'user-1',
  accessToken: 'access-token-1',
  refreshToken: 'refresh-token-1',
  email: 'alice@example.com',
);

class _RecordingLifecycleSyncController extends SyncController {
  new(this._initial);

  final SyncState _initial;

  final List<AppLifecycleState> states = <AppLifecycleState>[];
  final List<String> calls = <String>[];

  @override
  SyncState build() => _initial;

  @override
  void handleAppLifecycleState(AppLifecycleState lifecycleState) {
    states.add(lifecycleState);
  }

  @override
  Future<void> kick() async {
    calls.add('kick');
  }

  @override
  Future<void> syncNow() async {
    calls.add('syncNow');
  }
}

class _GatedPutApi extends FakeApi {
  final Completer<void> putStarted = Completer<void>();
  final Completer<void> putRelease = Completer<void>();

  @override
  Future<api.Device> putDevice(
    String installationId,
    api.RegisterDeviceRequest request, {
    api.IdempotencyKey? idempotencyKey,
    api.MutationContext? context,
  }) async {
    if (!putStarted.isCompleted) {
      putStarted.complete();
    }
    await putRelease.future;
    return await super.putDevice(
      installationId,
      request,
      idempotencyKey: idempotencyKey,
      context: context,
    );
  }
}

api.Device _device({String token = 'fcm-token-1'}) {
  return api.Device(
    id: 'install-1',
    userId: 'user-1',
    platform: 'ios',
    pushToken: token,
    createdAt: DateTime.utc(2026, 12, 19),
    updatedAt: DateTime.utc(2026, 12, 19),
  );
}

Future<void> _pumpUntil(
  WidgetTester tester,
  bool Function() condition, {
  String? reason,
}) async {
  for (var i = 0; i < 300 && !condition(); i++) {
    await tester.pump(const Duration(milliseconds: 5));
  }
  await tester.pumpAndSettle();
  expect(condition(), isTrue, reason: reason ?? 'condition did not settle');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CurrencyCatalog catalog;
  setUpAll(() async {
    catalog = await CurrencyCatalog.fromAsset();
  });

  group('Push delivery app wiring', () {
    testWidgets(
      'cold start initializes push without permission prompt; first group '
      'create prompts once',
      (tester) async {
        final db = openGroupsTestDb();
        await seedAccountProfile(db);
        final push = FakePushService();
        addTearDown(push.dispose);

        final harness = await pumpTeiloRouter(
          tester,
          authState: const AuthState.signedIn('user-1'),
          bootState: const BootState.readyAuthenticated(testAuthUser),
          database: db,
          pushService: push,
          reducedMotion: true,
        );
        await tester.pumpAndSettle();

        expect(push.initializeCalls, greaterThanOrEqualTo(1));
        expect(push.requestPermissionCalls, 0);
        expect(
          await db.localMetaDao.get(LocalMetaKeys.pushPromptRequested),
          isNull,
        );

        final repository = harness.container.read(groupsRepositoryProvider);
        await repository.createGroup(
          const api.CreateGroupRequest(
            id: 'g-new',
            name: 'Porto Spring',
            currency: 'EUR',
            icon: '',
            color: 1,
            simplifyDebts: true,
          ),
        );
        await _pumpUntil(tester, () => push.requestPermissionCalls == 1);
        expect(
          await db.localMetaDao.get(LocalMetaKeys.pushPromptRequested),
          'true',
        );

        await repository.createGroup(
          const api.CreateGroupRequest(
            id: 'g-new-2',
            name: 'Second Group',
            currency: 'EUR',
            icon: '',
            color: 1,
            simplifyDebts: true,
          ),
        );
        await tester.pumpAndSettle();
        expect(push.requestPermissionCalls, 1);
      },
    );

    testWidgets('foreground push shows the in-app banner and kicks sync; taps '
        'deep-link after sync', (tester) async {
      final db = openGroupsTestDb();
      await seedProfile(db, id: 'bob', displayName: 'Bob');
      await seedGroup(db, id: 'g1', name: 'Lisbon Weekend');
      await seedMember(db, groupId: 'g1', userId: 'user-1', role: 'owner');
      await seedMember(db, groupId: 'g1', userId: 'bob');
      await seedExpense(
        db,
        id: 'e1',
        groupId: 'g1',
        description: 'Dinner at Time Out Market',
        amountMinor: 4500,
        payers: const <String, int>{'user-1': 4500},
        splits: const <String, int>{'user-1': 2250, 'bob': 2250},
      );
      await seedGroup(db, id: 'g-left', name: 'Barcelona 2025');
      await seedMember(
        db,
        groupId: 'g-left',
        userId: 'user-1',
        leftAt: DateTime.utc(2026, 12, 18),
      );
      final push = FakePushService();
      addTearDown(push.dispose);
      final sync = _RecordingLifecycleSyncController(const SyncState());

      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedIn('user-1'),
        bootState: const BootState.readyAuthenticated(testAuthUser),
        database: db,
        syncController: sync,
        pushService: push,
        reducedMotion: true,
      );
      harness.router.go('/groups');
      await tester.pumpAndSettle();

      push.emitForeground(
        const PushMessage(
          data: <String, String>{
            'type': 'expense_added',
            'group_id': 'g1',
            'expense_id': 'e1',
            'actor_id': 'bob',
          },
          title: 'Lisbon Weekend',
          body: 'Bob added Dinner at Time Out Market · €45.00',
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('in-app-banner')), findsOneWidget);
      expect(find.text('Bob · Lisbon Weekend'), findsOneWidget);
      expect(
        find.text('Bob added Dinner at Time Out Market · €45.00'),
        findsOneWidget,
      );
      expect(sync.calls, contains('kick'));

      push.emitTap(
        const PushMessage(
          data: <String, String>{
            'type': 'settlement_recorded',
            'group_id': 'g1',
            'settlement_id': 's1',
          },
        ),
      );
      await _pumpUntil(tester, () => harness.path == '/groups/g1/payments');
      expect(sync.calls, contains('syncNow'));

      push.emitTap(
        const PushMessage(
          data: <String, String>{
            'type': 'expense_added',
            'group_id': 'g-left',
            'expense_id': 'e1',
          },
        ),
      );
      await _pumpUntil(
        tester,
        () => harness.path == '/account/left-groups/g-left',
      );
      expect(
        harness.container.read(noticeControllerProvider).current,
        const LeftGroupNotice(groupId: 'g-left'),
      );
      harness.container.read(noticeControllerProvider.notifier).clear();

      push.emitTap(
        const PushMessage(
          data: <String, String>{
            'type': 'expense_added',
            'group_id': 'missing',
            'expense_id': 'e1',
          },
        ),
      );
      await _pumpUntil(tester, () => harness.path == '/groups');
      expect(
        harness.container.read(noticeControllerProvider).current,
        const NotificationTargetUnavailableNotice(),
      );
    });

    testWidgets(
      'sign-out disposes the notification router and cancels push listeners',
      (tester) async {
        final db = openGroupsTestDb();
        await seedAccountProfile(db);
        final push = FakePushService();
        addTearDown(push.dispose);
        final sync = _RecordingLifecycleSyncController(const SyncState());
        final harness = await pumpTeiloRouter(
          tester,
          authState: const AuthState.signedIn('user-1'),
          bootState: const BootState.readyAuthenticated(testAuthUser),
          database: db,
          syncController: sync,
          pushService: push,
          reducedMotion: true,
        );
        await tester.pumpAndSettle();

        final router = harness.container.read(notificationRouterProvider);
        expect(router.isDisposed, isFalse);
        expect(push.hasForegroundListener, isTrue);
        expect(push.hasTappedListener, isTrue);
        expect(push.hasTokenRefreshListener, isTrue);

        harness.auth.emit(const AuthState.signedOut());
        harness.boot.emit(const BootState.readySignedOut());
        await tester.pumpAndSettle();

        expect(router.isDisposed, isTrue);
        expect(push.hasForegroundListener, isFalse);
        expect(push.hasTappedListener, isFalse);
        expect(push.hasTokenRefreshListener, isFalse);
      },
    );

    testWidgets(
      'foreground banner renders at 200% text scale under reduced motion',
      (tester) async {
        final db = openGroupsTestDb();
        await seedGroup(db, id: 'g1', name: 'Lisbon Weekend');
        await seedMember(db, groupId: 'g1', userId: 'user-1', role: 'owner');
        final push = FakePushService();
        addTearDown(push.dispose);
        final sync = _RecordingLifecycleSyncController(const SyncState());

        await pumpTeiloRouter(
          tester,
          authState: const AuthState.signedIn('user-1'),
          bootState: const BootState.readyAuthenticated(testAuthUser),
          database: db,
          syncController: sync,
          pushService: push,
          reducedMotion: true,
          textScale: 2,
        );
        push.emitForeground(
          const PushMessage(
            data: <String, String>{
              'type': 'settlement_recorded',
              'group_id': 'g1',
              'settlement_id': 's1',
            },
            title: 'Lisbon Weekend',
            body: 'Bob recorded a payment · €45.00',
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('in-app-banner')), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'root AppLifecycleListener forwards paused/resumed states to SyncController',
      (tester) async {
        final db = openGroupsTestDb();
        final push = FakePushService(initializeResult: false, enabled: false);
        addTearDown(push.dispose);
        final sync = _RecordingLifecycleSyncController(const SyncState());
        await pumpTeiloRouter(
          tester,
          authState: const AuthState.signedIn('user-1'),
          bootState: const BootState.readyAuthenticated(testAuthUser),
          database: db,
          syncController: sync,
          pushService: push,
        );

        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        expect(sync.states, contains(AppLifecycleState.paused));

        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        expect(sync.states.last, AppLifecycleState.resumed);
      },
    );

    testWidgets(
      'Notification settings uses the production push permission status reader',
      (tester) async {
        final db = openGroupsTestDb();
        addTearDown(db.close);
        await seedAccountProfile(db);
        final push = FakePushService(
          permissionStatusResult: PushPermissionStatus.denied,
        );
        addTearDown(push.dispose);
        var opened = 0;
        final container = ProviderContainer(
          overrides: <Override>[
            appDatabaseProvider.overrideWithValue(db),
            noticeOverlayHostedProvider.overrideWithValue(false),
            pushServiceProvider.overrideWithValue(push),
            systemSettingsOpenerProvider.overrideWithValue(() async {
              opened++;
              return true;
            }),
            currencyCatalogProvider.overrideWith((ref) => catalog),
            syncUserIdProvider.overrideWith((ref) => 'user-1'),
            syncClockProvider.overrideWithValue(testGroupsClock()),
            syncControllerProvider.overrideWith(
              () => TestSyncController(const SyncState()),
            ),
          ],
        );
        addTearDown(() async {
          await tester.pumpWidget(const SizedBox.shrink());
          container.dispose();
        });
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const TeiloTestHost(
              reducedMotion: true,
              child: NotificationSettingsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(push.permissionStatusCalls, 1);
        expect(
          find.byKey(const Key('notifications-permission-denied')),
          findsOneWidget,
        );
        final open = find.byKey(const Key('notifications-open-settings'));
        await tester.ensureVisible(open);
        await tester.tap(open);
        await tester.pumpAndSettle();
        expect(opened, 1);
      },
    );

    testWidgets(
      'token refresh re-registers and sign-out unregisters once best effort',
      (tester) async {
        final push = FakePushService(token: 'fcm-token-1');
        addTearDown(push.dispose);
        final fakeApi = FakeApi()
          ..enqueueResult('putDevice', _device())
          ..enqueueResult('putDevice', _device(token: 'fcm-token-2'));
        final unregisters =
            <({String baseUrl, String installationId, String accessToken})>[];

        final harness = await AuthHarness.start(
          initialGateway: FakeAuthGateway(restoredSession: _session),
          apiClientFactory: (baseUrl, tokenProvider, onSignOut) => fakeApi,
          bootstrapRunner: () async {},
          pushService: push,
          deviceUnregisterer:
              ({
                required baseUrl,
                required installationId,
                required accessToken,
              }) async {
                unregisters.add((
                  baseUrl: baseUrl,
                  installationId: installationId,
                  accessToken: accessToken,
                ));
              },
        );
        await tester.runAsync(() async {
          await harness.db.localMetaDao.set(
            LocalMetaKeys.installationId,
            'install-1',
          );
          await harness.db.localMetaDao.set(
            LocalMetaKeys.serverUrl,
            'https://api.example.com',
          );
          await seedAccountProfile(harness.db);
        });

        await harness.pumpApp(tester, route: '/groups');
        await tester.pumpAndSettle();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pumpAndSettle();

        final puts = fakeApi.calls
            .where((call) => call.operation == 'putDevice')
            .toList();
        expect(puts, hasLength(1));
        expect(puts.single.path, '/v1/devices/install-1');
        final firstBody = puts.single.body! as api.RegisterDeviceRequest;
        expect(firstBody.platform, 'ios');
        expect(firstBody.pushToken, 'fcm-token-1');

        push.emitTokenRefresh('fcm-token-2');
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pumpAndSettle();
        final refreshPuts = fakeApi.calls
            .where((call) => call.operation == 'putDevice')
            .toList();
        expect(refreshPuts, hasLength(2));
        expect(
          (refreshPuts.last.body! as api.RegisterDeviceRequest).pushToken,
          'fcm-token-2',
        );

        await tester.runAsync(() async {
          await harness.container
              .read(authControllerProvider.notifier)
              .signOut(discardPending: true);
          await Future<void>.delayed(const Duration(milliseconds: 20));
        });
        await tester.pumpAndSettle();

        expect(
          harness.container.read(authControllerProvider),
          const AuthState.signedOut(),
        );
        expect(unregisters, hasLength(1));
        expect(unregisters.single.installationId, 'install-1');
        expect(unregisters.single.baseUrl, 'https://api.example.com');
        expect(unregisters.single.accessToken, 'access-token-1');
        expect(
          fakeApi.calls.where((call) => call.operation == 'deleteDevice'),
          isEmpty,
        );
      },
    );

    testWidgets(
      'late PUT after real sign-out compensates with captured bearer token',
      (tester) async {
        final push = FakePushService(token: 'fcm-token-1');
        addTearDown(push.dispose);
        final gatedApi = _GatedPutApi()..enqueueResult('putDevice', _device());
        final unregisters =
            <({String baseUrl, String installationId, String accessToken})>[];

        final harness = await AuthHarness.start(
          initialGateway: FakeAuthGateway(restoredSession: _session),
          apiClientFactory: (baseUrl, tokenProvider, onSignOut) => gatedApi,
          bootstrapRunner: () async {},
          pushService: push,
          deviceUnregisterer:
              ({
                required baseUrl,
                required installationId,
                required accessToken,
              }) async {
                unregisters.add((
                  baseUrl: baseUrl,
                  installationId: installationId,
                  accessToken: accessToken,
                ));
              },
        );
        await tester.runAsync(() async {
          await harness.db.localMetaDao.set(
            LocalMetaKeys.installationId,
            'install-1',
          );
          await harness.db.localMetaDao.set(
            LocalMetaKeys.serverUrl,
            'https://api.example.com',
          );
          await seedAccountProfile(harness.db);
        });

        await harness.pumpApp(tester, route: '/groups');
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          for (var i = 0; i < 200 && !gatedApi.putStarted.isCompleted; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 5));
          }
        });
        expect(gatedApi.putStarted.isCompleted, isTrue);
        expect(unregisters, isEmpty);

        await tester.runAsync(() async {
          await harness.container
              .read(authControllerProvider.notifier)
              .signOut(discardPending: true);
          await Future<void>.delayed(const Duration(milliseconds: 20));
        });
        await tester.pumpAndSettle();
        expect(unregisters, hasLength(1));
        expect(unregisters.single.accessToken, 'access-token-1');

        await tester.runAsync(() async {
          gatedApi.putRelease.complete();
          for (var i = 0; i < 200 && unregisters.length < 2; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 5));
          }
        });
        await tester.pumpAndSettle();

        expect(unregisters, hasLength(2));
        for (final unregister in unregisters) {
          expect(unregister.baseUrl, 'https://api.example.com');
          expect(unregister.installationId, 'install-1');
          expect(unregister.accessToken, 'access-token-1');
        }
        expect(
          gatedApi.calls.where((call) => call.operation == 'putDevice'),
          hasLength(1),
        );
        expect(
          gatedApi.calls.where((call) => call.operation == 'deleteDevice'),
          isEmpty,
        );
      },
    );
  });

  group('Sync lifecycle wiring', () {
    test('connectivity regained syncs; background stops SSE/fallback and resume reconnects', () async {
      final db = openTestDatabase();
      addTearDown(db.close);
      final clock = FakeClock(initialTime: testNow);
      final connectivity = FakeConnectivity();
      addTearDown(connectivity.dispose);
      final fakeApi = FakeApi();
      final firstSse = FakeSseConnection();
      addTearDown(firstSse.dispose);
      final secondSse = FakeSseConnection();
      addTearDown(secondSse.dispose);
      final refresher = FakeGroupSnapshotRefresher();
      final container = ProviderContainer(
        overrides: <Override>[
          appDatabaseProvider.overrideWithValue(db),
          syncClockProvider.overrideWithValue(clock),
          syncTimersProvider.overrideWithValue(clock.timers),
          connectivityGatewayProvider.overrideWithValue(connectivity),
          syncAuthStateProvider.overrideWithValue(
            const AuthState.signedIn('u1'),
          ),
          syncApiClientProvider.overrideWithValue(fakeApi),
          syncSseConnectionProvider.overrideWithValue(firstSse),
          syncSseConnectionFactoryProvider.overrideWithValue(
            (client) => secondSse,
          ),
          groupSnapshotRefresherProvider.overrideWithValue(refresher),
        ],
      );
      addTearDown(container.dispose);
      final controller = container.read(syncControllerProvider.notifier);
      fakeApi.enqueueResult(
        'bootstrap',
        testBootstrapResponse(cursor: 0, me: testProfile()),
      );
      await controller.ensureBootstrapped();
      await pumpEventQueue();
      fakeApi.calls.clear();
      expect(firstSse.started, isTrue);
      expect(clock.timers.activeTimerCount, greaterThan(0));

      fakeApi.enqueueResult(
        'pullSync',
        const api.SyncPullResponse(
          cursor: 1,
          hasMore: false,
          changes: <api.SyncChange>[],
        ),
      );
      connectivity.emitOffline();
      await pumpEventQueue();
      connectivity.emitOnline();
      for (var i = 0; i < 100 && fakeApi.calls.isEmpty; i++) {
        await pumpEventQueue(times: 1);
      }
      expect(
        fakeApi.calls.where((call) => call.operation == 'pullSync'),
        hasLength(1),
      );

      controller.handleAppLifecycleState(AppLifecycleState.paused);
      await pumpEventQueue();
      expect(firstSse.disposed, isTrue);
      expect(clock.timers.activeTimerCount, 0);

      clock.advance(const Duration(seconds: 65));
      await pumpEventQueue();
      expect(
        fakeApi.calls.where((call) => call.operation == 'pullSync'),
        hasLength(1),
      );

      fakeApi.enqueueResult(
        'pullSync',
        const api.SyncPullResponse(
          cursor: 2,
          hasMore: false,
          changes: <api.SyncChange>[],
        ),
      );
      controller.handleAppLifecycleState(AppLifecycleState.resumed);
      for (var i = 0; i < 100 && !secondSse.started; i++) {
        await pumpEventQueue(times: 1);
      }
      for (var i = 0; i < 100; i++) {
        if (fakeApi.calls
                .where((call) => call.operation == 'pullSync')
                .length >=
            2) {
          break;
        }
        await pumpEventQueue(times: 1);
      }
      await pumpEventQueue();
      expect(secondSse.started, isTrue);
      expect(
        fakeApi.calls.where((call) => call.operation == 'pullSync'),
        hasLength(2),
      );
    });
  });
}
