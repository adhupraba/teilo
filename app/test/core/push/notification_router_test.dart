import 'dart:async';
import 'dart:ui' show Locale;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teilo/core/api/api.dart' as api;
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/push/device_registration.dart';
import 'package:teilo/core/push/foreground_push.dart';
import 'package:teilo/core/push/notification_router.dart';
import 'package:teilo/core/push/push_service.dart';
import 'package:teilo/core/sync/conflict.dart';
import 'package:teilo/features/common/presentation/notice_copy.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

import '../../features/groups/groups_test_helpers.dart';
import '../../support/fake_api.dart';
import '../../support/fake_push_service.dart';

Future<void> _waitFor(bool Function() condition, {String? reason}) async {
  for (var i = 0; i < 200 && !condition(); i++) {
    await pumpEventQueue(times: 1);
  }
  await pumpEventQueue();
  expect(condition(), isTrue, reason: reason ?? 'condition did not settle');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final l10n = lookupAppLocalizations(const Locale('en'));

  late AppDatabase db;
  late FakePushService push;
  late List<String> logs;
  late List<String> kicked;
  late List<String> synced;
  late List<String> navigations;
  late List<NoticeEvent> notices;
  Future<void> Function()? customSyncNow;
  var signedIn = true;
  var ready = true;
  var currentUser = 'user-1';

  setUp(() async {
    db = openGroupsTestDb();
    push = FakePushService();
    addTearDown(push.dispose);
    logs = <String>[];
    kicked = <String>[];
    synced = <String>[];
    navigations = <String>[];
    notices = <NoticeEvent>[];
    customSyncNow = null;
    signedIn = true;
    ready = true;
    currentUser = 'user-1';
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
  });

  Future<NotificationRouter> buildRouter({bool start = true}) async {
    final registration = DeviceRegistration(
      db: db,
      pushService: push,
      apiClient: () async => null,
      isSignedIn: () => signedIn,
      platform: () => TargetPlatform.iOS,
      logSink: logs.add,
    );
    final router = NotificationRouter(
      pushService: push,
      db: db,
      deviceRegistration: registration,
      kick: () async {
        kicked.add('kick');
      },
      syncNow: () async {
        synced.add('syncNow');
        final custom = customSyncNow;
        if (custom != null) {
          await custom();
        }
      },
      navigate: navigations.add,
      enqueueNotice: notices.add,
      isSignedIn: () => signedIn,
      currentUserId: () => signedIn ? currentUser : null,
      isReady: () => ready,
      logSink: logs.add,
    );
    addTearDown(router.dispose);
    if (start) {
      await router.start();
      await pumpEventQueue();
    }
    return router;
  }

  group('NotificationRouter foreground messages', () {
    test('emits a banner event and kicks sync with safe logs', () async {
      final router = await buildRouter();
      final events = <ForegroundPushEvent>[];
      final sub = router.foregroundEvents.listen(events.add);
      addTearDown(sub.cancel);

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
      await _waitFor(() => events.isNotEmpty);

      final event = events.single;
      expect(event.type, 'expense_added');
      expect(event.groupId, 'g1');
      expect(event.actorId, 'bob');
      expect(event.expenseId, 'e1');
      expect(event.title, 'Bob · Lisbon Weekend');
      expect(event.body, 'Bob added Dinner at Time Out Market · €45.00');
      expect(kicked, <String>['kick']);

      final combined = logs.join('\n');
      expect(combined, isNot(contains('Dinner')));
      expect(combined, isNot(contains('4500')));
      expect(combined, isNot(contains('€45')));
      expect(combined, isNot(contains('fcm-token')));
      expect(combined, isNot(contains('bob@example.com')));
    });

    test('data sync messages kick sync without a banner', () async {
      final router = await buildRouter();
      final events = <ForegroundPushEvent>[];
      final sub = router.foregroundEvents.listen(events.add);
      addTearDown(sub.cancel);

      push.emitForeground(
        const PushMessage(data: <String, String>{'type': 'sync'}),
      );
      await _waitFor(() => kicked.length == 1);

      expect(kicked, <String>['kick']);
      expect(events, isEmpty);
    });

    test('unknown types are ignored safely and do not kick', () async {
      final router = await buildRouter();
      final events = <ForegroundPushEvent>[];
      final sub = router.foregroundEvents.listen(events.add);
      addTearDown(sub.cancel);

      push.emitForeground(
        const PushMessage(
          data: <String, String>{'type': 'unknown_type', 'group_id': 'g1'},
        ),
      );
      await pumpEventQueue();

      expect(kicked, isEmpty);
      expect(events, isEmpty);
    });

    test(
      'retries failed device registration on foreground and sync completion',
      () async {
        push.token = 'fcm-token-1';
        await db.localMetaDao.set(LocalMetaKeys.installationId, 'install-1');
        api.Device device(String token) {
          return api.Device(
            id: 'install-1',
            userId: 'user-1',
            platform: 'ios',
            pushToken: token,
            createdAt: DateTime.utc(2026, 12, 19),
            updatedAt: DateTime.utc(2026, 12, 19),
          );
        }

        final fakeApi = FakeApi()
          ..enqueueError('putDevice', const api.NetworkFailure())
          ..enqueueResult('putDevice', device('fcm-token-1'))
          ..enqueueError('putDevice', const api.NetworkFailure())
          ..enqueueResult('putDevice', device('fcm-token-2'));
        final registration = DeviceRegistration(
          db: db,
          pushService: push,
          apiClient: () async => fakeApi,
          isSignedIn: () => true,
          currentUserId: () => 'user-1',
          platform: () => TargetPlatform.iOS,
          logSink: logs.add,
        );
        final router = NotificationRouter(
          pushService: push,
          db: db,
          deviceRegistration: registration,
          kick: () async {},
          syncNow: () async {},
          navigate: navigations.add,
          enqueueNotice: notices.add,
          isSignedIn: () => true,
          currentUserId: () => 'user-1',
          isReady: () => true,
          logSink: logs.add,
        );
        addTearDown(router.dispose);
        await router.start();
        await _waitFor(() => fakeApi.calls.length == 1);
        expect(registration.retryPending, isTrue);

        push.emitForeground(
          const PushMessage(data: <String, String>{'type': 'sync'}),
        );
        await _waitFor(() => fakeApi.calls.length == 2);
        expect(registration.retryPending, isFalse);
        await pumpEventQueue();
        expect(fakeApi.calls, hasLength(2));

        // A failed token refresh retry is retried when sync completes.
        push.emitTokenRefresh('fcm-token-2');
        await _waitFor(() => fakeApi.calls.length == 3);
        expect(registration.retryPending, isTrue);

        router.onSyncCompleted();
        await _waitFor(() => fakeApi.calls.length == 4);
        expect(registration.retryPending, isFalse);
        expect(
          (fakeApi.calls.last.body! as api.RegisterDeviceRequest).pushToken,
          'fcm-token-2',
        );

        router.onSyncCompleted();
        await pumpEventQueue();
        expect(fakeApi.calls, hasLength(4));
        expect(logs.join('\n'), isNot(contains('fcm-token-1')));
      },
    );

    test(
      'builds localized fallback banner copy when notification text is absent',
      () async {
        final router = await buildRouter();
        final events = <ForegroundPushEvent>[];
        final sub = router.foregroundEvents.listen(events.add);
        addTearDown(sub.cancel);

        push.emitForeground(
          const PushMessage(
            data: <String, String>{
              'type': 'comment_added',
              'group_id': 'g1',
              'expense_id': 'e1',
            },
          ),
        );
        await _waitFor(() => events.isNotEmpty);
        expect(events.single.title, 'Lisbon Weekend');
        expect(
          events.single.body,
          l10n.pushBannerCommentAdded('Dinner at Time Out Market'),
        );

        push.emitForeground(
          const PushMessage(
            data: <String, String>{
              'type': 'settlement_recorded',
              'group_id': 'g1',
              'settlement_id': 's1',
            },
          ),
        );
        await _waitFor(() => events.length == 2);
        expect(events.last.body, l10n.pushBannerSettlementRecorded);
        expect(events.last.settlementId, 's1');
      },
    );
  });

  group('NotificationRouter taps', () {
    Future<void> tapAndExpect(
      NotificationRouter router,
      PushMessage message,
      String expectedPath,
    ) async {
      push.emitTap(message);
      await _waitFor(() => navigations.isNotEmpty);
      expect(navigations.last, expectedPath);
    }

    test('expense tap syncs then routes to expense detail', () async {
      final router = await buildRouter();
      await tapAndExpect(
        router,
        const PushMessage(
          data: <String, String>{
            'type': 'expense_added',
            'group_id': 'g1',
            'expense_id': 'e1',
          },
        ),
        '/groups/g1/expenses/e1',
      );
      expect(synced, <String>['syncNow']);
    });

    test('settlement tap routes to payments', () async {
      final router = await buildRouter();
      await tapAndExpect(
        router,
        const PushMessage(
          data: <String, String>{
            'type': 'settlement_recorded',
            'group_id': 'g1',
            'settlement_id': 's1',
          },
        ),
        '/groups/g1/payments',
      );
    });

    test('group, member, and comment taps route correctly', () async {
      final router = await buildRouter();
      await tapAndExpect(
        router,
        const PushMessage(
          data: <String, String>{'type': 'member_joined', 'group_id': 'g1'},
        ),
        '/groups/g1',
      );
      navigations.clear();
      await tapAndExpect(
        router,
        const PushMessage(
          data: <String, String>{'type': 'comment_added', 'group_id': 'g1'},
        ),
        '/groups/g1',
      );
      navigations.clear();
      await tapAndExpect(
        router,
        const PushMessage(
          data: <String, String>{
            'type': 'comment_added',
            'group_id': 'g1',
            'expense_id': 'e1',
          },
        ),
        '/groups/g1/expenses/e1',
      );
    });

    test('left group target opens read-only detail with left notice', () async {
      await seedGroup(db, id: 'g-left', name: 'Barcelona 2025');
      await seedMember(
        db,
        groupId: 'g-left',
        userId: 'user-1',
        leftAt: DateTime.utc(2026, 12, 18),
      );
      final router = await buildRouter();

      await tapAndExpect(
        router,
        const PushMessage(
          data: <String, String>{
            'type': 'expense_added',
            'group_id': 'g-left',
            'expense_id': 'e1',
          },
        ),
        '/account/left-groups/g-left',
      );
      expect(notices, <NoticeEvent>[const LeftGroupNotice(groupId: 'g-left')]);
      expect(noticeCopyForEvent(l10n, notices.single), 'You left this group.');
    });

    test(
      'unknown type and missing group fall back to Groups with notice',
      () async {
        final router = await buildRouter();

        await tapAndExpect(
          router,
          const PushMessage(
            data: <String, String>{
              'type': 'unknown_type',
              'group_id': 'g1',
              'expense_id': 'e1',
            },
          ),
          '/groups',
        );
        expect(notices.single, const NotificationTargetUnavailableNotice());
        expect(
          noticeCopyForEvent(l10n, notices.single),
          'This item is no longer available.',
        );

        navigations.clear();
        notices.clear();
        await tapAndExpect(
          router,
          const PushMessage(
            data: <String, String>{
              'type': 'expense_added',
              'group_id': 'missing-group',
              'expense_id': 'e1',
            },
          ),
          '/groups',
        );
        expect(notices.single, const NotificationTargetUnavailableNotice());
      },
    );

    test(
      'malformed expense notification without expense id falls back safely',
      () async {
        final router = await buildRouter();
        await tapAndExpect(
          router,
          const PushMessage(
            data: <String, String>{'type': 'expense_added', 'group_id': 'g1'},
          ),
          '/groups',
        );
        expect(notices.single, const NotificationTargetUnavailableNotice());
      },
    );

    test('tap waits for sync completion before navigating', () async {
      final gate = Completer<void>();
      final order = <String>[];
      customSyncNow = () async {
        order.add('sync-start');
        await gate.future;
        order.add('sync-end');
      };
      final router = NotificationRouter(
        pushService: push,
        db: db,
        deviceRegistration: DeviceRegistration(
          db: db,
          pushService: push,
          apiClient: () async => null,
          isSignedIn: () => signedIn,
          platform: () => TargetPlatform.iOS,
        ),
        kick: () async {},
        syncNow: () async {
          order.add('syncNow');
          await customSyncNow!();
        },
        navigate: (location) {
          order.add('navigate:$location');
          navigations.add(location);
        },
        enqueueNotice: notices.add,
        isSignedIn: () => signedIn,
        currentUserId: () => 'user-1',
        isReady: () => ready,
      );
      addTearDown(router.dispose);
      unawaited(router.start());
      await pumpEventQueue();

      push.emitTap(
        const PushMessage(
          data: <String, String>{
            'type': 'settlement_recorded',
            'group_id': 'g1',
            'settlement_id': 's1',
          },
        ),
      );
      await _waitFor(() => order.contains('sync-start'));
      expect(navigations, isEmpty);

      gate.complete();
      await _waitFor(() => navigations.isNotEmpty);
      expect(order, <String>[
        'syncNow',
        'sync-start',
        'sync-end',
        'navigate:/groups/g1/payments',
      ]);
    });

    test('tap waits for boot/session readiness and auth gating', () async {
      ready = false;
      final router = await buildRouter();
      push.emitTap(
        const PushMessage(
          data: <String, String>{'type': 'member_joined', 'group_id': 'g1'},
        ),
      );
      await pumpEventQueue();
      expect(navigations, isEmpty);
      expect(synced, isEmpty);

      ready = true;
      router.notifyAppStateChanged();
      await _waitFor(() => navigations.isNotEmpty);
      expect(navigations.single, '/groups/g1');
      expect(synced, <String>['syncNow']);

      // Signed-out taps are ignored entirely.
      signedIn = false;
      ready = true;
      navigations.clear();
      synced.clear();
      push.emitTap(
        const PushMessage(
          data: <String, String>{'type': 'member_joined', 'group_id': 'g1'},
        ),
      );
      await pumpEventQueue();
      expect(navigations, isEmpty);
      expect(synced, isEmpty);
    });

    test('processes the initial terminated tap once', () async {
      push.initialMessage = const PushMessage(
        data: <String, String>{
          'type': 'expense_added',
          'group_id': 'g1',
          'expense_id': 'e1',
        },
      );
      final router = await buildRouter();
      await _waitFor(() => navigations.isNotEmpty);
      expect(navigations, <String>['/groups/g1/expenses/e1']);
      expect(synced, <String>['syncNow']);
      expect(router, isNotNull);
    });
    test(
      'missing, deleted, or cross-group expense targets fall back with notice',
      () async {
        final router = await buildRouter();

        await tapAndExpect(
          router,
          const PushMessage(
            data: <String, String>{
              'type': 'expense_added',
              'group_id': 'g1',
              'expense_id': 'missing-expense',
            },
          ),
          '/groups',
        );
        expect(notices.single, const NotificationTargetUnavailableNotice());
        navigations.clear();
        notices.clear();

        await db.expensesDao.softDeleteExpense(
          'e1',
          serverVersion: 2,
          updatedAt: DateTime.utc(2026, 12, 20),
        );
        await tapAndExpect(
          router,
          const PushMessage(
            data: <String, String>{
              'type': 'comment_added',
              'group_id': 'g1',
              'expense_id': 'e1',
            },
          ),
          '/groups',
        );
        expect(notices.single, const NotificationTargetUnavailableNotice());
        navigations.clear();
        notices.clear();

        await seedGroup(db, id: 'g2', name: 'Other Group');
        await seedExpense(
          db,
          id: 'e2',
          groupId: 'g2',
          description: 'Other Dinner',
          amountMinor: 1000,
          payers: const <String, int>{'user-1': 1000},
          splits: const <String, int>{'user-1': 1000},
        );
        await tapAndExpect(
          router,
          const PushMessage(
            data: <String, String>{
              'type': 'expense_updated',
              'group_id': 'g1',
              'expense_id': 'e2',
            },
          ),
          '/groups',
        );
        expect(notices.single, const NotificationTargetUnavailableNotice());
      },
    );

    test(
      'same-user auth refresh keeps pending tap awaiting readiness',
      () async {
        ready = false;
        final router = await buildRouter();
        router.handleAuthState(const AuthState.signedIn('user-1'));
        final pending = router.handleTap(
          const PushMessage(
            data: <String, String>{'type': 'member_joined', 'group_id': 'g1'},
          ),
        );
        await pumpEventQueue();
        expect(navigations, isEmpty);

        // Token refresh re-emits the same signed-in user with a fresh object.
        router.handleAuthState(const AuthState.signedIn('user-1'));
        await pumpEventQueue();
        expect(navigations, isEmpty);

        ready = true;
        router.notifyAppStateChanged();
        await pending;
        await pumpEventQueue();
        expect(navigations, <String>['/groups/g1']);
        expect(synced, <String>['syncNow']);
      },
    );

    test('same-user auth refresh during sync keeps tap navigable', () async {
      final gate = Completer<void>();
      customSyncNow = () async {
        await gate.future;
      };
      final router = await buildRouter();
      router.handleAuthState(const AuthState.signedIn('user-1'));
      final pending = router.handleTap(
        const PushMessage(
          data: <String, String>{'type': 'member_joined', 'group_id': 'g1'},
        ),
      );
      await _waitFor(() => synced.contains('syncNow'));

      router.handleAuthState(const AuthState.signedIn('user-1'));
      await pumpEventQueue();
      gate.complete();
      await pending;
      await _waitFor(() => navigations.isNotEmpty);
      expect(navigations, <String>['/groups/g1']);
    });

    test('auth switch to a different user cancels pending taps', () async {
      ready = false;
      final router = await buildRouter();
      router.handleAuthState(const AuthState.signedIn('user-1'));
      final pending = router.handleTap(
        const PushMessage(
          data: <String, String>{'type': 'member_joined', 'group_id': 'g1'},
        ),
      );
      await pumpEventQueue();

      currentUser = 'user-2';
      router.handleAuthState(const AuthState.signedIn('user-2'));
      await pending;
      ready = true;
      router.notifyAppStateChanged();
      await pumpEventQueue();
      expect(navigations, isEmpty);
      expect(synced, isEmpty);
    });

    test(
      'auth sign-out cancels pending taps and next session drops old tap',
      () async {
        ready = false;
        final router = await buildRouter();
        final pending = router.handleTap(
          const PushMessage(
            data: <String, String>{'type': 'member_joined', 'group_id': 'g1'},
          ),
        );
        await pumpEventQueue();
        expect(navigations, isEmpty);

        signedIn = false;
        router.handleAuthState(const AuthState.signedOut());
        await pending;
        expect(navigations, isEmpty);
        expect(synced, isEmpty);

        signedIn = true;
        ready = true;
        router.handleAuthState(const AuthState.signedIn('user-1'));
        await pumpEventQueue();
        expect(navigations, isEmpty);
        expect(synced, isEmpty);
      },
    );

    test('dispose cancels push listeners and completes waiting taps', () async {
      ready = false;
      final router = await buildRouter();
      expect(push.hasForegroundListener, isTrue);
      expect(push.hasTappedListener, isTrue);
      expect(push.hasTokenRefreshListener, isTrue);
      final pending = router.handleTap(
        const PushMessage(
          data: <String, String>{'type': 'member_joined', 'group_id': 'g1'},
        ),
      );
      await pumpEventQueue();

      await router.dispose();
      await pending;

      expect(router.isDisposed, isTrue);
      expect(push.hasForegroundListener, isFalse);
      expect(push.hasTappedListener, isFalse);
      expect(push.hasTokenRefreshListener, isFalse);
      expect(navigations, isEmpty);
    });
  });
}
