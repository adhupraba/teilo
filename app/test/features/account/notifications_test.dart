import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/api/api.dart' as api;
import 'package:teilo/core/api/models/accounts.dart' as models;
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/push/push_service.dart';
import 'package:teilo/core/sync/mutation_writer.dart';
import 'package:teilo/core/sync/notice_controller.dart';
import 'package:teilo/core/sync/push_engine.dart';
import 'package:teilo/core/sync/sync_state.dart';
import 'package:teilo/features/account/data/account_repository.dart';
import 'package:teilo/features/account/presentation/notification_settings_screen.dart';

import '../../app/router_test_helpers.dart';
import '../../support/fake_api.dart';
import '../../support/fake_push_service.dart';
import '../../support/golden.dart';
import '../groups/groups_test_helpers.dart';
import 'account_test_helpers.dart';

AccountRepository _repository(
  AppDatabase db, {
  void Function(NoticeEvent)? onNotice,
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
    apiClient: () => null,
    signOut: () async {},
    enqueueNotice: onNotice ?? (_) {},
    attachedServerUrl: () => 'https://api.teilo.app',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CurrencyCatalog catalog;
  setUpAll(() async {
    catalog = await CurrencyCatalog.fromAsset();
  });

  group('NotificationSettingsScreen', () {
    testWidgets('renders all six push types, notes and muted group rows', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedAccountProfile(db);
      await seedGroup(db, id: 'g-eur', name: 'Lisbon Weekend', icon: 'plane');
      await seedMember(db, groupId: 'g-eur', userId: 'user-1', role: 'owner');
      await seedGroup(db, id: 'g-jpy', name: 'Tokyo 2027', color: 2);
      await seedMember(
        db,
        groupId: 'g-jpy',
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

      await pumpAccountScreen(
        tester,
        const NotificationSettingsScreen(),
        db: db,
        catalog: catalog,
        reducedMotion: true,
      );

      expect(
        find.byKey(const Key('notification-settings-screen')),
        findsOneWidget,
      );
      expect(find.text('ACCOUNT'), findsOneWidget);
      expect(find.text('PUSH & ALERTS'), findsOneWidget);
      expect(find.text('Notifications'), findsOneWidget);
      expect(find.text('PUSH TYPES'), findsOneWidget);
      expect(find.text('ALL ON BY DEFAULT'), findsOneWidget);

      const labels = <String, String>{
        'Expenses added': 'SOMEONE ADDS AN EXPENSE',
        'Expenses updated': 'SOMEONE EDITS AN EXPENSE',
        'Expenses deleted': 'SOMEONE DELETES AN EXPENSE',
        'Payments recorded': 'SOMEONE RECORDS A SETTLEMENT',
        'Comments': 'SOMEONE COMMENTS ON AN EXPENSE',
        'Members joining': 'SOMEONE JOINS A GROUP',
      };
      for (final entry in labels.entries) {
        expect(find.text(entry.key), findsOneWidget);
        expect(find.text(entry.value), findsOneWidget);
      }
      for (final key in <String>[
        'expense_added',
        'expense_updated',
        'expense_deleted',
        'settlement_recorded',
        'comment_added',
        'member_joined',
      ]) {
        expect(find.byKey(Key('notif-toggle-$key')), findsOneWidget);
      }
      expect(
        find.text(
          'Push is optional. If this server has no push configured, Teilo '
          'still syncs when you open it.',
        ),
        findsOneWidget,
      );
      expect(find.text('MUTED GROUPS'), findsOneWidget);
      expect(find.text('1 MUTED'), findsOneWidget);
      expect(find.byKey(const Key('notif-mute-g-eur')), findsOneWidget);
      expect(find.byKey(const Key('notif-mute-g-jpy')), findsOneWidget);
      expect(find.byKey(const Key('notif-mute-g-left')), findsNothing);
      expect(find.text('Barcelona 2025'), findsNothing);
      expect(find.text('MUTE THIS GROUP’S NOTIFICATIONS'), findsNWidgets(2));
      expect(
        find.text(
          'Muting a group silences push for it without changing your per-type '
          'preferences. Activity is still recorded.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('toggling a push type writes full profile prefs DTO through '
        'outbox and updates immediately', (tester) async {
      final db = openGroupsTestDb();
      await seedAccountProfile(db, version: 7);
      await pumpAccountScreen(
        tester,
        const NotificationSettingsScreen(),
        db: db,
        catalog: catalog,
        reducedMotion: true,
      );

      await tester.tap(find.byKey(const Key('notif-toggle-expense_updated')));
      await tester.pumpAndSettle();

      final profile = await db.profilesDao.getProfile('user-1');
      final prefs = notificationPrefsFromJson(profile!.notificationPrefs);
      expect(prefs.expenseUpdated, isFalse);
      expect(prefs.commentAdded, isTrue);
      final row = (await db.outboxDao.getAll()).single;
      expect(row.scopeKey, OutboxScopeKeys.profile('user-1'));
      expect(row.baseVersion, 7);
      final payload = jsonDecode(row.payload!) as Map<String, dynamic>;
      expect(payload['display_name'], 'Alice Lindqvist');
      expect(payload['avatar_color'], 0);
      expect(payload['locale'], 'en');
      expect(payload['base_version'], 7);
      expect(payload['notification_prefs'], <String, dynamic>{
        'expense_added': true,
        'expense_updated': false,
        'expense_deleted': true,
        'settlement_recorded': true,
        'comment_added': true,
        'member_joined': true,
      });
    });

    testWidgets('toggling a group mute writes group_member_mute outbox '
        'locally while offline', (tester) async {
      final db = openGroupsTestDb();
      await seedAccountProfile(db);
      await seedGroup(db, id: 'g-eur', name: 'Lisbon Weekend');
      await seedMember(db, groupId: 'g-eur', userId: 'user-1', role: 'owner');
      await pumpAccountScreen(
        tester,
        const NotificationSettingsScreen(),
        db: db,
        catalog: catalog,
        syncState: const SyncState(status: SyncStatus.offline()),
        reducedMotion: true,
      );

      final muteRow = find.byKey(const Key('notif-mute-g-eur'));
      await tester.ensureVisible(muteRow);
      await tester.pumpAndSettle();
      await tester.tap(muteRow);
      await tester.pumpAndSettle();

      final member = await db.groupMembersDao.getMember('g-eur', 'user-1');
      expect(member!.muted, isTrue);
      expect(find.text('1 MUTED'), findsOneWidget);
      final row = (await db.outboxDao.getAll()).single;
      expect(row.scopeKey, OutboxScopeKeys.groupMemberMute('g-eur', 'user-1'));
      expect(jsonDecode(row.payload!), <String, dynamic>{'muted': true});
    });

    testWidgets('shows No groups to mute yet when only left groups exist', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedAccountProfile(db);
      await seedGroup(db, id: 'g-left', name: 'Barcelona 2025');
      await seedMember(
        db,
        groupId: 'g-left',
        userId: 'user-1',
        leftAt: DateTime.utc(2026, 11, 30),
      );
      await pumpAccountScreen(
        tester,
        const NotificationSettingsScreen(),
        db: db,
        catalog: catalog,
        reducedMotion: true,
      );

      expect(find.text('0 MUTED'), findsOneWidget);
      expect(find.text('No groups to mute yet'), findsOneWidget);
      expect(find.byKey(const Key('notif-mute-g-left')), findsNothing);
      expect(find.text('Barcelona 2025'), findsNothing);
    });

    testWidgets('shows inline hint and opens system settings when OS push '
        'permission is denied', (tester) async {
      final db = openGroupsTestDb();
      await seedAccountProfile(db);
      var opened = 0;
      await pumpAccountScreen(
        tester,
        const NotificationSettingsScreen(),
        db: db,
        catalog: catalog,
        permission: PushPermissionStatus.denied,
        settingsOpener: () async {
          opened++;
          return true;
        },
        reducedMotion: true,
      );

      expect(
        find.byKey(const Key('notifications-permission-denied')),
        findsOneWidget,
      );
      expect(
        find.text(
          'Notifications are turned off in system settings. Open settings to '
          'allow push alerts.',
        ),
        findsOneWidget,
      );
      expect(find.text('Open settings'), findsOneWidget);
      final openSettings = find.byKey(const Key('notifications-open-settings'));
      await tester.ensureVisible(openSettings);
      await tester.pumpAndSettle();
      await tester.tap(openSettings);
      await tester.pumpAndSettle();
      expect(opened, 1);
    });

    testWidgets(
      'production push service reader drives denied hint and settings link',
      (tester) async {
        final db = openGroupsTestDb();
        await seedAccountProfile(db);
        final push = FakePushService(
          permissionStatusResult: PushPermissionStatus.denied,
        );
        addTearDown(push.dispose);
        var opened = 0;
        await pumpAccountScreen(
          tester,
          const NotificationSettingsScreen(),
          db: db,
          catalog: catalog,
          useDefaultPermissionReader: true,
          settingsOpener: () async {
            opened++;
            return true;
          },
          extra: <Override>[pushServiceProvider.overrideWithValue(push)],
          reducedMotion: true,
        );

        expect(push.permissionStatusCalls, 1);
        expect(
          find.byKey(const Key('notifications-permission-denied')),
          findsOneWidget,
        );
        final openSettings = find.byKey(
          const Key('notifications-open-settings'),
        );
        await tester.ensureVisible(openSettings);
        await tester.pumpAndSettle();
        await tester.tap(openSettings);
        await tester.pumpAndSettle();
        expect(opened, 1);
      },
    );

    testWidgets('does not show denied hint when permission is granted', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedAccountProfile(db);
      await pumpAccountScreen(
        tester,
        const NotificationSettingsScreen(),
        db: db,
        catalog: catalog,
        reducedMotion: true,
      );

      expect(
        find.byKey(const Key('notifications-permission-denied')),
        findsNothing,
      );
      expect(find.text('Open settings'), findsNothing);
    });

    testWidgets('account summary row reflects live prefs and muted counts', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedAccountProfile(db);
      await seedGroup(db, id: 'g-eur', name: 'Lisbon Weekend');
      await seedMember(db, groupId: 'g-eur', userId: 'user-1', role: 'owner');
      await seedGroup(db, id: 'g-jpy', name: 'Tokyo 2027');
      await seedMember(db, groupId: 'g-jpy', userId: 'user-1', role: 'owner');
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedIn('user-1'),
        bootState: const BootState.readyAuthenticated(testAuthUser),
        database: db,
        reducedMotion: true,
        extraOverrides: <Override>[
          pushPermissionStatusReaderProvider.overrideWithValue(
            () async => PushPermissionStatus.granted,
          ),
          systemSettingsOpenerProvider.overrideWithValue(() async => true),
          accountServerHostProvider.overrideWith(
            (ref) async => 'api.teilo.app',
          ),
        ],
      );
      harness.router.go('/account');
      await tester.pumpAndSettle();
      expect(find.text('6 OF 6 TYPES ON · 0 MUTED GROUPS'), findsOneWidget);

      await tester.tap(find.byKey(const Key('account-row-notifications')));
      await tester.pumpAndSettle();
      expect(harness.path, '/account/notifications');

      final memberToggle = find.byKey(const Key('notif-toggle-member_joined'));
      await tester.ensureVisible(memberToggle);
      await tester.pumpAndSettle();
      await tester.tap(memberToggle);
      await tester.pumpAndSettle();
      final muteRow = find.byKey(const Key('notif-mute-g-eur'));
      await tester.ensureVisible(muteRow);
      await tester.pumpAndSettle();
      await tester.tap(muteRow);
      await tester.pumpAndSettle();
      expect(find.text('5 OF 6 TYPES ON'), findsNothing);

      final backKey = find.byKey(const Key('notifications-back'));
      await tester.ensureVisible(backKey);
      await tester.pumpAndSettle();
      await tester.tap(backKey);
      await tester.pumpAndSettle();
      expect(harness.path, '/account');
      expect(find.text('5 OF 6 TYPES ON · 1 MUTED GROUP'), findsOneWidget);
    });

    testWidgets('409 on prefs toggle refresh restores via getMe with typed '
        'notice and rejected prefs are gone', (tester) async {
      final db = openGroupsTestDb();
      await seedAccountProfile(db, displayName: 'Alice', version: 2);
      final repo = _repository(db);
      await repo.setNotificationType(NotificationType.expenseAdded, false);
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
            currentVersion: 4,
          ),
        )
        ..enqueueResult(
          'getMe',
          models.Profile(
            id: 'user-1',
            email: 'alice@example.com',
            displayName: 'Alice Server',
            avatarColor: 1,
            locale: 'en',
            notificationPrefs: allNotificationsOn,
            version: 4,
            createdAt: DateTime.utc(2026),
            updatedAt: DateTime.utc(2026, 1, 3),
          ),
        );
      final notices = <NoticeEvent>[];
      await PushEngine(
        db: db,
        api: fakeApi,
        userId: 'user-1',
        refresher: TestSnapshotRefresher(),
        clock: testGroupsClock(),
        onNotice: notices.add,
      ).drain();

      final profile = await db.profilesDao.getProfile('user-1');
      expect(profile!.displayName, 'Alice Server');
      expect(profile.serverVersion, 4);
      expect(
        notificationPrefsFromJson(profile.notificationPrefs),
        allNotificationsOn,
      );
      expect(await db.outboxDao.getAll(), isEmpty);
      expect(fakeApi.calls.map((call) => call.operation), <String>[
        'updateMe',
        'getMe',
      ]);
      final notice = notices.single as ConflictNotice;
      expect(notice.entityType, 'profile');
      expect(notice.actorUserId, 'bob');
    });

    testWidgets('renders at 200% text scale without overflow', (tester) async {
      final db = openGroupsTestDb();
      await seedAccountProfile(db);
      await seedGroup(db, id: 'g-eur', name: 'Lisbon Weekend');
      await seedMember(db, groupId: 'g-eur', userId: 'user-1', role: 'owner');
      await pumpAccountScreen(
        tester,
        const NotificationSettingsScreen(),
        db: db,
        catalog: catalog,
        textScale: 2,
        reducedMotion: true,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('Notification settings goldens', () {
    goldenTest(
      'notifications_content',
      (context) {
        final stamp = DateTime.utc(2026, 12, 19, 8);
        final profile = AccountProfileData(
          profile: Profile(
            id: 'user-1',
            email: 'alice@example.com',
            displayName: 'Alice Lindqvist',
            avatarColor: 0,
            locale: 'en',
            notificationPrefs: '{}',
            serverVersion: 1,
            updatedAt: stamp,
            deleted: false,
          ),
          prefs: allNotificationsOn,
        );
        final groups = <AccountNotificationGroup>[
          AccountNotificationGroup(
            group: Group(
              id: 'g-eur',
              name: 'Lisbon Weekend',
              currency: 'EUR',
              icon: 'plane',
              color: 0,
              simplifyDebts: true,
              createdBy: 'user-1',
              serverVersion: 1,
              updatedAt: stamp,
              deleted: false,
            ),
            muted: false,
          ),
          AccountNotificationGroup(
            group: Group(
              id: 'g-gbp',
              name: 'Flat 12B',
              currency: 'GBP',
              icon: '',
              color: 2,
              simplifyDebts: true,
              createdBy: 'user-1',
              serverVersion: 1,
              updatedAt: stamp,
              deleted: false,
            ),
            muted: false,
          ),
        ];
        return ProviderScope(
          overrides: <Override>[
            accountProfileProvider.overrideWithValue(
              AsyncValue<AccountProfileData?>.data(profile),
            ),
            accountNotificationGroupsProvider.overrideWithValue(
              AsyncValue<List<AccountNotificationGroup>>.data(groups),
            ),
            pushPermissionStatusProvider.overrideWith(
              (ref) async => PushPermissionStatus.granted,
            ),
          ],
          child: const NotificationSettingsScreen(),
        );
      },
      platforms: const <TargetPlatform>[
        TargetPlatform.iOS,
        TargetPlatform.android,
      ],
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) async {
        await tester.pumpAndSettle();
      },
    );

    goldenTest(
      'notifications_content_scale200',
      (context) {
        final stamp = DateTime.utc(2026, 12, 19, 8);
        final profile = AccountProfileData(
          profile: Profile(
            id: 'user-1',
            email: 'alice@example.com',
            displayName: 'Alice Lindqvist',
            avatarColor: 0,
            locale: 'en',
            notificationPrefs: '{}',
            serverVersion: 1,
            updatedAt: stamp,
            deleted: false,
          ),
          prefs: allNotificationsOn,
        );
        final groups = <AccountNotificationGroup>[
          AccountNotificationGroup(
            group: Group(
              id: 'g-eur',
              name: 'Lisbon Weekend',
              currency: 'EUR',
              icon: 'plane',
              color: 0,
              simplifyDebts: true,
              createdBy: 'user-1',
              serverVersion: 1,
              updatedAt: stamp,
              deleted: false,
            ),
            muted: false,
          ),
          AccountNotificationGroup(
            group: Group(
              id: 'g-gbp',
              name: 'Flat 12B',
              currency: 'GBP',
              icon: '',
              color: 2,
              simplifyDebts: true,
              createdBy: 'user-1',
              serverVersion: 1,
              updatedAt: stamp,
              deleted: false,
            ),
            muted: false,
          ),
        ];
        return ProviderScope(
          overrides: <Override>[
            accountProfileProvider.overrideWithValue(
              AsyncValue<AccountProfileData?>.data(profile),
            ),
            accountNotificationGroupsProvider.overrideWithValue(
              AsyncValue<List<AccountNotificationGroup>>.data(groups),
            ),
            pushPermissionStatusProvider.overrideWith(
              (ref) async => PushPermissionStatus.granted,
            ),
          ],
          child: const NotificationSettingsScreen(),
        );
      },
      platforms: const <TargetPlatform>[
        TargetPlatform.iOS,
        TargetPlatform.android,
      ],
      textScale: 2,
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) async {
        await tester.pumpAndSettle();
      },
    );
  });
}
