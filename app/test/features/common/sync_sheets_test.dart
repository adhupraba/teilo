import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/auth/auth_gateway.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/database/providers.dart';
import 'package:teilo/core/sync/notice_controller.dart';
import 'package:teilo/core/sync/outbox.dart';
import 'package:teilo/core/sync/sync_controller.dart';
import 'package:teilo/core/sync/sync_state.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/account/data/account_repository.dart';
import 'package:teilo/features/account/presentation/signout_sheet.dart';
import 'package:teilo/features/auth/data/auth_repository.dart';
import 'package:teilo/features/auth/presentation/welcome_screen.dart';
import 'package:teilo/features/common/presentation/notice_toast_overlay.dart';
import 'package:teilo/features/sync_status/presentation/sync_status_sheet.dart';

import '../../core/database/database_test_utils.dart';
import '../../support/fake_auth_gateway.dart';
import '../../support/fake_clock.dart';
import '../../support/golden.dart';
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

class _TestSyncController extends SyncController {
  new(SyncState initial) : _initial = initial;

  SyncState _initial;
  final List<String> calls = <String>[];

  void emit(SyncState next) {
    _initial = next;
    state = next;
  }

  @override
  SyncState build() => _initial;

  @override
  Future<void> kick() async {
    calls.add('kick');
  }

  @override
  Future<void> syncNow() async {
    calls.add('syncNow');
  }
}

class _DrainingSyncController extends _TestSyncController {
  new(super.initial);

  @override
  Future<void> syncNow() async {
    calls.add('syncNow');
    emit(const SyncState());
  }
}

class _FailingSyncController extends _TestSyncController {
  new([super.initial = const SyncState()]);

  @override
  Future<void> syncNow() async {
    calls.add('syncNow');
    throw StateError('sync failed');
  }
}

class _GatedSyncController extends _TestSyncController {
  new(super.initial);

  final Completer<void> gate = Completer<void>();

  @override
  Future<void> syncNow() async {
    calls.add('syncNow');
    await gate.future;
  }
}

class _FailingAuthRepository extends AuthRepository {
  new(super._ref);

  @override
  Future<void> signOut({bool discardPending = false}) async {
    throw StateError('sign out failed');
  }
}

Future<ProviderContainer> _pumpSheet(
  WidgetTester tester,
  Widget sheet, {
  required AppDatabase db,
  required SyncState syncState,
  SyncController? syncController,
  List<Override> extra = const <Override>[],
  bool reducedMotion = false,
  double textScale = 1,
}) async {
  final controller = syncController ?? _TestSyncController(syncState);
  final clock = FakeClock(initialTime: DateTime(2026, 12, 19, 12));
  final container = ProviderContainer(
    overrides: <Override>[
      appDatabaseProvider.overrideWithValue(db),
      syncUserIdProvider.overrideWith((ref) => 'user-1'),
      syncClockProvider.overrideWithValue(clock),
      syncControllerProvider.overrideWith(() => controller),
      ...extra,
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
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: TeiloTestHost(
        reducedMotion: reducedMotion,
        textScale: textScale,
        child: Scaffold(backgroundColor: TeiloColors.graphite, body: sheet),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

Future<void> _seedPendingSyncData(AppDatabase db) async {
  await seedProfile(db, id: 'user-1', displayName: 'Alice');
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
  await seedSettlement(
    db,
    id: 's1',
    groupId: 'g1',
    fromUserId: 'user-1',
    toUserId: 'bob',
    amountMinor: 2250,
  );
  await db.outboxDao.upsert(
    scopeKey: OutboxScopeKeys.expense('g1', 'e1'),
    entityType: OutboxEntityTypes.expense,
    entityId: 'e1',
    groupId: 'g1',
    op: OutboxOps.update,
    payload: '{}',
  );
  await db.outboxDao.upsert(
    scopeKey: OutboxScopeKeys.settlement('g1', 's1'),
    entityType: OutboxEntityTypes.settlement,
    entityId: 's1',
    groupId: 'g1',
    op: OutboxOps.create,
    payload: '{}',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SyncStatusSheet', () {
    testWidgets('shows idle status, last synced, pending count and Done', (
      tester,
    ) async {
      final db = openTestDatabase();
      addTearDown(db.close);
      var done = 0;
      final sync = _TestSyncController(
        SyncState(lastSyncedAt: DateTime.utc(2026, 12, 19, 11, 59)),
      );
      await _pumpSheet(
        tester,
        SyncStatusSheet(onDone: () => done++),
        db: db,
        syncState: const SyncState(),
        syncController: sync,
      );

      expect(find.text('Sync status'), findsOneWidget);
      expect(find.text('Done'), findsOneWidget);
      expect(find.text('STATUS'), findsOneWidget);
      expect(find.text('SYNCED'), findsOneWidget);
      expect(find.text('Everything is up to date.'), findsOneWidget);
      expect(find.text('Last synced'), findsOneWidget);
      expect(find.text('SAT 19 DEC · JUST NOW'), findsOneWidget);
      expect(find.text('Pending'), findsOneWidget);
      expect(find.text('0 CHANGES WAITING'), findsOneWidget);
      expect(find.text('WAITING TO SYNC'), findsNothing);
      expect(find.text('OUTBOX'), findsNothing);
      expect(
        find.textContaining('Manual sync is always safe to retry'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('sync-sheet-done')));
      await tester.pump();
      expect(done, 1);

      await tester.tap(find.byKey(const Key('sync-sheet-sync-now')));
      await tester.pump();
      expect(sync.calls, <String>['syncNow']);
    });

    testWidgets('live updates status pill and sentence across sync states', (
      tester,
    ) async {
      final db = openTestDatabase();
      addTearDown(db.close);
      final sync = _TestSyncController(
        SyncState(lastSyncedAt: DateTime.utc(2026, 12, 19, 11, 59)),
      );
      await _pumpSheet(
        tester,
        const SyncStatusSheet(),
        db: db,
        syncState: const SyncState(),
        syncController: sync,
      );

      sync.emit(const SyncState(status: SyncStatus.syncing()));
      await tester.pump();
      expect(find.text('SYNCING'), findsOneWidget);
      expect(
        find.text('Pushing and draining the outbox, then pulling changes…'),
        findsOneWidget,
      );

      sync.emit(const SyncState(status: SyncStatus.offline(), pendingCount: 2));
      await tester.pump();
      expect(find.text('OFFLINE'), findsOneWidget);
      expect(
        find.text('Offline — changes are saved on this device'),
        findsOneWidget,
      );

      sync.emit(const SyncState(status: SyncStatus.retrying('api.server')));
      await tester.pump();
      expect(find.text('RETRYING'), findsOneWidget);
      expect(
        find.text('Could not reach the server. Retrying automatically.'),
        findsOneWidget,
      );

      sync.emit(const SyncState(pendingCount: 3));
      await tester.pump();
      expect(find.text('3 PENDING'), findsOneWidget);
      expect(find.text('3 changes waiting to sync'), findsOneWidget);
      expect(find.text('3 CHANGES WAITING'), findsOneWidget);
    });

    testWidgets('lists pending outbox rows with UP tile, labels and meta', (
      tester,
    ) async {
      final db = openTestDatabase();
      addTearDown(db.close);
      await _seedPendingSyncData(db);
      final sync = _TestSyncController(const SyncState(pendingCount: 2));
      await _pumpSheet(
        tester,
        const SyncStatusSheet(),
        db: db,
        syncState: const SyncState(pendingCount: 2),
        syncController: sync,
      );
      await tester.pumpAndSettle();

      expect(find.text('WAITING TO SYNC'), findsOneWidget);
      expect(find.text('OUTBOX'), findsOneWidget);
      expect(find.text('UP'), findsNWidgets(2));
      expect(find.text('Dinner at Time Out Market'), findsOneWidget);
      expect(find.text('Alice → Bob'), findsOneWidget);
      expect(find.text('LISBON WEEKEND · EDIT'), findsOneWidget);
      expect(find.text('LISBON WEEKEND · PAYMENT'), findsOneWidget);
    });

    testWidgets('Sync now reports a failure notice', (tester) async {
      final db = openTestDatabase();
      addTearDown(db.close);
      final sync = _FailingSyncController();
      final container = await _pumpSheet(
        tester,
        const NoticeToastOverlay(
          child: SizedBox.expand(child: SyncStatusSheet()),
        ),
        db: db,
        syncState: const SyncState(),
        syncController: sync,
      );

      await tester.tap(find.byKey(const Key('sync-sheet-sync-now')));
      await tester.pumpAndSettle();
      expect(
        container.read(noticeControllerProvider).current,
        const SyncFailedNotice(),
      );
      expect(
        find.text("Couldn't sync. Your changes are safe on this device."),
        findsOneWidget,
      );
    });

    testWidgets('Sync now while offline reports a failure notice', (
      tester,
    ) async {
      final db = openTestDatabase();
      addTearDown(db.close);
      final sync = _TestSyncController(
        const SyncState(status: SyncStatus.offline()),
      );
      final container = await _pumpSheet(
        tester,
        const NoticeToastOverlay(
          child: SizedBox.expand(child: SyncStatusSheet()),
        ),
        db: db,
        syncState: const SyncState(status: SyncStatus.offline()),
        syncController: sync,
      );

      await tester.tap(find.byKey(const Key('sync-sheet-sync-now')));
      await tester.pumpAndSettle();
      expect(
        container.read(noticeControllerProvider).current,
        const SyncFailedNotice(),
      );
      expect(
        find.text("Couldn't sync. Your changes are safe on this device."),
        findsOneWidget,
      );
    });

    testWidgets('renders pending sheet at 200% text scale without overflow', (
      tester,
    ) async {
      final db = openTestDatabase();
      addTearDown(db.close);
      await _seedPendingSyncData(db);
      await _pumpSheet(
        tester,
        const SyncStatusSheet(),
        db: db,
        syncState: const SyncState(pendingCount: 2),
        syncController: _TestSyncController(const SyncState(pendingCount: 2)),
        textScale: 2,
        reducedMotion: true,
      );
      expect(find.byKey(const Key('sync-status-sheet')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('SignoutSheet', () {
    testWidgets('pending state shows exact copy and Sync now drains to clean '
        'without auto sign-out', (tester) async {
      final db = openTestDatabase();
      addTearDown(db.close);
      final sync = _DrainingSyncController(const SyncState(pendingCount: 2));
      await _pumpSheet(
        tester,
        const SignoutSheet(),
        db: db,
        syncState: const SyncState(pendingCount: 2),
        syncController: sync,
      );

      expect(find.byKey(const Key('signout-sheet')), findsOneWidget);
      expect(find.text('UNSYNCED CHANGES'), findsOneWidget);
      expect(find.text('2 unsynced changes'), findsOneWidget);
      expect(
        find.text(
          'These changes have not reached the server yet. Sync now, or sign '
          'out and discard them from this device.',
        ),
        findsOneWidget,
      );
      expect(find.text('2 CHANGES · SYNC NOW'), findsOneWidget);
      expect(find.text('SIGN OUT AND DISCARD 2 CHANGES'), findsOneWidget);
      expect(find.text('CANCEL'), findsOneWidget);

      await tester.tap(find.byKey(const Key('signout-sync-now')));
      await tester.pumpAndSettle();

      expect(sync.calls, <String>['syncNow']);
      expect(find.text('ACCOUNT'), findsOneWidget);
      expect(find.text('Sign out?'), findsOneWidget);
      expect(
        find.text(
          'Your changes are synced. Signing out clears this device’s local '
          'database.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('signout-clean')), findsOneWidget);
      expect(find.byKey(const Key('signout-discard')), findsNothing);
    });

    testWidgets('Sync now failure shows inline sync error and keeps pending', (
      tester,
    ) async {
      final db = openTestDatabase();
      addTearDown(db.close);
      final sync = _FailingSyncController(const SyncState(pendingCount: 2));
      final container = await _pumpSheet(
        tester,
        const SignoutSheet(),
        db: db,
        syncState: const SyncState(pendingCount: 2),
        syncController: sync,
      );

      await tester.tap(find.byKey(const Key('signout-sync-now')));
      await tester.pumpAndSettle();

      expect(
        container.read(noticeControllerProvider).current,
        const SyncFailedNotice(),
      );
      expect(
        find.text("Couldn't sync. Your changes are safe on this device."),
        findsOneWidget,
      );
      expect(find.byKey(const Key('signout-discard')), findsOneWidget);
      expect(find.text('2 unsynced changes'), findsOneWidget);
    });

    testWidgets('Sync now while offline shows retry error and keeps discard', (
      tester,
    ) async {
      final db = openTestDatabase();
      addTearDown(db.close);
      final sync = _TestSyncController(
        const SyncState(status: SyncStatus.offline(), pendingCount: 2),
      );
      final container = await _pumpSheet(
        tester,
        const SignoutSheet(),
        db: db,
        syncState: const SyncState(pendingCount: 2),
        syncController: sync,
      );

      await tester.tap(find.byKey(const Key('signout-sync-now')));
      await tester.pumpAndSettle();

      expect(
        container.read(noticeControllerProvider).current,
        const SyncFailedNotice(),
      );
      expect(
        find.text("Couldn't sync. Your changes are safe on this device."),
        findsOneWidget,
      );
      expect(find.byKey(const Key('signout-discard')), findsOneWidget);
    });

    testWidgets('sign-out failure shows inline error, keeps data and typed '
        'notice', (tester) async {
      final db = openTestDatabase();
      addTearDown(db.close);
      final sync = _TestSyncController(const SyncState(pendingCount: 1));
      final container = await _pumpSheet(
        tester,
        const SignoutSheet(),
        db: db,
        syncState: const SyncState(pendingCount: 1),
        syncController: sync,
        extra: <Override>[
          authRepositoryProvider.overrideWith(_FailingAuthRepository.new),
        ],
      );

      await tester.tap(find.byKey(const Key('signout-discard')));
      await tester.pumpAndSettle();

      expect(
        container.read(noticeControllerProvider).current,
        const SignOutFailedNotice(),
      );
      expect(
        find.text(
          "Couldn't sign out. Your session and data are still on this device.",
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('signout-sheet')), findsOneWidget);
      expect(find.byKey(const Key('signout-discard')), findsOneWidget);
    });

    testWidgets('clean state shows Sign out and Cancel', (tester) async {
      final db = openTestDatabase();
      addTearDown(db.close);
      final sync = _TestSyncController(const SyncState());
      await _pumpSheet(
        tester,
        const SignoutSheet(),
        db: db,
        syncState: const SyncState(),
        syncController: sync,
      );

      expect(find.text('ACCOUNT'), findsOneWidget);
      expect(find.text('Sign out?'), findsOneWidget);
      expect(find.byKey(const Key('signout-clean')), findsOneWidget);
      expect(find.byKey(const Key('signout-cancel')), findsOneWidget);
      expect(find.byKey(const Key('signout-discard')), findsNothing);
      expect(find.byKey(const Key('signout-sync-now')), findsNothing);
    });

    testWidgets('discard wipes DB, preserves device meta, unregisters device '
        'and lands on Welcome with one notice', (tester) async {
      final unregisters =
          <({String baseUrl, String installationId, String accessToken})>[];
      final harness = await AuthHarness.start(
        initialGateway: FakeAuthGateway(restoredSession: _session),
        extraOverrides: <Override>[
          accountServerHostProvider.overrideWith(
            (ref) async => 'api.example.com',
          ),
          syncControllerProvider.overrideWith(
            () => _TestSyncController(const SyncState(pendingCount: 1)),
          ),
        ],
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
      final db = harness.db;
      await seedAccountProfile(db);
      await seedGroup(db, id: 'g1', name: 'Lisbon Weekend');
      await seedMember(db, groupId: 'g1', userId: 'user-1', role: 'owner');
      await db.outboxDao.upsert(
        scopeKey: OutboxScopeKeys.group('g1'),
        entityType: OutboxEntityTypes.group,
        entityId: 'g1',
        groupId: 'g1',
        op: OutboxOps.create,
        payload: '{}',
      );
      await db.localMetaDao.set(
        LocalMetaKeys.serverUrl,
        'https://api.example.com',
      );
      await db.localMetaDao.set(LocalMetaKeys.installationId, 'install-1');
      await harness.pumpApp(tester, route: '/account');

      final signOutRow = find.byKey(const Key('account-row-sign-out'));
      await tester.ensureVisible(signOutRow);
      await tester.tap(signOutRow);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('signout-sheet')), findsOneWidget);

      await tester.tap(find.byKey(const Key('signout-discard')));
      await tester.pumpAndSettle();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pumpAndSettle();

      expect(harness.path, '/welcome');
      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(
        harness.container.read(authControllerProvider),
        isA<AuthSignedOut>(),
      );
      expect(await db.profilesDao.getProfile('user-1'), isNull);
      expect(await db.groupsDao.getGroup('g1'), isNull);
      expect(await db.outboxDao.getAll(), isEmpty);
      expect(
        await db.localMetaDao.get(LocalMetaKeys.serverUrl),
        'https://api.example.com',
      );
      expect(
        await db.localMetaDao.get(LocalMetaKeys.installationId),
        'install-1',
      );
      expect(unregisters, hasLength(1));
      expect(unregisters.single.installationId, 'install-1');
      expect(unregisters.single.accessToken, 'access-token-1');
      expect(
        harness.container.read(noticeControllerProvider).current,
        const SignedOutDiscardedNotice(),
      );
      expect(
        find.text('Signed out. Unsynced changes were discarded.'),
        findsOneWidget,
      );
      expect(find.byType(TeiloNoticeToast), findsOneWidget);
      expect(find.byKey(const Key('account-notice')), findsNothing);
    });

    testWidgets('clean sign-out wipes local data and lands on Welcome', (
      tester,
    ) async {
      final harness = await AuthHarness.start(
        initialGateway: FakeAuthGateway(restoredSession: _session),
        extraOverrides: <Override>[
          accountServerHostProvider.overrideWith(
            (ref) async => 'api.teilo.app',
          ),
          syncControllerProvider.overrideWith(
            () => _TestSyncController(const SyncState()),
          ),
        ],
      );
      final db = harness.db;
      await seedAccountProfile(db);
      await seedGroup(db, id: 'g1', name: 'Lisbon Weekend');
      await seedMember(db, groupId: 'g1', userId: 'user-1', role: 'owner');
      await db.localMetaDao.set(
        LocalMetaKeys.serverUrl,
        'https://api.teilo.app',
      );
      await db.localMetaDao.set(LocalMetaKeys.installationId, 'install-1');
      await harness.pumpApp(tester, route: '/account');

      final signOutRow = find.byKey(const Key('account-row-sign-out'));
      await tester.ensureVisible(signOutRow);
      await tester.tap(signOutRow);
      await tester.pumpAndSettle();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pumpAndSettle();

      expect(harness.path, '/welcome');
      expect(
        harness.container.read(authControllerProvider),
        isA<AuthSignedOut>(),
      );
      expect(await db.profilesDao.getProfile('user-1'), isNull);
      expect(await db.outboxDao.getAll(), isEmpty);
      expect(
        await db.localMetaDao.get(LocalMetaKeys.serverUrl),
        'https://api.teilo.app',
      );
      expect(
        await db.localMetaDao.get(LocalMetaKeys.installationId),
        'install-1',
      );
      expect(harness.gateway.signOutCalls, 1);
      expect(harness.container.read(noticeControllerProvider).isEmpty, isTrue);
    });

    testWidgets('pending sheet suppresses root notice until modal closes', (
      tester,
    ) async {
      final harness = await AuthHarness.start(
        initialGateway: FakeAuthGateway(restoredSession: _session),
        extraOverrides: <Override>[
          accountServerHostProvider.overrideWith(
            (ref) async => 'api.example.com',
          ),
          syncControllerProvider.overrideWith(
            () => _FailingSyncController(const SyncState(pendingCount: 1)),
          ),
        ],
      );
      final db = harness.db;
      await seedAccountProfile(db);
      await seedGroup(db, id: 'g1', name: 'Lisbon Weekend');
      await seedMember(db, groupId: 'g1', userId: 'user-1', role: 'owner');
      await db.outboxDao.upsert(
        scopeKey: OutboxScopeKeys.group('g1'),
        entityType: OutboxEntityTypes.group,
        entityId: 'g1',
        groupId: 'g1',
        op: OutboxOps.create,
        payload: '{}',
      );
      await harness.pumpApp(tester, route: '/account');

      final signOutRow = find.byKey(const Key('account-row-sign-out'));
      await tester.ensureVisible(signOutRow);
      await tester.tap(signOutRow);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('signout-sheet')), findsOneWidget);

      await tester.tap(find.byKey(const Key('signout-sync-now')));
      await tester.pumpAndSettle();

      expect(find.byType(TeiloNoticeToast), findsNothing);
      expect(
        find.text("Couldn't sync. Your changes are safe on this device."),
        findsOneWidget,
      );
      expect(
        harness.container.read(authControllerProvider),
        isA<AuthSignedIn>(),
      );
      expect(await db.groupsDao.getGroup('g1'), isNotNull);
      expect(await db.outboxDao.getAll(), hasLength(1));

      await tester.tap(find.byKey(const Key('signout-cancel')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('signout-sheet')), findsNothing);
      expect(find.byType(TeiloNoticeToast), findsOneWidget);
      expect(
        find.text("Couldn't sync. Your changes are safe on this device."),
        findsOneWidget,
      );
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.byType(TeiloNoticeToast), findsNothing);
      expect(await db.groupsDao.getGroup('g1'), isNotNull);
    });

    testWidgets('discard replaces a stale current notice with the signed-out '
        'notice', (tester) async {
      final harness = await AuthHarness.start(
        initialGateway: FakeAuthGateway(restoredSession: _session),
        extraOverrides: <Override>[
          accountServerHostProvider.overrideWith(
            (ref) async => 'api.example.com',
          ),
          syncControllerProvider.overrideWith(
            () => _TestSyncController(const SyncState(pendingCount: 1)),
          ),
        ],
      );
      final db = harness.db;
      await seedAccountProfile(db);
      await seedGroup(db, id: 'g1', name: 'Lisbon Weekend');
      await seedMember(db, groupId: 'g1', userId: 'user-1', role: 'owner');
      await db.outboxDao.upsert(
        scopeKey: OutboxScopeKeys.group('g1'),
        entityType: OutboxEntityTypes.group,
        entityId: 'g1',
        groupId: 'g1',
        op: OutboxOps.create,
        payload: '{}',
      );
      await harness.pumpApp(tester, route: '/account');
      harness.container
          .read(noticeControllerProvider.notifier)
          .enqueue(const NoticeEvent.syncFailed());
      await tester.pumpAndSettle();
      expect(
        find.text("Couldn't sync. Your changes are safe on this device."),
        findsOneWidget,
      );

      final signOutRow = find.byKey(const Key('account-row-sign-out'));
      await tester.ensureVisible(signOutRow);
      await tester.tap(signOutRow);
      await tester.pumpAndSettle();
      expect(find.byType(TeiloNoticeToast), findsNothing);
      await tester.tap(find.byKey(const Key('signout-discard')));
      await tester.pumpAndSettle();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pumpAndSettle();

      expect(harness.path, '/welcome');
      final state = harness.container.read(noticeControllerProvider);
      expect(state.current, const SignedOutDiscardedNotice());
      expect(state.queue, isEmpty);
      expect(
        find.text('Signed out. Unsynced changes were discarded.'),
        findsOneWidget,
      );
      expect(
        find.text("Couldn't sync. Your changes are safe on this device."),
        findsNothing,
      );
    });

    testWidgets('clean sign-out failure keeps session and shows typed notice', (
      tester,
    ) async {
      final harness = await AuthHarness.start(
        initialGateway: FakeAuthGateway(restoredSession: _session),
        extraOverrides: <Override>[
          accountServerHostProvider.overrideWith(
            (ref) async => 'api.example.com',
          ),
          syncControllerProvider.overrideWith(
            () => _TestSyncController(const SyncState()),
          ),
          authRepositoryProvider.overrideWith(_FailingAuthRepository.new),
        ],
      );
      final db = harness.db;
      await seedAccountProfile(db);
      await seedGroup(db, id: 'g1', name: 'Lisbon Weekend');
      await seedMember(db, groupId: 'g1', userId: 'user-1', role: 'owner');
      await harness.pumpApp(tester, route: '/account');

      final signOutRow = find.byKey(const Key('account-row-sign-out'));
      await tester.ensureVisible(signOutRow);
      await tester.tap(signOutRow);
      await tester.pumpAndSettle();

      expect(harness.path, '/account');
      expect(
        harness.container.read(authControllerProvider),
        isA<AuthSignedIn>(),
      );
      expect(await db.profilesDao.getProfile('user-1'), isNotNull);
      expect(await db.groupsDao.getGroup('g1'), isNotNull);
      expect(
        harness.container.read(noticeControllerProvider).current,
        const SignOutFailedNotice(),
      );
      expect(
        find.text(
          "Couldn't sign out. Your session and data are still on this device.",
        ),
        findsOneWidget,
      );
      expect(find.text('UNSYNCED CHANGES ARE CHECKED FIRST'), findsOneWidget);
    });

    testWidgets('clean sign-out row shows busy disabled state while draining', (
      tester,
    ) async {
      final sync = _GatedSyncController(const SyncState());
      final harness = await AuthHarness.start(
        initialGateway: FakeAuthGateway(restoredSession: _session),
        extraOverrides: <Override>[
          accountServerHostProvider.overrideWith(
            (ref) async => 'api.example.com',
          ),
          syncControllerProvider.overrideWith(() => sync),
        ],
      );
      final db = harness.db;
      await seedAccountProfile(db);
      await harness.pumpApp(tester, route: '/account');

      final signOutRow = find.byKey(const Key('account-row-sign-out'));
      await tester.ensureVisible(signOutRow);
      await tester.tap(signOutRow);
      await tester.pump();

      expect(find.text('SIGNING OUT…'), findsOneWidget);
      await tester.tap(signOutRow);
      await tester.pump();
      expect(sync.calls, <String>['syncNow']);

      sync.gate.complete();
      await tester.pumpAndSettle();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pumpAndSettle();
      expect(harness.path, '/welcome');
    });

    testWidgets('Account sync status row opens sheet and Done closes it', (
      tester,
    ) async {
      final harness = await AuthHarness.start(
        initialGateway: FakeAuthGateway(restoredSession: _session),
        extraOverrides: <Override>[
          accountServerHostProvider.overrideWith(
            (ref) async => 'api.teilo.app',
          ),
          syncControllerProvider.overrideWith(
            () => _TestSyncController(const SyncState()),
          ),
        ],
      );
      final db = harness.db;
      await seedAccountProfile(db);
      await harness.pumpApp(tester, route: '/account');

      final syncRow = find.byKey(const Key('account-row-sync'));
      await tester.ensureVisible(syncRow);
      await tester.tap(syncRow);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('sync-status-sheet')), findsOneWidget);

      await tester.tap(find.byKey(const Key('sync-sheet-done')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('sync-status-sheet')), findsNothing);
      expect(harness.path, '/account');
    });

    testWidgets('offline pending sheet keeps discard available', (
      tester,
    ) async {
      final db = openTestDatabase();
      addTearDown(db.close);
      await _pumpSheet(
        tester,
        const SignoutSheet(),
        db: db,
        syncState: const SyncState(pendingCount: 3),
        syncController: _TestSyncController(
          const SyncState(status: SyncStatus.offline(), pendingCount: 3),
        ),
      );

      expect(find.text('3 unsynced changes'), findsOneWidget);
      expect(find.byKey(const Key('signout-discard')), findsOneWidget);
      expect(find.byKey(const Key('signout-sync-now')), findsOneWidget);
    });

    testWidgets('sign-out sheet renders at 200% text scale without overflow', (
      tester,
    ) async {
      final db = openTestDatabase();
      addTearDown(db.close);
      await _pumpSheet(
        tester,
        const SignoutSheet(),
        db: db,
        syncState: const SyncState(pendingCount: 2),
        syncController: _TestSyncController(const SyncState(pendingCount: 2)),
        textScale: 2,
        reducedMotion: true,
      );
      expect(find.byKey(const Key('signout-sheet')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Sheet goldens', () {
    const platforms = <TargetPlatform>[
      TargetPlatform.iOS,
      TargetPlatform.android,
    ];

    const pendingItems = <PendingOutboxItem>[
      PendingOutboxItem(
        localSeq: 1,
        entityType: OutboxEntityTypes.expense,
        entityId: 'e1',
        groupId: 'g1',
        label: 'Dinner at Time Out Market',
        groupName: 'Lisbon Weekend',
        meta: 'Lisbon Weekend · Edit',
        isPayment: false,
      ),
      PendingOutboxItem(
        localSeq: 2,
        entityType: OutboxEntityTypes.settlement,
        entityId: 's1',
        groupId: 'g1',
        label: 'Alice → Bob',
        groupName: 'Lisbon Weekend',
        meta: 'Lisbon Weekend · Payment',
        isPayment: true,
      ),
    ];

    Widget goldenSheet(
      Widget child, {
      SyncState syncState = const SyncState(),
      List<PendingOutboxItem> items = const <PendingOutboxItem>[],
    }) {
      return ProviderScope(
        overrides: <Override>[
          syncControllerProvider.overrideWith(
            () => _TestSyncController(syncState),
          ),
          syncClockProvider.overrideWithValue(
            FakeClock(initialTime: DateTime(2026, 12, 19, 12)),
          ),
          pendingOutboxItemsProvider.overrideWithValue(
            AsyncValue<List<PendingOutboxItem>>.data(items),
          ),
        ],
        child: Scaffold(backgroundColor: TeiloColors.graphite, body: child),
      );
    }

    final syncedAt = DateTime.utc(2026, 12, 19, 11, 59);

    goldenTest(
      'sync_status_idle',
      (context) => goldenSheet(
        const SyncStatusSheet(),
        syncState: SyncState(lastSyncedAt: syncedAt),
      ),
      platforms: platforms,
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) async {
        await tester.pumpAndSettle();
      },
    );

    goldenTest(
      'sync_status_syncing',
      (context) => goldenSheet(
        const SyncStatusSheet(),
        syncState: SyncState(
          status: const SyncStatus.syncing(),
          lastSyncedAt: syncedAt,
        ),
      ),
      platforms: platforms,
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) async {
        await tester.pumpAndSettle();
      },
    );

    goldenTest(
      'sync_status_pending',
      (context) => goldenSheet(
        const SyncStatusSheet(),
        syncState: SyncState(lastSyncedAt: syncedAt, pendingCount: 2),
        items: pendingItems,
      ),
      platforms: platforms,
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) async {
        await tester.pumpAndSettle();
      },
    );

    goldenTest(
      'sync_status_offline',
      (context) => goldenSheet(
        const SyncStatusSheet(),
        syncState: SyncState(
          status: const SyncStatus.offline(),
          lastSyncedAt: syncedAt,
          pendingCount: 2,
        ),
        items: pendingItems,
      ),
      platforms: platforms,
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) async {
        await tester.pumpAndSettle();
      },
    );

    goldenTest(
      'sync_status_retrying',
      (context) => goldenSheet(
        const SyncStatusSheet(),
        syncState: SyncState(
          status: const SyncStatus.retrying('api.server'),
          lastSyncedAt: syncedAt,
          pendingCount: 2,
        ),
        items: pendingItems,
      ),
      platforms: platforms,
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) async {
        await tester.pumpAndSettle();
      },
    );

    goldenTest(
      'signout_pending',
      (context) => goldenSheet(
        const SignoutSheet(),
        syncState: const SyncState(
          status: SyncStatus.offline(),
          pendingCount: 2,
        ),
      ),
      platforms: platforms,
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) async {
        await tester.pumpAndSettle();
      },
    );

    goldenTest(
      'signout_clean',
      (context) => goldenSheet(const SignoutSheet()),
      platforms: platforms,
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) async {
        await tester.pumpAndSettle();
      },
    );
  });
}
