// Harness setup helpers read linearly; cascades would reduce clarity.
// ignore_for_file: cascade_invocations
import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teilo/core/api/api.dart' as api;
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/database/providers.dart';
import 'package:teilo/core/sync/connectivity_gateway.dart';
import 'package:teilo/core/sync/group_snapshot_refresher.dart';
import 'package:teilo/core/sync/sync_controller.dart';
import 'package:teilo/core/sync/sync_state.dart';

import '../../support/fake_api.dart';
import '../../support/fake_clock.dart';
import '../../support/fake_connectivity.dart';
import '../../support/fake_sse_connection.dart';
import '../database/database_test_utils.dart';
import 'sync_test_helpers.dart';

final class _Harness {
  new({
    FakeSseConnection? sse,
    FakeApi? fakeApi,
    FakeGroupSnapshotRefresher? refresher,
    bool initialOnline = true,
  }) : sse = sse ?? FakeSseConnection(),
       fakeApi = fakeApi ?? FakeApi(),
       refresher = refresher ?? FakeGroupSnapshotRefresher(),
       connectivity = FakeConnectivity(initialOnline: initialOnline);

  final AppDatabase db = openTestDatabase();
  final FakeClock clock = FakeClock(initialTime: testNow);
  final FakeSseConnection sse;
  final FakeApi fakeApi;
  final FakeGroupSnapshotRefresher refresher;
  final FakeConnectivity connectivity;

  ProviderContainer? _container;
  var _containerDisposed = false;
  var _closed = false;

  ProviderContainer get container => _container!;

  SyncState get state => container.read(syncControllerProvider);

  SyncController get controller =>
      container.read(syncControllerProvider.notifier);

  int get pullCalls =>
      fakeApi.calls.where((call) => call.operation == 'pullSync').length;

  int get bootstrapCalls =>
      fakeApi.calls.where((call) => call.operation == 'bootstrap').length;

  Future<void> build({bool bootstrapped = true}) async {
    _container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        syncClockProvider.overrideWithValue(clock),
        syncTimersProvider.overrideWithValue(clock.timers),
        connectivityGatewayProvider.overrideWithValue(connectivity),
        syncAuthStateProvider.overrideWithValue(const AuthSignedIn('u1')),
        syncApiClientProvider.overrideWithValue(fakeApi),
        syncSseConnectionProvider.overrideWithValue(sse),
        groupSnapshotRefresherProvider.overrideWithValue(refresher),
      ],
    );
    controller;
    if (bootstrapped) {
      fakeApi.enqueueResult(
        'bootstrap',
        testBootstrapResponse(cursor: 0, me: testProfile()),
      );
      await controller.ensureBootstrapped();
      fakeApi.calls.clear();
    }
    await _flush();
  }

  void queuePull({int cursor = 1}) {
    fakeApi.enqueueResult(
      'pullSync',
      api.SyncPullResponse(
        cursor: cursor,
        hasMore: false,
        changes: const <api.SyncChange>[],
      ),
    );
  }

  void disposeContainer() {
    if (_containerDisposed) {
      return;
    }
    _containerDisposed = true;
    _container?.dispose();
  }

  Future<void> close() async {
    if (_closed) {
      return;
    }
    _closed = true;
    disposeContainer();
    await db.close();
    if (!connectivity.disposed) {
      await connectivity.dispose();
    }
    if (!sse.disposed) {
      await sse.dispose();
    }
  }
}

Future<void> _flush() => pumpEventQueue();

Future<void> _waitFor(bool Function() condition) async {
  for (var i = 0; i < 200 && !condition(); i++) {
    await pumpEventQueue(times: 1);
  }
  await _flush();
  expect(condition(), isTrue, reason: 'condition did not become true');
}

class _GatedPullFakeApi extends FakeApi {
  final Completer<void> started = Completer<void>();
  final Completer<void> release = Completer<void>();
  int pullCalls = 0;

  @override
  Future<api.SyncPullResponse> pullSync([
    int cursor = 0,
    int limit = 500,
  ]) async {
    pullCalls++;
    if (pullCalls == 1) {
      if (!started.isCompleted) {
        started.complete();
      }
      await release.future;
    }
    final result = await super.pullSync(cursor, limit);
    return result;
  }
}

final _testAuthStateProvider = NotifierProvider<_TestAuthNotifier, AuthState>(
  _TestAuthNotifier.new,
);

class _TestAuthNotifier extends Notifier<AuthState> {
  @override
  AuthState build() => const AuthSignedIn('u1');

  void signOut() {
    state = const AuthState.signedOut();
  }
}

class _GatedBootstrapFakeApi extends FakeApi {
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

void main() {
  group('SyncController triggers', () {
    test('kick triggers a sync run', () async {
      final h = _Harness();
      addTearDown(h.close);
      await h.build();
      h.queuePull();

      await h.controller.kick();

      expect(h.pullCalls, 1);
    });

    test('connectivity regained triggers a sync run', () async {
      final h = _Harness();
      addTearDown(h.close);
      await h.build();
      h.connectivity.emitOffline();
      await _flush();
      h.queuePull();

      h.connectivity.emitOnline();
      await _waitFor(() => h.pullCalls == 1);

      expect(h.pullCalls, 1);
    });

    test('app resume triggers a sync run', () async {
      final h = _Harness();
      addTearDown(h.close);
      await h.build();
      h.queuePull();

      h.controller.handleAppLifecycleState(AppLifecycleState.resumed);
      await _waitFor(() => h.pullCalls == 1);

      expect(h.pullCalls, 1);
    });

    test('FCM data sync message triggers a sync run', () async {
      final h = _Harness();
      addTearDown(h.close);
      await h.build();
      h.queuePull();

      h.controller.handleFcmData(const <String, Object?>{'type': 'sync'});
      await _waitFor(() => h.pullCalls == 1);

      expect(h.pullCalls, 1);
    });

    test('non-sync FCM data does not trigger', () async {
      final h = _Harness();
      addTearDown(h.close);
      await h.build();

      h.controller.handleFcmData(const <String, Object?>{'type': 'unrelated'});
      await _flush();

      expect(h.pullCalls, 0);
    });

    test('SSE cursor event triggers a sync run', () async {
      final h = _Harness();
      addTearDown(h.close);
      await h.build();
      h.queuePull();

      h.sse.emitCursor(9);
      await _waitFor(() => h.pullCalls == 1);

      expect(h.pullCalls, 1);
    });

    test('manual syncNow triggers a sync run', () async {
      final h = _Harness();
      addTearDown(h.close);
      await h.build();
      h.queuePull();

      await h.controller.syncNow();

      expect(h.pullCalls, 1);
      expect(h.state.status, const SyncStatus.idle());
    });
  });

  group('SyncController single-flight', () {
    test(
      'triggers during a run coalesce into exactly one follow-up run',
      () async {
        final gated = _GatedPullFakeApi();
        final h = _Harness(fakeApi: gated);
        addTearDown(h.close);
        await h.build();
        h.queuePull();
        h.queuePull();

        final first = h.controller.kick();
        await gated.started.future;
        final second = h.controller.kick();
        final third = h.controller.syncNow();
        h.controller.handleFcmData(const <String, Object?>{'type': 'sync'});
        h.sse.emitCursor(4);
        await _flush();

        expect(identical(first, second), isTrue);
        expect(identical(first, third), isTrue);
        expect(h.state.status, const SyncStatus.syncing());

        gated.release.complete();
        await first;
        await _flush();

        expect(gated.pullCalls, 2);
        expect(h.state.status, const SyncStatus.idle());
      },
    );

    test(
      'trigger in completion microtask starts exactly one follow-up run',
      () async {
        final h = _Harness();
        addTearDown(h.close);
        await h.build();
        h.queuePull();
        h.queuePull();
        var scheduled = false;
        final subscription = h.container.listen(syncControllerProvider, (
          previous,
          next,
        ) {
          if (!scheduled &&
              next.status == const SyncStatus.idle() &&
              next.lastSyncedAt != null &&
              previous?.lastSyncedAt != next.lastSyncedAt) {
            scheduled = true;
            scheduleMicrotask(() {
              scheduleMicrotask(() {
                scheduleMicrotask(() {
                  unawaited(h.controller.kick());
                });
              });
            });
          }
        });
        addTearDown(subscription.close);

        await h.controller.kick();
        await _waitFor(() => h.pullCalls == 2);

        expect(h.pullCalls, 2);
      },
    );
  });

  group('SyncController fallback polling', () {
    test('disconnected foreground polls 2 times in 65 seconds', () async {
      final h = _Harness();
      addTearDown(h.close);
      await h.build();
      h.queuePull();
      h.queuePull();

      h.clock.advance(const Duration(seconds: 65));
      await _waitFor(() => h.pullCalls == 2);

      expect(h.pullCalls, 2);
    });

    test('SSE connected runs zero fallback pulls over 5 minutes', () async {
      final sse = FakeSseConnection(connectOnStart: true);
      final h = _Harness(sse: sse);
      addTearDown(h.close);
      await h.build();
      await _flush();
      expect(sse.isConnected, isTrue);

      h.clock.advance(const Duration(minutes: 5));
      await _flush();

      expect(h.pullCalls, 0);
      expect(h.clock.timers.activeTimerCount, 0);
    });

    test('background cancels fallback polling', () async {
      final h = _Harness();
      addTearDown(h.close);
      await h.build();
      expect(h.clock.timers.activeTimerCount, greaterThan(0));

      h.controller.handleAppLifecycleState(AppLifecycleState.paused);
      await _flush();
      h.clock.advance(const Duration(seconds: 65));
      await _flush();

      expect(h.pullCalls, 0);
      expect(h.clock.timers.activeTimerCount, 0);
    });

    test('SSE connect cancels timer and disconnect reschedules it', () async {
      final h = _Harness();
      addTearDown(h.close);
      await h.build();
      expect(h.clock.timers.activeTimerCount, greaterThan(0));

      h.sse.emitConnected(true);
      await _flush();
      expect(h.clock.timers.activeTimerCount, 0);
      h.clock.advance(const Duration(minutes: 5));
      await _flush();
      expect(h.pullCalls, 0);

      h.sse.emitDisconnected();
      await _flush();
      expect(h.clock.timers.activeTimerCount, greaterThan(0));
    });

    test('dispose cancels fallback timer', () async {
      final h = _Harness();
      addTearDown(h.close);
      await h.build();
      expect(h.clock.timers.activeTimerCount, greaterThan(0));

      h.disposeContainer();

      expect(h.clock.timers.activeTimerCount, 0);
      expect(h.connectivity.hasListener, isFalse);
    });
  });

  group('SyncController status and state', () {
    test('starts idle with zero pending and no last synced time', () async {
      final h = _Harness();
      addTearDown(h.close);
      await h.build(bootstrapped: false);

      expect(h.state.status, const SyncStatus.idle());
      expect(h.state.pendingCount, 0);
      expect(h.state.lastSyncedAt, isNull);
      expect(h.state.bootstrapped, isFalse);
    });

    test('offline connectivity sets offline status without pulling', () async {
      final h = _Harness(initialOnline: false);
      addTearDown(h.close);
      await h.build();

      await h.controller.syncNow();

      expect(h.state.status, const SyncStatus.offline());
      expect(h.pullCalls, 0);
    });

    test(
      'network failure sets offline and recovers to idle on success',
      () async {
        final h = _Harness();
        addTearDown(h.close);
        await h.build();
        h.fakeApi.enqueueError('pullSync', const api.NetworkFailure());

        await h.controller.syncNow();

        expect(h.state.status, const SyncStatus.offline());
        expect(h.state.lastSyncedAt, isNull);

        h.queuePull();
        await h.controller.syncNow();

        expect(h.state.status, const SyncStatus.idle());
        expect(h.state.lastSyncedAt, testNow.toUtc());
      },
    );

    test(
      'retryable server error sets retrying reason then clears on success',
      () async {
        final h = _Harness();
        addTearDown(h.close);
        await h.build();
        h.fakeApi.enqueueError(
          'pullSync',
          const api.ServerFailure(statusCode: 503),
        );

        await h.controller.syncNow();

        expect(h.state.status, const SyncStatus.retrying('api.server'));

        h.queuePull();
        await h.controller.syncNow();

        expect(h.state.status, const SyncStatus.idle());
        expect(h.state.lastSyncedAt, testNow.toUtc());
      },
    );

    test(
      'transient push failure surfaces offline while pull still applies',
      () async {
        final h = _Harness();
        addTearDown(h.close);
        await h.build();
        await seedOutboxRow(
          h.db,
          scopeKey: 'group:g1',
          entityType: 'group',
          entityId: 'g1',
          op: 'update',
          groupId: 'g1',
          baseVersion: 1,
          payload: jsonEncode(
            const api.UpdateGroupRequest(
              name: 'Trip',
              currency: 'EUR',
              icon: 'plane',
              color: 2,
              simplifyDebts: true,
              baseVersion: 1,
            ).toJson(),
          ),
        );
        h.fakeApi.enqueueError('updateGroup', const api.NetworkFailure());
        h.queuePull();

        await h.controller.syncNow();

        expect(h.fakeApi.calls.map((call) => call.operation), [
          'updateGroup',
          'pullSync',
        ]);
        expect(h.state.status, const SyncStatus.offline());
        expect(h.state.lastSyncedAt, isNull);
        expect(await h.db.outboxDao.getAll(), hasLength(1));
      },
    );

    test('pending count updates reactively from the outbox watcher', () async {
      final h = _Harness();
      addTearDown(h.close);
      await h.build();
      await _flush();

      await seedOutboxRow(
        h.db,
        scopeKey: 'group:g1',
        entityType: 'group',
        entityId: 'g1',
        op: 'update',
        groupId: 'g1',
      );
      await _waitFor(() => h.state.pendingCount == 1);

      await h.db.outboxDao.deleteAll();
      await _waitFor(() => h.state.pendingCount == 0);
    });

    test('last synced is persisted to local_meta', () async {
      final h = _Harness();
      addTearDown(h.close);
      await h.build();
      clockAdvance(h.clock, const Duration(seconds: 5));
      h.queuePull();

      await h.controller.syncNow();

      expect(
        await h.db.localMetaDao.get(LocalMetaKeys.lastSyncAt),
        '${h.clock.now().millisecondsSinceEpoch}',
      );
    });
  });

  group('SyncController bootstrap and resync', () {
    test(
      'ensureBootstrapped runs bootstrap once and recovers in-flight rows',
      () async {
        final h = _Harness();
        addTearDown(h.close);
        await h.build(bootstrapped: false);
        h.fakeApi.enqueueResult(
          'bootstrap',
          testBootstrapResponse(cursor: 12, me: testProfile()),
        );

        await h.controller.ensureBootstrapped();

        expect(h.state.bootstrapped, isTrue);
        expect(h.state.status, const SyncStatus.idle());
        expect(h.bootstrapCalls, 1);
        expect(
          await h.db.localMetaDao.get(LocalMetaKeys.bootstrapDone),
          'true',
        );
        expect(await h.db.localMetaDao.get(LocalMetaKeys.cursor), '12');

        await h.controller.ensureBootstrapped();
        expect(h.bootstrapCalls, 1);

        await seedOutboxRow(
          h.db,
          scopeKey: 'group:g1',
          entityType: 'group',
          entityId: 'g1',
          op: 'update',
          groupId: 'g1',
        );
        await h.db.outboxDao.markAttemptStarted('group:g1');
        var row = await h.db.outboxDao.get('group:g1');
        expect(row!.inFlight, isTrue);

        await h.controller.ensureBootstrapped();

        row = await h.db.outboxDao.get('group:g1');
        expect(row!.inFlight, isFalse);
        expect(h.bootstrapCalls, 1);
      },
    );

    test(
      'bootstrap failure surfaces error and keeps state not bootstrapped',
      () async {
        final h = _Harness();
        addTearDown(h.close);
        await h.build(bootstrapped: false);
        h.fakeApi.enqueueError('bootstrap', const api.NetworkFailure());

        await expectLater(
          h.controller.ensureBootstrapped(),
          throwsA(isA<api.NetworkFailure>()),
        );

        expect(h.state.bootstrapped, isFalse);
        expect(
          await h.db.localMetaDao.get(LocalMetaKeys.bootstrapDone),
          isNull,
        );
      },
    );

    test(
      'gated bootstrap blocks triggers, fallback, SSE and push until done',
      () async {
        final gated = _GatedBootstrapFakeApi();
        final h = _Harness(fakeApi: gated);
        addTearDown(h.close);
        await h.build(bootstrapped: false);
        await seedOutboxRow(
          h.db,
          scopeKey: 'group:g1',
          entityType: 'group',
          entityId: 'g1',
          op: 'update',
          groupId: 'g1',
          baseVersion: 1,
        );
        gated.enqueueResult(
          'bootstrap',
          testBootstrapResponse(cursor: 0, me: testProfile()),
        );
        final ensure = h.controller.ensureBootstrapped();
        await gated.started.future;
        h.queuePull();

        h.clock.advance(const Duration(seconds: 65));
        h.connectivity.emitOnline();
        h.controller.handleAppLifecycleState(AppLifecycleState.resumed);
        h.controller.handleFcmData(const <String, Object?>{'type': 'sync'});
        h.sse.emitCursor(5);
        await _flush();

        expect(h.state.bootstrapped, isFalse);
        expect(h.pullCalls, 0);
        expect(
          h.fakeApi.calls.where((call) => call.operation != 'bootstrap'),
          isEmpty,
        );
        expect(h.clock.timers.activeTimerCount, 0);
        expect(h.sse.started, isFalse);

        gated.release.complete();
        await ensure;
        await _waitFor(() => h.pullCalls == 1);

        expect(h.state.bootstrapped, isTrue);
        expect(h.sse.started, isTrue);
        expect(h.clock.timers.activeTimerCount, greaterThan(0));
      },
    );

    test(
      'failed bootstrap rejects later triggers until bootstrap succeeds',
      () async {
        final h = _Harness();
        addTearDown(h.close);
        await h.build(bootstrapped: false);
        h.fakeApi.enqueueError('bootstrap', const api.NetworkFailure());

        await expectLater(
          h.controller.ensureBootstrapped(),
          throwsA(isA<api.NetworkFailure>()),
        );
        h.queuePull();
        h.connectivity.emitOnline();
        h.controller.handleAppLifecycleState(AppLifecycleState.resumed);
        h.controller.handleFcmData(const <String, Object?>{'type': 'sync'});
        h.sse.emitCursor(3);
        await _flush();

        expect(h.pullCalls, 0);
        expect(h.state.bootstrapped, isFalse);
        expect(h.clock.timers.activeTimerCount, 0);
      },
    );

    test('drains resync_group_ids and clears each successful id', () async {
      final h = _Harness();
      addTearDown(h.close);
      await h.build();
      await h.db.localMetaDao.set(LocalMetaKeys.resyncGroupIds, '["g1","g2"]');
      h.queuePull();

      await h.controller.syncNow();

      expect(h.refresher.calls, ['g1', 'g2']);
      expect(await readResyncGroupIds(h.db), isEmpty);
      expect(h.pullCalls, 1);
    });

    test('keeps failed resync id queued for next sync', () async {
      final h = _Harness();
      addTearDown(h.close);
      await h.build();
      await h.db.localMetaDao.set(LocalMetaKeys.resyncGroupIds, '["g1"]');
      h.refresher.failures.add(const api.NetworkFailure());
      h.queuePull();

      await h.controller.syncNow();

      expect(h.refresher.calls, ['g1']);
      expect(await readResyncGroupIds(h.db), ['g1']);
      expect(h.pullCalls, 1);
    });

    test('clears terminal resync id instead of retrying forever', () async {
      final h = _Harness();
      addTearDown(h.close);
      await h.build();
      await h.db.localMetaDao.set(LocalMetaKeys.resyncGroupIds, '["g1"]');
      h.refresher.failures.add(const api.NotFoundFailure(code: 'not_found'));
      h.queuePull();

      await h.controller.syncNow();

      expect(h.refresher.calls, ['g1']);
      expect(await readResyncGroupIds(h.db), isEmpty);
      expect(h.pullCalls, 1);
    });

    test('skips resync for locally left group and clears queue', () async {
      final h = _Harness();
      addTearDown(h.close);
      await h.build();
      await seedGroup(h.db);
      await seedMember(h.db, leftAt: testNow);
      await seedExpense(h.db);
      await addResyncGroupId(h.db, 'g1');
      h.queuePull();

      await h.controller.syncNow();

      expect(h.refresher.calls, isEmpty);
      expect(await readResyncGroupIds(h.db), isEmpty);
      final own = await h.db.groupMembersDao.getMember('g1', 'u1');
      expect(own!.leftAt, isNotNull);
      expect(await h.db.groupsDao.getGroup('g1'), isNotNull);
      expect(await h.db.expensesDao.getExpense('e1'), isNotNull);
      expect(h.pullCalls, 1);
    });
  });

  group('SyncController provider lifecycle and races', () {
    test('disposing while a run is active is safe', () async {
      final gated = _GatedPullFakeApi();
      final h = _Harness(fakeApi: gated);
      addTearDown(h.close);
      await h.build();
      h.queuePull();

      final run = h.controller.kick();
      await gated.started.future;
      h.disposeContainer();
      gated.release.complete();
      await run;
      await _flush();

      expect(gated.pullCalls, 1);
    });

    test(
      'signing out disposes the production SSE connection and timers',
      () async {
        final db = openTestDatabase();
        final clock = FakeClock(initialTime: testNow);
        final connectivity = FakeConnectivity();
        final fakeApi = FakeApi();
        addTearDown(() async {
          await db.close();
          await connectivity.dispose();
        });
        await db.localMetaDao.set(LocalMetaKeys.bootstrapDone, 'true');
        await db.localMetaDao.set(LocalMetaKeys.userId, 'u1');
        await db.localMetaDao.set(LocalMetaKeys.cursor, '0');
        final container = ProviderContainer(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            syncClockProvider.overrideWithValue(clock),
            syncTimersProvider.overrideWithValue(clock.timers),
            connectivityGatewayProvider.overrideWithValue(connectivity),
            syncAuthStateProvider.overrideWith(
              (ref) => ref.watch(_testAuthStateProvider),
            ),
            syncApiClientProvider.overrideWithValue(fakeApi),
            groupSnapshotRefresherProvider.overrideWithValue(
              FakeGroupSnapshotRefresher(),
            ),
          ],
        );
        addTearDown(container.dispose);
        final syncSub = container.listen(
          syncControllerProvider,
          (previous, next) {},
          fireImmediately: true,
        );
        addTearDown(syncSub.close);
        await _waitFor(() => fakeApi.sseConnection.started);
        expect(fakeApi.sseConnection.started, isTrue);
        expect(fakeApi.sseConnection.disposed, isFalse);
        expect(clock.timers.activeTimerCount, greaterThan(0));

        container.read(_testAuthStateProvider.notifier).signOut();
        await _flush();

        expect(fakeApi.sseConnection.disposed, isTrue);
        expect(clock.timers.activeTimerCount, 0);
        expect(container.read(syncControllerProvider).bootstrapped, isFalse);
      },
    );

    test('container disposes the production SSE connection provider', () async {
      final db = openTestDatabase();
      final clock = FakeClock(initialTime: testNow);
      final connectivity = FakeConnectivity();
      final fakeApi = FakeApi();
      addTearDown(() async {
        await db.close();
        await connectivity.dispose();
      });
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          syncClockProvider.overrideWithValue(clock),
          syncTimersProvider.overrideWithValue(clock.timers),
          connectivityGatewayProvider.overrideWithValue(connectivity),
          syncAuthStateProvider.overrideWithValue(const AuthSignedIn('u1')),
          syncApiClientProvider.overrideWithValue(fakeApi),
          groupSnapshotRefresherProvider.overrideWithValue(
            FakeGroupSnapshotRefresher(),
          ),
        ],
      );
      container.read(syncControllerProvider.notifier);
      await _flush();
      expect(fakeApi.sseConnection.disposed, isFalse);

      container.dispose();
      await _flush();

      expect(fakeApi.sseConnection.disposed, isTrue);
      expect(clock.timers.activeTimerCount, 0);
    });
  });
}

void clockAdvance(FakeClock clock, Duration duration) =>
    clock.advance(duration);
