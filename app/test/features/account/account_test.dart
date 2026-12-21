import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show LicenseRegistry;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/api/api.dart' as api;
import 'package:teilo/core/api/models/accounts.dart' as models;
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/auth/auth_gateway.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/sync/mutation_writer.dart';
import 'package:teilo/core/sync/notice_controller.dart';
import 'package:teilo/core/sync/outbox.dart';
import 'package:teilo/core/sync/push_engine.dart';
import 'package:teilo/core/sync/sync_controller.dart';
import 'package:teilo/core/sync/sync_state.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/account/data/account_repository.dart';
import 'package:teilo/features/account/presentation/about_screen.dart';
import 'package:teilo/features/account/presentation/account_screen.dart';
import 'package:teilo/features/account/presentation/left_groups_screen.dart';
import 'package:teilo/features/account/presentation/notification_settings_screen.dart';
import 'package:teilo/features/account/presentation/profile_edit_screen.dart';
import 'package:teilo/features/auth/presentation/welcome_screen.dart';
import 'package:teilo/features/common/presentation/notice_copy.dart';

import '../../app/router_test_helpers.dart';
import '../../support/fake_api.dart';
import '../../support/fake_auth_gateway.dart';
import '../../support/golden.dart';
import '../auth/auth_test_helpers.dart';
import '../groups/groups_test_helpers.dart';
import 'account_test_helpers.dart';

const AuthSession _session = AuthSession(
  userId: 'user-1',
  accessToken: 'access-token-1',
  refreshToken: 'refresh-token-1',
  email: 'alice@example.com',
);

Future<void> _settleLicenseList(WidgetTester tester) async {
  await tester.pump();
  for (var index = 0; index < 30; index++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

class _FailingAccountRepository extends AccountRepository {
  new(AppDatabase db)
    : super(
        db: db,
        userId: 'user-1',
        writer: MutationWriter(
          db: db,
          userId: 'user-1',
          kickSync: () {},
          clock: testGroupsClock(),
        ),
        clock: testGroupsClock(),
        apiClient: () => null,
        signOut: () async {},
        enqueueNotice: (_) {},
        attachedServerUrl: () => 'https://api.teilo.app',
      );

  @override
  Future<void> saveProfile({
    required String displayName,
    required int avatarColor,
  }) async {
    throw StateError('profile save failed');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CurrencyCatalog catalog;
  setUpAll(() async {
    catalog = await CurrencyCatalog.fromAsset();
  });

  AccountRepository repositoryFor(
    AppDatabase db, {
    FakeApi? apiClient,
    Future<void> Function()? signOut,
    void Function(NoticeEvent)? onNotice,
    void Function(bool Function(NoticeEvent event))? removeNotices,
    String Function()? attachedServerUrl,
  }) {
    return AccountRepository(
      db: db,
      userId: 'user-1',
      writer: MutationWriter(
        db: db,
        userId: 'user-1',
        kickSync: () {},
        clock: testGroupsClock(),
      ),
      clock: testGroupsClock(),
      apiClient: () => apiClient,
      signOut: signOut ?? () async {},
      enqueueNotice: onNotice ?? (_) {},
      removeNotices: removeNotices,
      attachedServerUrl: attachedServerUrl ?? () => 'https://api.teilo.app',
    );
  }

  group('AccountRepository profile and preferences', () {
    test('saveProfile writes local profile and full UpdateMeRequest outbox '
        'with base_version', () async {
      final db = openGroupsTestDb();
      await seedAccountProfile(
        db,
        displayName: 'Alice',
        avatarColor: 3,
        version: 4,
        prefs: const models.NotificationPrefs(
          expenseAdded: true,
          expenseUpdated: false,
          expenseDeleted: true,
          settlementRecorded: true,
          commentAdded: false,
          memberJoined: true,
        ),
      );
      final repo = repositoryFor(db);

      await repo.saveProfile(
        displayName: '  Alice Lindqvist  ',
        avatarColor: 1,
      );

      final profile = await db.profilesDao.getProfile('user-1');
      expect(profile, isNotNull);
      expect(profile!.displayName, 'Alice Lindqvist');
      expect(profile.avatarColor, 1);
      expect(profile.email, 'alice@example.com');
      expect(profile.serverVersion, 4);
      expect(
        notificationPrefsFromJson(profile.notificationPrefs),
        const models.NotificationPrefs(
          expenseAdded: true,
          expenseUpdated: false,
          expenseDeleted: true,
          settlementRecorded: true,
          commentAdded: false,
          memberJoined: true,
        ),
      );

      final outbox = await db.outboxDao.getAll();
      expect(outbox, hasLength(1));
      final row = outbox.single;
      expect(row.scopeKey, OutboxScopeKeys.profile('user-1'));
      expect(row.entityType, OutboxEntityTypes.profile);
      expect(row.entityId, 'user-1');
      expect(row.op, OutboxOps.update);
      expect(row.baseVersion, 4);
      final payload = jsonDecode(row.payload!) as Map<String, dynamic>;
      expect(payload, <String, dynamic>{
        'display_name': 'Alice Lindqvist',
        'avatar_color': 1,
        'locale': 'en',
        'notification_prefs': <String, dynamic>{
          'expense_added': true,
          'expense_updated': false,
          'expense_deleted': true,
          'settlement_recorded': true,
          'comment_added': false,
          'member_joined': true,
        },
        'base_version': 4,
      });
    });

    test('saveProfile rejects empty or over-long display names', () async {
      final db = openGroupsTestDb();
      await seedAccountProfile(db);
      final repo = repositoryFor(db);

      await expectLater(
        repo.saveProfile(displayName: '   ', avatarColor: 0),
        throwsArgumentError,
      );
      await expectLater(
        repo.saveProfile(displayName: 'a' * 81, avatarColor: 0),
        throwsArgumentError,
      );
      expect(await db.outboxDao.getAll(), isEmpty);

      await repo.saveProfile(displayName: 'a' * 80, avatarColor: 0);
      expect(await db.outboxDao.getAll(), hasLength(1));
    });

    test('setNotificationType writes full prefs DTO and coalesces toggles '
        'with base_version', () async {
      final db = openGroupsTestDb();
      await seedAccountProfile(db, version: 6);
      final repo = repositoryFor(db);

      await repo.setNotificationType(NotificationType.expenseUpdated, false);
      await repo.setNotificationType(NotificationType.commentAdded, false);

      final profile = await db.profilesDao.getProfile('user-1');
      final prefs = notificationPrefsFromJson(profile!.notificationPrefs);
      expect(prefs.expenseUpdated, isFalse);
      expect(prefs.commentAdded, isFalse);
      expect(prefs.expenseAdded, isTrue);
      expect(prefs.memberJoined, isTrue);

      final outbox = await db.outboxDao.getAll();
      expect(outbox, hasLength(1));
      final row = outbox.single;
      expect(row.baseVersion, 6);
      final payload = jsonDecode(row.payload!) as Map<String, dynamic>;
      expect(payload['display_name'], 'Alice Lindqvist');
      expect(payload['avatar_color'], 0);
      expect(payload['locale'], 'en');
      expect(payload['base_version'], 6);
      final jsonPrefs = payload['notification_prefs'] as Map<String, dynamic>;
      expect(jsonPrefs, <String, dynamic>{
        'expense_added': true,
        'expense_updated': false,
        'expense_deleted': true,
        'settlement_recorded': true,
        'comment_added': false,
        'member_joined': true,
      });
    });

    test('defaults notification prefs to all on when stored JSON is empty', () {
      expect(notificationPrefsFromJson('{}'), allNotificationsOn);
      expect(notificationPrefsFromJson('not-json'), allNotificationsOn);
    });

    test(
      'setGroupMuted writes local flag and group_member_mute outbox',
      () async {
        final db = openGroupsTestDb();
        await seedAccountProfile(db);
        await seedGroup(db, id: 'g-eur', name: 'Lisbon Weekend');
        await seedMember(db, groupId: 'g-eur', userId: 'user-1', role: 'owner');
        final repo = repositoryFor(db);

        await repo.setGroupMuted('g-eur', true);

        final member = await db.groupMembersDao.getMember('g-eur', 'user-1');
        expect(member!.muted, isTrue);
        final outbox = await db.outboxDao.getAll();
        expect(outbox, hasLength(1));
        final row = outbox.single;
        expect(
          row.scopeKey,
          OutboxScopeKeys.groupMemberMute('g-eur', 'user-1'),
        );
        expect(row.entityType, OutboxEntityTypes.groupMember);
        expect(row.op, OutboxOps.update);
        expect(jsonDecode(row.payload!), <String, dynamic>{'muted': true});
      },
    );

    test('409 profile rejection restores via getMe and emits typed '
        'conflict notice', () async {
      final db = openGroupsTestDb();
      await seedAccountProfile(db, displayName: 'Alice', version: 2);
      final repo = repositoryFor(db);
      await repo.setNotificationType(NotificationType.commentAdded, false);

      final fakeApi = FakeApi()
        ..enqueueError(
          'updateMe',
          const api.ConflictFailure(
            problem: api.Problem(
              type: 'about:blank',
              title: 'Version conflict',
              status: 409,
              code: 'conflict_version',
            ),
            actorId: 'bob',
            currentVersion: 3,
            currentDeleted: false,
          ),
        )
        ..enqueueResult(
          'getMe',
          models.Profile(
            id: 'user-1',
            email: 'alice@example.com',
            displayName: 'Server Name',
            avatarColor: 2,
            locale: 'en',
            notificationPrefs: allNotificationsOn,
            version: 3,
            createdAt: DateTime.utc(2026),
            updatedAt: DateTime.utc(2026, 1, 2),
          ),
        );
      final notices = <NoticeEvent>[];
      final engine = PushEngine(
        db: db,
        api: fakeApi,
        userId: 'user-1',
        refresher: TestSnapshotRefresher(),
        clock: testGroupsClock(),
        onNotice: notices.add,
      );

      await engine.drain();

      expect(await db.outboxDao.getAll(), isEmpty);
      expect(fakeApi.calls.map((call) => call.operation), <String>[
        'updateMe',
        'getMe',
      ]);
      final updateCall = fakeApi.calls.first;
      final body = updateCall.body! as models.UpdateMeRequest;
      expect(body.baseVersion, 2);
      expect(body.notificationPrefs.commentAdded, isFalse);
      expect(body.notificationPrefs.expenseAdded, isTrue);
      expect(body.displayName, 'Alice');
      expect(body.avatarColor, 0);
      expect(body.locale, 'en');

      final profile = await db.profilesDao.getProfile('user-1');
      expect(profile!.displayName, 'Server Name');
      expect(profile.serverVersion, 3);
      expect(profile.avatarColor, 2);
      expect(
        notificationPrefsFromJson(profile.notificationPrefs),
        allNotificationsOn,
      );

      expect(notices, hasLength(1));
      final notice = notices.single as ConflictNotice;
      expect(notice.entityType, 'profile');
      expect(notice.actorUserId, 'bob');
      expect(notice.currentVersion, 3);
    });

    test('deleteAccount does not wipe on network failure and wipes after '
        'a 2xx delete response', () async {
      final db = openGroupsTestDb();
      await seedAccountProfile(db);
      await seedGroup(db, id: 'g-eur', name: 'Lisbon Weekend');
      await seedMember(db, groupId: 'g-eur', userId: 'user-1', role: 'owner');
      await db.outboxDao.upsert(
        scopeKey: OutboxScopeKeys.profile('user-1'),
        entityType: OutboxEntityTypes.profile,
        entityId: 'user-1',
        op: OutboxOps.update,
        payload: '{}',
      );
      final fakeApi = FakeApi();
      final log = <String>[];
      final notices = <NoticeEvent>[];
      final repo = repositoryFor(
        db,
        apiClient: fakeApi,
        signOut: () async {
          log.add('signOut');
          await db.wipeUserData();
        },
        onNotice: notices.add,
        removeNotices: notices.removeWhere,
      );

      fakeApi.enqueueError('deleteMe', const api.NetworkFailure());
      await expectLater(
        repo.deleteAccount(),
        throwsA(isA<api.NetworkFailure>()),
      );
      expect(notices, <NoticeEvent>[
        const AccountDeleteFailedNotice(offline: true),
      ]);
      expect(log, isEmpty);
      expect(await db.profilesDao.getProfile('user-1'), isNotNull);
      expect(await db.groupsDao.getGroup('g-eur'), isNotNull);
      expect(await db.outboxDao.getAll(), hasLength(1));

      fakeApi.enqueueResult('deleteMe', null);
      await repo.deleteAccount();
      expect(log, <String>['signOut']);
      expect(notices, <NoticeEvent>[const AccountDeletedNotice()]);
      expect(await db.profilesDao.getProfile('user-1'), isNull);
      expect(await db.groupsDao.getGroup('g-eur'), isNull);
      expect(await db.outboxDao.getAll(), isEmpty);
      expect(fakeApi.calls.map((call) => call.operation), <String>[
        'deleteMe',
        'deleteMe',
      ]);
      expect(fakeApi.calls.last.method, 'DELETE');
      expect(fakeApi.calls.last.path, '/v1/me');
    });

    test('resolves the server host from attached URL or local meta', () async {
      final db = openGroupsTestDb();
      await db.localMetaDao.set(
        LocalMetaKeys.serverUrl,
        'https://selfhost.example.com:8443/',
      );
      final repo = repositoryFor(db, attachedServerUrl: () => '');

      expect(
        await repo.resolveServerHost('https://api.teilo.app'),
        'selfhost.example.com:8443',
      );
      final attached = repositoryFor(
        db,
        attachedServerUrl: () => 'https://api.teilo.app',
      );
      expect(
        await attached.resolveServerHost('https://fallback.example.com'),
        'api.teilo.app',
      );
    });
  });

  group('Account notices and About asset', () {
    test('maps account lifecycle notices to localised copy', () {
      expect(
        accountNoticeCopy(enL10n(), const ProfileSavedNotice()),
        'Profile saved.',
      );
      expect(
        accountNoticeCopy(enL10n(), const AccountDeletedNotice()),
        'Your account was deleted. Group history stays correct for others.',
      );
      expect(
        accountNoticeCopy(
          enL10n(),
          const AccountDeleteFailedNotice(offline: true),
        ),
        "Couldn't delete your account. Check your connection and try again.",
      );
      expect(
        accountNoticeCopy(enL10n(), const AccountDeleteFailedNotice()),
        "Couldn't delete your account. Try again in a moment.",
      );
    });

    test('loads third-party notices from the bundled asset', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notices = await container.read(thirdPartyNoticesProvider.future);

      expect(notices, isNotEmpty);
      expect(
        notices.any(
          (notice) =>
              notice.name == 'Archivo' &&
              notice.licence == 'OFL-1.1' &&
              notice.isFontOrIcon,
        ),
        isTrue,
      );
      expect(
        notices.any(
          (notice) =>
              notice.package == 'animations' && notice.hasExternalSource,
        ),
        isTrue,
      );
    });

    test('registers bundled font, icon and package licences once', () async {
      registerThirdPartyLicenseNotices();
      registerThirdPartyLicenseNotices();

      final entries = await LicenseRegistry.licenses.toList();
      final archivo = entries
          .where((entry) => entry.packages.contains('Archivo'))
          .toList();
      expect(archivo, hasLength(1));
      final archivoText = archivo.single.paragraphs
          .map((paragraph) => paragraph.text)
          .join('\n');
      expect(archivoText, contains('SIL Open Font License'));

      final lucide = entries
          .where((entry) => entry.packages.contains('Lucide'))
          .toList();
      expect(lucide, hasLength(1));
      final lucideText = lucide.single.paragraphs
          .map((paragraph) => paragraph.text)
          .join('\n');
      expect(lucideText, contains('ISC License'));

      final animations = entries
          .where((entry) => entry.packages.contains('animations'))
          .toList();
      expect(animations, isNotEmpty);
      final animationText = animations
          .expand((entry) => entry.paragraphs)
          .map((paragraph) => paragraph.text)
          .join('\n');
      expect(animationText, contains('BSD-3-Clause'));
      expect(animationText, contains('https://pub.dev/packages/animations'));
    });
  });

  group('AccountScreen', () {
    Future<RouterHarness> pumpAccountRouter(
      WidgetTester tester, {
      required AppDatabase db,
      SyncState syncState = const SyncState(),
      List<Override> extra = const <Override>[],
    }) async {
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedIn('user-1'),
        bootState: const BootState.readyAuthenticated(testAuthUser),
        database: db,
        reducedMotion: true,
        syncState: syncState,
        extraOverrides: <Override>[
          pushPermissionStatusReaderProvider.overrideWithValue(
            () async => PushPermissionStatus.granted,
          ),
          systemSettingsOpenerProvider.overrideWithValue(() async => true),
          externalLinkOpenerProvider.overrideWithValue((uri) async => true),
          accountServerHostProvider.overrideWith(
            (ref) async => 'api.teilo.app',
          ),
          ...extra,
        ],
      );
      harness.router.go('/account');
      await tester.pumpAndSettle();
      return harness;
    }

    testWidgets(
      'renders profile, live summary counts, rows, footer and routes',
      (tester) async {
        final db = openGroupsTestDb();
        await seedAccountProfile(db);
        await seedGroup(db, id: 'g-eur', name: 'Lisbon Weekend', icon: 'plane');
        await seedMember(
          db,
          groupId: 'g-eur',
          userId: 'user-1',
          role: 'owner',
          muted: true,
        );
        await seedGroup(db, id: 'g-left', name: 'Barcelona 2025');
        await seedMember(
          db,
          groupId: 'g-left',
          userId: 'user-1',
          leftAt: DateTime.utc(2026, 11, 30),
          muted: true,
        );
        final harness = await pumpAccountRouter(tester, db: db);

        expect(find.byType(AccountScreen), findsOneWidget);
        expect(find.byKey(const Key('account-screen')), findsOneWidget);
        expect(find.text('SETTINGS'), findsOneWidget);
        expect(find.text('Account'), findsOneWidget);
        expect(find.text('Alice Lindqvist'), findsOneWidget);
        expect(find.text('ALICE@EXAMPLE.COM'), findsOneWidget);
        expect(find.text('AL'), findsOneWidget);
        expect(find.byKey(const Key('account-profile-tile')), findsOneWidget);

        expect(find.text('Profile'), findsOneWidget);
        expect(find.text('NAME, AVATAR COLOUR'), findsOneWidget);
        expect(find.text('Notifications'), findsOneWidget);
        expect(find.text('6 OF 6 TYPES ON · 1 MUTED GROUP'), findsOneWidget);
        expect(find.text('Sync status'), findsOneWidget);
        expect(find.text('UP TO DATE · LAST SYNCED JUST NOW'), findsOneWidget);
        expect(find.text('Server'), findsOneWidget);
        expect(
          find.text('API.TEILO.APP · CHANGE TO SELF-HOST'),
          findsOneWidget,
        );
        expect(find.text('Left groups'), findsOneWidget);
        expect(find.text('READ-ONLY HISTORY'), findsOneWidget);
        expect(find.text('About'), findsOneWidget);
        expect(find.text('VERSION, LICENCES, SOURCE'), findsOneWidget);
        expect(find.text('Sign out'), findsOneWidget);
        expect(find.text('UNSYNCED CHANGES ARE CHECKED FIRST'), findsOneWidget);
        expect(find.text('Delete account'), findsOneWidget);
        expect(
          find.text('ANONYMISES YOU · GROUP HISTORY STAYS CORRECT'),
          findsOneWidget,
        );
        expect(find.text('TEILO 0.1 · MIT'), findsOneWidget);
        expect(find.text('NO TELEMETRY'), findsOneWidget);

        await tester.tap(find.byKey(const Key('account-row-profile')));
        await tester.pumpAndSettle();
        expect(harness.path, '/account/profile');
        expect(find.byType(ProfileEditScreen), findsOneWidget);

        harness.router.go('/account');
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('account-row-notifications')));
        await tester.pumpAndSettle();
        expect(harness.path, '/account/notifications');
        expect(find.byType(NotificationSettingsScreen), findsOneWidget);

        harness.router.go('/account');
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('account-row-server')));
        await tester.pumpAndSettle();
        expect(harness.path, '/account/server');

        harness.router.go('/account');
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('account-row-left-groups')));
        await tester.pumpAndSettle();
        expect(harness.path, '/account/left-groups');
        expect(find.byType(LeftGroupsScreen), findsOneWidget);

        harness.router.go('/account');
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('account-row-about')));
        await tester.pumpAndSettle();
        expect(harness.path, '/account/about');
        expect(find.byType(AboutScreen), findsOneWidget);
      },
    );

    testWidgets('server subtitle stays neutral until host resolution', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedAccountProfile(db);
      final completer = Completer<String>();
      await pumpAccountScreen(
        tester,
        const AccountScreen(),
        db: db,
        catalog: catalog,
        serverHostFuture: () => completer.future,
        reducedMotion: true,
        extra: <Override>[apiBaseUrlProvider.overrideWithValue('')],
      );

      expect(find.text('CHECKING SERVER…'), findsOneWidget);
      expect(find.textContaining('CHANGE TO SELF-HOST'), findsNothing);

      completer.complete('selfhost.example.com');
      await tester.pumpAndSettle();
      expect(
        find.text('SELFHOST.EXAMPLE.COM · CHANGE TO SELF-HOST'),
        findsOneWidget,
      );
    });

    testWidgets('profile fallback initials stay neutral while loading', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await pumpAccountScreen(
        tester,
        const AccountScreen(),
        db: db,
        catalog: catalog,
        reducedMotion: true,
      );

      expect(find.text('?'), findsOneWidget);
      expect(find.text('NG'), findsNothing);
    });

    testWidgets('inline notice hides when root overlay is hosted', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedAccountProfile(db);
      final container = await pumpAccountScreen(
        tester,
        const AccountScreen(),
        db: db,
        catalog: catalog,
        reducedMotion: true,
        overlayHosted: true,
      );

      container
          .read(noticeControllerProvider.notifier)
          .enqueue(const AccountDeleteFailedNotice(offline: true));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('account-notice')), findsNothing);
    });

    testWidgets('shows live sync states and 300ms status transition', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedAccountProfile(db);
      final sync = MutableSyncController(const SyncState());
      await pumpAccountScreen(
        tester,
        const AccountScreen(),
        db: db,
        catalog: catalog,
        syncController: sync,
      );

      expect(find.text('UP TO DATE · LAST SYNCED JUST NOW'), findsOneWidget);

      sync.emit(const SyncState(status: SyncStatus.syncing()));
      await tester.pumpAndSettle();
      expect(find.text('SYNCING NOW…'), findsOneWidget);

      sync.emit(const SyncState(status: SyncStatus.offline()));
      await tester.pumpAndSettle();
      expect(find.text('OFFLINE · SAVED ON THIS DEVICE'), findsOneWidget);

      sync.emit(const SyncState(pendingCount: 3));
      await tester.pumpAndSettle();
      expect(find.text('3 CHANGES WAITING TO SYNC'), findsOneWidget);

      sync.emit(const SyncState(status: SyncStatus.retrying('network')));
      await tester.pumpAndSettle();
      expect(find.text('RETRYING · CONNECTION ISSUE'), findsOneWidget);

      final switcher = tester.widget<AnimatedSwitcher>(
        find.byKey(const Key('account-sync-subtitle-switcher')),
      );
      expect(switcher.duration, const Duration(milliseconds: 300));
    });

    testWidgets('sign out row opens pending sheet without discarding', (
      tester,
    ) async {
      final fakeApi = FakeApi();
      final harness = await AuthHarness.start(
        initialGateway: FakeAuthGateway(restoredSession: _session),
        apiClientFactory: (baseUrl, tokenProvider, onSignOut) => fakeApi,
        extraOverrides: <Override>[
          accountServerHostProvider.overrideWith(
            (ref) async => 'api.teilo.app',
          ),
          syncControllerProvider.overrideWith(
            () => MutableSyncController(const SyncState(pendingCount: 1)),
          ),
        ],
      );
      final db = harness.db;
      await seedAccountProfile(db);
      await seedGroup(db, id: 'g-eur', name: 'Lisbon Weekend');
      await seedMember(db, groupId: 'g-eur', userId: 'user-1', role: 'owner');
      await db.outboxDao.upsert(
        scopeKey: OutboxScopeKeys.profile('user-1'),
        entityType: OutboxEntityTypes.profile,
        entityId: 'user-1',
        op: OutboxOps.update,
        payload: '{}',
      );
      await harness.pumpApp(tester, route: '/account');

      final signOutRow = find.byKey(const Key('account-row-sign-out'));
      await tester.ensureVisible(signOutRow);
      await tester.pumpAndSettle();
      await tester.tap(signOutRow);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('signout-sheet')), findsOneWidget);
      await tester.tap(find.byKey(const Key('signout-cancel')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('signout-sheet')), findsNothing);
      expect(harness.path, '/account');
      expect(
        harness.container.read(authControllerProvider),
        isA<AuthSignedIn>(),
      );
      expect(await db.profilesDao.getProfile('user-1'), isNotNull);
      expect(await db.groupsDao.getGroup('g-eur'), isNotNull);
      expect(await db.outboxDao.getAll(), hasLength(1));
    });

    testWidgets('delete account requires confirmation and wipes to Welcome '
        'only after 2xx DELETE', (tester) async {
      final fakeApi = FakeApi();
      final harness = await AuthHarness.start(
        initialGateway: FakeAuthGateway(restoredSession: _session),
        apiClientFactory: (baseUrl, tokenProvider, onSignOut) => fakeApi,
        extraOverrides: <Override>[
          accountServerHostProvider.overrideWith(
            (ref) async => 'api.teilo.app',
          ),
        ],
      );
      final db = harness.db;
      await seedAccountProfile(db);
      await seedGroup(db, id: 'g-eur', name: 'Lisbon Weekend');
      await seedMember(db, groupId: 'g-eur', userId: 'user-1', role: 'owner');
      await db.outboxDao.upsert(
        scopeKey: OutboxScopeKeys.profile('user-1'),
        entityType: OutboxEntityTypes.profile,
        entityId: 'user-1',
        op: OutboxOps.update,
        payload: '{}',
      );
      await db.localMetaDao.set(
        LocalMetaKeys.serverUrl,
        'https://api.teilo.app',
      );
      await db.localMetaDao.set(LocalMetaKeys.installationId, 'install-1');
      await harness.pumpApp(tester, route: '/account');
      expect(find.byType(AccountScreen), findsOneWidget);

      final deleteRow = find.byKey(const Key('account-row-delete-account'));
      await tester.ensureVisible(deleteRow);
      await tester.pumpAndSettle();
      await tester.tap(deleteRow);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('confirm-sheet')), findsOneWidget);
      expect(find.text('Delete your account?'), findsOneWidget);
      expect(
        find.text(
          'This is permanent. Your profile is anonymised to “Deleted user”, '
          'your email and devices are removed, and historical expenses stay '
          'correct for other members.',
        ),
        findsOneWidget,
      );
      expect(find.text('DELETE ACCOUNT'), findsWidgets);
      await tester.tap(find.byKey(const Key('confirm-cancel')));
      await tester.pumpAndSettle();
      expect(harness.path, '/account');
      expect(
        fakeApi.calls.where((call) => call.operation == 'deleteMe'),
        isEmpty,
      );
      expect(await db.profilesDao.getProfile('user-1'), isNotNull);

      fakeApi.enqueueResult('deleteMe', null);
      await tester.ensureVisible(deleteRow);
      await tester.pumpAndSettle();
      await tester.tap(deleteRow);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm-cta')));
      await tester.pumpAndSettle();

      final deleteCalls = fakeApi.calls
          .where((call) => call.operation == 'deleteMe')
          .toList();
      expect(deleteCalls, hasLength(1));
      expect(deleteCalls.single.method, 'DELETE');
      expect(deleteCalls.single.path, '/v1/me');
      expect(harness.path, '/welcome');
      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(
        harness.container.read(authControllerProvider),
        isA<AuthSignedOut>(),
      );
      expect(await db.profilesDao.getProfile('user-1'), isNull);
      expect(await db.groupsDao.getGroup('g-eur'), isNull);
      expect(await db.outboxDao.getAll(), isEmpty);
      expect(
        await db.localMetaDao.get(LocalMetaKeys.serverUrl),
        'https://api.teilo.app',
      );
      expect(
        harness.container.read(noticeControllerProvider).current,
        const AccountDeletedNotice(),
      );
    });

    testWidgets('offline delete keeps session and data with typed notice', (
      tester,
    ) async {
      final fakeApi = FakeApi();
      final harness = await AuthHarness.start(
        initialGateway: FakeAuthGateway(restoredSession: _session),
        apiClientFactory: (baseUrl, tokenProvider, onSignOut) => fakeApi,
        extraOverrides: <Override>[
          accountServerHostProvider.overrideWith(
            (ref) async => 'api.teilo.app',
          ),
        ],
      );
      final db = harness.db;
      await seedAccountProfile(db);
      await seedGroup(db, id: 'g-eur', name: 'Lisbon Weekend');
      await seedMember(db, groupId: 'g-eur', userId: 'user-1', role: 'owner');
      await db.outboxDao.upsert(
        scopeKey: OutboxScopeKeys.profile('user-1'),
        entityType: OutboxEntityTypes.profile,
        entityId: 'user-1',
        op: OutboxOps.update,
        payload: '{}',
      );
      await harness.pumpApp(tester, route: '/account');

      fakeApi.enqueueError('deleteMe', const api.NetworkFailure());
      final deleteRow = find.byKey(const Key('account-row-delete-account'));
      await tester.ensureVisible(deleteRow);
      await tester.pumpAndSettle();
      await tester.tap(deleteRow);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm-cta')));
      await tester.pumpAndSettle();

      expect(harness.path, '/account');
      expect(find.byType(AccountScreen), findsOneWidget);
      expect(
        harness.container.read(authControllerProvider),
        isA<AuthSignedIn>(),
      );
      expect(await db.profilesDao.getProfile('user-1'), isNotNull);
      expect(await db.groupsDao.getGroup('g-eur'), isNotNull);
      expect(await db.outboxDao.getAll(), hasLength(1));
      final notice = harness.container.read(noticeControllerProvider).current;
      expect(notice, isA<AccountDeleteFailedNotice>());
      expect((notice! as AccountDeleteFailedNotice).offline, isTrue);
      expect(
        find.text(
          "Couldn't delete your account. Check your connection and try again.",
        ),
        findsOneWidget,
      );
    });

    testWidgets('server delete failure uses non-offline copy', (tester) async {
      final fakeApi = FakeApi();
      final harness = await AuthHarness.start(
        initialGateway: FakeAuthGateway(restoredSession: _session),
        apiClientFactory: (baseUrl, tokenProvider, onSignOut) => fakeApi,
        extraOverrides: <Override>[
          accountServerHostProvider.overrideWith(
            (ref) async => 'api.teilo.app',
          ),
        ],
      );
      final db = harness.db;
      await seedAccountProfile(db);
      await harness.pumpApp(tester, route: '/account');

      fakeApi.enqueueError(
        'deleteMe',
        const api.ServerFailure(statusCode: 500),
      );
      final deleteRow = find.byKey(const Key('account-row-delete-account'));
      await tester.ensureVisible(deleteRow);
      await tester.pumpAndSettle();
      await tester.tap(deleteRow);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm-cta')));
      await tester.pumpAndSettle();

      final notice = harness.container.read(noticeControllerProvider).current;
      expect(notice, isA<AccountDeleteFailedNotice>());
      expect((notice! as AccountDeleteFailedNotice).offline, isFalse);
      expect(
        find.text("Couldn't delete your account. Try again in a moment."),
        findsOneWidget,
      );
    });

    testWidgets('delete failure then retry success clears failed notice', (
      tester,
    ) async {
      final fakeApi = FakeApi();
      final harness = await AuthHarness.start(
        initialGateway: FakeAuthGateway(restoredSession: _session),
        apiClientFactory: (baseUrl, tokenProvider, onSignOut) => fakeApi,
        extraOverrides: <Override>[
          accountServerHostProvider.overrideWith(
            (ref) async => 'api.teilo.app',
          ),
        ],
      );
      final db = harness.db;
      await seedAccountProfile(db);
      await harness.pumpApp(tester, route: '/account');

      fakeApi.enqueueError('deleteMe', const api.NetworkFailure());
      final deleteRow = find.byKey(const Key('account-row-delete-account'));
      await tester.ensureVisible(deleteRow);
      await tester.pumpAndSettle();
      await tester.tap(deleteRow);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm-cta')));
      await tester.pumpAndSettle();
      expect(
        harness.container.read(noticeControllerProvider).current,
        isA<AccountDeleteFailedNotice>(),
      );

      fakeApi.enqueueResult('deleteMe', null);
      await tester.tap(deleteRow);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm-cta')));
      await tester.pumpAndSettle();

      expect(harness.path, '/welcome');
      final state = harness.container.read(noticeControllerProvider);
      expect(state.current, const AccountDeletedNotice());
      expect(state.queue, isEmpty);
    });

    testWidgets('account screen renders at 200% text scale without overflow', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedAccountProfile(db);
      await pumpAccountScreen(
        tester,
        const AccountScreen(),
        db: db,
        catalog: catalog,
        textScale: 2,
        reducedMotion: true,
      );
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('account-screen')), findsOneWidget);
    });
  });

  group('ProfileEditScreen', () {
    testWidgets('renders live preview, fields, swatches, read-only email and '
        'validates empty names', (tester) async {
      final semantics = tester.ensureSemantics();
      final db = openGroupsTestDb();
      await seedAccountProfile(db);
      await pumpAccountScreen(
        tester,
        const ProfileEditScreen(),
        db: db,
        catalog: catalog,
        reducedMotion: true,
      );

      expect(find.byKey(const Key('profile-edit-screen')), findsOneWidget);
      expect(find.text('ACCOUNT'), findsOneWidget);
      expect(find.text('HOW YOU APPEAR TO GROUPS'), findsOneWidget);
      expect(find.text('Profile'), findsOneWidget);
      expect(find.byKey(const Key('profile-preview-name')), findsOneWidget);
      expect(find.text('ALICE@EXAMPLE.COM'), findsWidgets);
      expect(find.text('DISPLAY NAME'), findsOneWidget);
      expect(find.text('AVATAR COLOUR'), findsOneWidget);
      expect(find.text('DETERMINISTIC IF UNTOUCHED'), findsOneWidget);
      expect(find.text('EMAIL · READ-ONLY'), findsOneWidget);
      expect(
        find.text(
          'Email is managed by your sign-in provider. Changing it happens in '
          'Supabase Auth, not in Teilo.',
        ),
        findsOneWidget,
      );
      expect(find.byType(TeiloAvatar), findsOneWidget);
      expect(find.byKey(const Key('profile-swatch-0')), findsOneWidget);
      expect(find.byKey(const Key('profile-swatch-4')), findsOneWidget);

      final nameField = find.descendant(
        of: find.byKey(const Key('profile-name-field')),
        matching: find.byType(TextField),
      );
      await tester.enterText(nameField, 'Bob');
      await tester.pumpAndSettle();
      expect(find.text('BO'), findsOneWidget);

      final swatch3 = find.byKey(const Key('profile-swatch-3'));
      await tester.ensureVisible(swatch3);
      await tester.pumpAndSettle();
      await tester.tap(swatch3);
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(find.bySemanticsLabel('Rose')),
        isSemantics(
          label: 'Rose',
          isButton: true,
          hasTapAction: true,
          hasSelectedState: true,
          isSelected: true,
        ),
      );
      final swatchSize = tester.getSize(swatch3);
      expect(swatchSize.width, greaterThanOrEqualTo(TeiloSizes.minTouchTarget));
      expect(
        swatchSize.height,
        greaterThanOrEqualTo(TeiloSizes.minTouchTarget),
      );

      await tester.enterText(nameField, '');
      await tester.pumpAndSettle();
      expect(find.text('Enter your name.'), findsOneWidget);
      final cta = tester.widget<TeiloCta>(
        find.byKey(const Key('profile-save')),
      );
      expect(cta.state, TeiloCtaState.disabled);

      await tester.enterText(nameField, 'a' * 81);
      await tester.pumpAndSettle();
      expect(find.text('Use 80 characters or fewer.'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('save updates profile and outbox, returns to Account and '
        'enqueues Profile saved notice', (tester) async {
      final db = openGroupsTestDb();
      await seedAccountProfile(
        db,
        displayName: 'Alice',
        avatarColor: 1,
        version: 5,
      );
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedIn('user-1'),
        bootState: const BootState.readyAuthenticated(testAuthUser),
        database: db,
        reducedMotion: true,
        extraOverrides: <Override>[
          accountServerHostProvider.overrideWith(
            (ref) async => 'api.teilo.app',
          ),
        ],
      );
      harness.router.go('/account/profile');
      await tester.pumpAndSettle();

      final nameField = find.descendant(
        of: find.byKey(const Key('profile-name-field')),
        matching: find.byType(TextField),
      );
      await tester.enterText(nameField, 'Alice Lindqvist');
      final swatch2 = find.byKey(const Key('profile-swatch-2'));
      await tester.ensureVisible(swatch2);
      await tester.pumpAndSettle();
      await tester.tap(swatch2);
      await tester.pumpAndSettle();
      final saveButton = find.byKey(const Key('profile-save'));
      await tester.ensureVisible(saveButton);
      await tester.pumpAndSettle();
      await tester.tap(saveButton);
      await tester.pumpAndSettle();

      expect(harness.path, '/account');
      expect(
        harness.container.read(noticeControllerProvider).current,
        const ProfileSavedNotice(),
      );
      final profile = await db.profilesDao.getProfile('user-1');
      expect(profile!.displayName, 'Alice Lindqvist');
      expect(profile.avatarColor, 2);
      expect(profile.email, 'alice@example.com');
      expect(profile.serverVersion, 5);
      final outbox = await db.outboxDao.getAll();
      expect(outbox, hasLength(1));
      final row = outbox.single;
      expect(row.scopeKey, OutboxScopeKeys.profile('user-1'));
      expect(row.baseVersion, 5);
      final payload = jsonDecode(row.payload!) as Map<String, dynamic>;
      expect(payload['display_name'], 'Alice Lindqvist');
      expect(payload['avatar_color'], 2);
      expect(payload['locale'], 'en');
      expect(payload['base_version'], 5);
      expect(payload['notification_prefs'], allNotificationsOn.toJson());
    });

    testWidgets('offline save writes locally pending without network', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedAccountProfile(db, displayName: 'Alice', version: 3);
      final container = await pumpAccountScreen(
        tester,
        const ProfileEditScreen(),
        db: db,
        catalog: catalog,
        syncState: const SyncState(status: SyncStatus.offline()),
        reducedMotion: true,
      );

      final nameField = find.descendant(
        of: find.byKey(const Key('profile-name-field')),
        matching: find.byType(TextField),
      );
      await tester.enterText(nameField, 'Alice Updated');
      await tester.pumpAndSettle();
      final saveButton = find.byKey(const Key('profile-save'));
      await tester.ensureVisible(saveButton);
      await tester.pumpAndSettle();
      await tester.tap(saveButton);
      await tester.pumpAndSettle();

      expect(container.read(syncControllerProvider).status, isA<SyncOffline>());
      expect(
        (await db.profilesDao.getProfile('user-1'))!.displayName,
        'Alice Updated',
      );
      expect(await db.outboxDao.getAll(), hasLength(1));
      expect(
        container.read(noticeControllerProvider).current,
        const ProfileSavedNotice(),
      );
    });

    testWidgets('swatch scale is instant under reduced motion', (tester) async {
      final db = openGroupsTestDb();
      await seedAccountProfile(db);
      await pumpAccountScreen(
        tester,
        const ProfileEditScreen(),
        db: db,
        catalog: catalog,
        reducedMotion: true,
      );
      final animated = tester.widget<AnimatedScale>(
        find.byKey(const Key('profile-swatch-0-scale')),
      );
      expect(animated.duration, Duration.zero);
    });

    testWidgets('save failure stays on Profile and shows inline error', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedAccountProfile(db);
      await pumpAccountScreen(
        tester,
        const ProfileEditScreen(),
        db: db,
        catalog: catalog,
        reducedMotion: true,
        extra: <Override>[
          accountRepositoryProvider.overrideWithValue(
            _FailingAccountRepository(db),
          ),
        ],
      );

      final nameField = find.descendant(
        of: find.byKey(const Key('profile-name-field')),
        matching: find.byType(TextField),
      );
      await tester.enterText(nameField, 'Alice Updated');
      await tester.pumpAndSettle();
      final saveButton = find.byKey(const Key('profile-save'));
      await tester.ensureVisible(saveButton);
      await tester.pumpAndSettle();
      await tester.tap(saveButton);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('profile-edit-screen')), findsOneWidget);
      expect(find.byKey(const Key('profile-save-error')), findsOneWidget);
      expect(find.text('Something went wrong. Try again.'), findsOneWidget);
      final cta = tester.widget<TeiloCta>(
        find.byKey(const Key('profile-save')),
      );
      expect(cta.state, TeiloCtaState.idle);
    });

    testWidgets('profile fallback initials stay neutral while loading', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await pumpAccountScreen(
        tester,
        const ProfileEditScreen(),
        db: db,
        catalog: catalog,
        reducedMotion: true,
      );

      expect(find.text('?'), findsOneWidget);
      expect(find.text('NG'), findsNothing);
    });

    testWidgets('renders at 200% text scale without overflow', (tester) async {
      final db = openGroupsTestDb();
      await seedAccountProfile(db);
      await pumpAccountScreen(
        tester,
        const ProfileEditScreen(),
        db: db,
        catalog: catalog,
        textScale: 2,
        reducedMotion: true,
      );

      expect(find.byKey(const Key('profile-edit-screen')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('AboutScreen', () {
    testWidgets('shows overridden version, dev build host, notices and '
        'opens links', (tester) async {
      final db = openGroupsTestDb();
      await seedAccountProfile(db);
      final opened = <Uri>[];
      await pumpAccountScreen(
        tester,
        const AboutScreen(),
        db: db,
        catalog: catalog,
        packageInfo: fakePackageInfo(version: '9.9.9'),
        notices: sampleNotices(),
        linkOpener: (uri) async {
          opened.add(uri);
          return true;
        },
        reducedMotion: true,
      );

      expect(find.byKey(const Key('account-about-screen')), findsOneWidget);
      expect(find.text('ACCOUNT'), findsOneWidget);
      expect(find.text('OPEN SOURCE · MIT'), findsOneWidget);
      expect(find.text('About Teilo'), findsOneWidget);
      expect(find.text('TEILO'), findsOneWidget);
      expect(find.text('9.9.9'), findsOneWidget);
      expect(find.text('DEV BUILD · API.TEILO.APP'), findsOneWidget);
      expect(find.text('Licence'), findsOneWidget);
      expect(
        find.text('MIT · SOURCE AND ISSUE TRACKER IN THE REPOSITORY'),
        findsOneWidget,
      );
      expect(find.text('Third-party notices'), findsOneWidget);
      expect(
        find.text(
          'FLUTTER · ARCHIVO · INTER TIGHT · JETBRAINS MONO · LUCIDE ICONS '
          '· PACKAGES',
        ),
        findsOneWidget,
      );
      expect(find.text('Fonts'), findsOneWidget);
      expect(
        find.text(
          'ARCHIVO & INTER TIGHT & JETBRAINS MONO · SIL OPEN FONT LICENSE '
          '1.1',
        ),
        findsOneWidget,
      );
      expect(find.text('Privacy'), findsOneWidget);
      expect(find.text('NO TELEMETRY, NO ANALYTICS, NO ADS'), findsOneWidget);
      expect(
        find.text(
          'Teilo is an open-source expense splitter. One currency per group, '
          'integer minor units, local-first sync. Your data stays on this '
          'device until it syncs to your server.',
        ),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('about-licence')));
      await tester.pumpAndSettle();
      expect(opened.last, Uri.parse('https://github.com/adhupraba/teilo'));

      await tester.tap(find.byKey(const Key('about-privacy')));
      await tester.pumpAndSettle();
      expect(
        opened.last,
        Uri.parse(
          'https://github.com/adhupraba/teilo/blob/main/docs/privacy.md',
        ),
      );

      await tester.tap(find.byKey(const Key('about-fonts')));
      await tester.pumpAndSettle();
      expect(opened.last, Uri.parse('https://openfontlicense.org'));

      final thirdParty = find.byKey(const Key('about-third-party'));
      await tester.ensureVisible(thirdParty);
      await tester.tap(thirdParty);
      await _settleLicenseList(tester);
      expect(find.byType(LicensePage), findsOneWidget);
      expect(find.text('Licenses'), findsOneWidget);
      expect(find.text('Archivo'), findsOneWidget);
      await tester.tap(find.text('Archivo'));
      await tester.pumpAndSettle();
      expect(find.textContaining('SIL Open Font License'), findsWidgets);

      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('account-about-screen')), findsOneWidget);
    });

    testWidgets('hides dev build label in release builds', (tester) async {
      final db = openGroupsTestDb();
      await seedAccountProfile(db);
      await pumpAccountScreen(
        tester,
        const AboutScreen(),
        db: db,
        catalog: catalog,
        serverHost: 'selfhost.example.com',
        packageInfo: fakePackageInfo(version: '1.0.0'),
        devBuild: false,
        notices: sampleNotices(),
        reducedMotion: true,
      );

      expect(find.text('SELFHOST.EXAMPLE.COM'), findsOneWidget);
      expect(find.textContaining('DEV BUILD'), findsNothing);
    });

    testWidgets('About and licence page render at 200% text scale', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedAccountProfile(db);
      await pumpAccountScreen(
        tester,
        const AboutScreen(),
        db: db,
        catalog: catalog,
        packageInfo: fakePackageInfo(version: '9.9.9'),
        notices: sampleNotices(),
        textScale: 2,
        reducedMotion: true,
      );
      expect(find.byKey(const Key('account-about-screen')), findsOneWidget);
      expect(tester.takeException(), isNull);

      final thirdParty = find.byKey(const Key('about-third-party'));
      await tester.ensureVisible(thirdParty);
      await tester.tap(thirdParty);
      await _settleLicenseList(tester);
      expect(find.byType(LicensePage), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Account goldens', () {
    const platforms = <TargetPlatform>[
      TargetPlatform.iOS,
      TargetPlatform.android,
    ];

    AccountProfileData goldenProfileData() {
      return AccountProfileData(
        profile: Profile(
          id: 'user-1',
          email: 'alice@example.com',
          displayName: 'Alice Lindqvist',
          avatarColor: 0,
          locale: 'en',
          notificationPrefs: '{}',
          serverVersion: 1,
          updatedAt: DateTime.utc(2026, 12, 19, 8),
          deleted: false,
        ),
        prefs: allNotificationsOn,
      );
    }

    Widget goldenHost({
      required Widget child,
      required List<Override> overrides,
    }) {
      return ProviderScope(overrides: overrides, child: child);
    }

    goldenTest(
      'account_content',
      (context) {
        final profile = goldenProfileData();
        return goldenHost(
          overrides: <Override>[
            accountProfileProvider.overrideWithValue(
              AsyncValue<AccountProfileData?>.data(profile),
            ),
            accountNotificationGroupsProvider.overrideWithValue(
              const AsyncValue<List<AccountNotificationGroup>>.data(
                <AccountNotificationGroup>[],
              ),
            ),
            accountSummaryProvider.overrideWithValue(
              const AccountNotificationsSummary(typesOn: 6, mutedGroups: 0),
            ),
            syncControllerProvider.overrideWith(
              () => TestSyncController(const SyncState()),
            ),
            accountServerHostProvider.overrideWith(
              (ref) async => 'api.teilo.app',
            ),
          ],
          child: const AccountScreen(),
        );
      },
      platforms: platforms,
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) async {
        await tester.pumpAndSettle();
      },
    );

    goldenTest(
      'account_content_scale200',
      (context) {
        final profile = goldenProfileData();
        return goldenHost(
          overrides: <Override>[
            accountProfileProvider.overrideWithValue(
              AsyncValue<AccountProfileData?>.data(profile),
            ),
            accountNotificationGroupsProvider.overrideWithValue(
              const AsyncValue<List<AccountNotificationGroup>>.data(
                <AccountNotificationGroup>[],
              ),
            ),
            accountSummaryProvider.overrideWithValue(
              const AccountNotificationsSummary(typesOn: 6, mutedGroups: 0),
            ),
            syncControllerProvider.overrideWith(
              () => TestSyncController(const SyncState()),
            ),
            accountServerHostProvider.overrideWith(
              (ref) async => 'api.teilo.app',
            ),
          ],
          child: const AccountScreen(),
        );
      },
      platforms: platforms,
      textScale: 2,
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) async {
        await tester.pumpAndSettle();
      },
    );

    goldenTest(
      'profile_content',
      (context) {
        final profile = goldenProfileData();
        return goldenHost(
          overrides: <Override>[
            accountProfileProvider.overrideWithValue(
              AsyncValue<AccountProfileData?>.data(profile),
            ),
          ],
          child: const ProfileEditScreen(),
        );
      },
      platforms: platforms,
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) async {
        await tester.pumpAndSettle();
      },
    );

    goldenTest(
      'profile_content_scale200',
      (context) {
        final profile = goldenProfileData();
        return goldenHost(
          overrides: <Override>[
            accountProfileProvider.overrideWithValue(
              AsyncValue<AccountProfileData?>.data(profile),
            ),
          ],
          child: const ProfileEditScreen(),
        );
      },
      platforms: platforms,
      textScale: 2,
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) async {
        await tester.pumpAndSettle();
      },
    );

    goldenTest(
      'about_content',
      (context) {
        return goldenHost(
          overrides: <Override>[
            aboutInfoProvider.overrideWith(
              (ref) async => AccountAboutInfo(
                version: '0.1.0',
                devBuild: true,
                serverHost: 'api.teilo.app',
                notices: sampleNotices(),
              ),
            ),
          ],
          child: const AboutScreen(),
        );
      },
      platforms: platforms,
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) async {
        await tester.pumpAndSettle();
      },
    );
  });
}
