import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/deeplinks.dart';
import 'package:teilo/app/routes.dart';
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/sync/sync_controller.dart';
import 'package:teilo/features/account/presentation/about_screen.dart';
import 'package:teilo/features/account/presentation/account_screen.dart';
import 'package:teilo/features/account/presentation/left_groups_screen.dart';
import 'package:teilo/features/account/presentation/notification_settings_screen.dart';
import 'package:teilo/features/account/presentation/profile_edit_screen.dart';
import 'package:teilo/features/activity/presentation/activity_screen.dart';
import 'package:teilo/features/auth/presentation/boot_screen.dart';
import 'package:teilo/features/auth/presentation/check_email_screen.dart';
import 'package:teilo/features/auth/presentation/forgot_password_screen.dart';
import 'package:teilo/features/auth/presentation/reset_password_screen.dart';
import 'package:teilo/features/auth/presentation/server_address_screen.dart';
import 'package:teilo/features/auth/presentation/sign_in_screen.dart';
import 'package:teilo/features/auth/presentation/sign_up_screen.dart';
import 'package:teilo/features/auth/presentation/welcome_screen.dart';
import 'package:teilo/features/expenses/presentation/expense_detail_screen.dart';
import 'package:teilo/features/friends/presentation/friend_detail_screen.dart';
import 'package:teilo/features/friends/presentation/friends_screen.dart';
import 'package:teilo/features/groups/presentation/group_detail_screen.dart';
import 'package:teilo/features/groups/presentation/group_settings_screen.dart';
import 'package:teilo/features/groups/presentation/group_stats_screen.dart';
import 'package:teilo/features/groups/presentation/groups_screen.dart';
import 'package:teilo/features/groups/presentation/members_screen.dart';
import 'package:teilo/features/invites/data/invite_flow_repository.dart';
import 'package:teilo/features/invites/presentation/invite_expired_screen.dart';
import 'package:teilo/features/invites/presentation/join_preview_screen.dart';
import 'package:teilo/features/settle/presentation/settle_up_screen.dart';

import '../features/groups/groups_test_helpers.dart';
import '../features/invites/invite_test_helpers.dart';
import 'router_test_helpers.dart';

/// Expected destination for a route sweep case.
typedef _Destination = ({String path, Type? screen, Key? key});

Future<RouterHarness> _signedOutHarness(
  WidgetTester tester, {
  List<Override> extraOverrides = const <Override>[],
}) {
  return pumpTeiloRouter(
    tester,
    authState: const AuthState.signedOut(),
    bootState: const BootState.readySignedOut(),
    reducedMotion: true,
    extraOverrides: extraOverrides,
  );
}

Future<RouterHarness> _signedInHarness(
  WidgetTester tester, {
  required AppDatabase db,
  List<Override> extraOverrides = const <Override>[],
}) {
  return pumpTeiloRouter(
    tester,
    authState: const AuthState.signedIn('user-1'),
    bootState: const BootState.readyAuthenticated(testAuthUser),
    database: db,
    reducedMotion: true,
    extraOverrides: <Override>[
      groupSnapshotRefresherProvider.overrideWithValue(TestSnapshotRefresher()),
      inviteFlowRepositoryProvider.overrideWithValue(
        FakeInviteFlowRepository(previewResult: fixtureInvitePreview()),
      ),
      ...extraOverrides,
    ],
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('signed-out route sweep', () {
    testWidgets('public and auth routes render expected screens', (
      tester,
    ) async {
      final harness = await _signedOutHarness(tester);
      final cases = <String, _Destination>{
        '/welcome': (
          path: '/welcome',
          screen: WelcomeScreen,
          key: const Key('welcome-sign-in'),
        ),
        '/sign-in': (
          path: '/sign-in',
          screen: SignInScreen,
          key: const Key('sign-in-cta'),
        ),
        '/sign-up': (
          path: '/sign-up',
          screen: SignUpScreen,
          key: const Key('sign-up-cta'),
        ),
        '/check-email': (
          path: '/check-email',
          screen: CheckEmailScreen,
          key: const Key('check-email-resend'),
        ),
        '/check-email?error=expired': (
          path: '/check-email',
          screen: CheckEmailScreen,
          key: const Key('auth-error-card'),
        ),
        '/forgot-password': (
          path: '/forgot-password',
          screen: ForgotPasswordScreen,
          key: const Key('forgot-submit'),
        ),
        '/reset-password': (
          path: '/reset-password',
          screen: ResetPasswordScreen,
          key: const Key('reset-submit'),
        ),
        '/reset-password?error=expired': (
          path: '/reset-password',
          screen: ResetPasswordScreen,
          key: const Key('reset-expired-action'),
        ),
        '/server': (
          path: '/server',
          screen: ServerAddressScreen,
          key: const Key('server-address-screen'),
        ),
        '/auth/callback': (
          path: '/check-email',
          screen: CheckEmailScreen,
          key: const Key('check-email-resend'),
        ),
        '/join-error': (
          path: '/join-error',
          screen: InviteExpiredScreen,
          key: const Key('invite-expired-screen'),
        ),
        '/join-error?reason=invalid': (
          path: '/join-error',
          screen: InviteExpiredScreen,
          key: const Key('invite-invalid-screen'),
        ),
      };
      for (final entry in cases.entries) {
        harness.router.go(entry.key);
        await tester.pumpAndSettle();
        final expected = entry.value;
        expect(harness.path, expected.path, reason: entry.key);
        final screen = expected.screen;
        if (screen != null) {
          expect(find.byType(screen), findsOneWidget, reason: entry.key);
        }
        final key = expected.key;
        if (key != null) {
          expect(find.byKey(key), findsOneWidget, reason: entry.key);
        }
        expect(tester.takeException(), isNull, reason: entry.key);
      }
    });

    testWidgets('signed-out invite and join links redirect to Welcome and '
        'preserve the target', (tester) async {
      final harness = await _signedOutHarness(tester);
      for (final target in <String>['/invite/tok-one', '/join/tok-two']) {
        harness.router.go(target);
        await tester.pumpAndSettle();
        expect(harness.path, '/welcome', reason: target);
        expect(harness.uri.queryParameters['redirect'], target);
        expect(find.byType(WelcomeScreen), findsOneWidget);
      }
    });

    testWidgets('root and boot routes resolve for signed-out visitors', (
      tester,
    ) async {
      final harness = await _signedOutHarness(tester);
      harness.router.go('/');
      await tester.pumpAndSettle();
      expect(harness.path, '/welcome');
      expect(find.byType(WelcomeScreen), findsOneWidget);

      harness.router.go('/boot');
      await tester.pumpAndSettle();
      expect(harness.path, '/welcome');
      expect(find.byType(WelcomeScreen), findsOneWidget);
    });

    testWidgets('profile is required before a protected route is opened', (
      tester,
    ) async {
      final harness = await _signedOutHarness(tester);
      final cases = <String>[
        '/groups',
        '/groups/g-eur',
        '/groups/g-eur?tab=balances',
        '/groups/g-eur?tab=payments',
        '/groups/g-eur/payments',
        '/groups/g-eur/expenses/e-dinner',
        '/groups/g-eur/expenses/e-dinner/edit',
        '/groups/g-eur/settle',
        '/groups/g-eur/stats',
        '/groups/g-eur/settings',
        '/groups/g-eur/members',
        '/friends',
        '/friends/bob',
        '/activity',
        '/account',
        '/account/profile',
        '/account/notifications',
        '/account/left-groups',
        '/account/left-groups/g-left',
        '/account/about',
      ];
      for (final target in cases) {
        harness.router.go(target);
        await tester.pumpAndSettle();
        expect(harness.path, '/welcome', reason: target);
        expect(harness.uri.queryParameters['redirect'], target, reason: target);
        expect(find.byType(WelcomeScreen), findsOneWidget, reason: target);
        expect(tester.takeException(), isNull, reason: target);
      }

      harness.router.go('/account/server');
      await tester.pumpAndSettle();
      expect(harness.path, '/welcome');
      expect(harness.uri.queryParameters['redirect'], isNull);
      expect(find.byType(WelcomeScreen), findsOneWidget);
    });

    testWidgets('Welcome sign-in keeps a protected redirect target', (
      tester,
    ) async {
      final harness = await _signedOutHarness(tester);
      harness.router.go('/groups/g-eur/expenses/e-dinner');
      await tester.pumpAndSettle();
      expect(harness.path, '/welcome');
      expect(
        harness.uri.queryParameters['redirect'],
        '/groups/g-eur/expenses/e-dinner',
      );

      await tester.tap(find.byKey(const Key('welcome-sign-in')));
      await tester.pumpAndSettle();
      expect(harness.path, '/sign-in');
      expect(
        harness.uri.queryParameters['redirect'],
        '/groups/g-eur/expenses/e-dinner',
      );
      expect(find.byType(SignInScreen), findsOneWidget);
    });

    testWidgets('boot loading holds /boot and redirect parameter resumes', (
      tester,
    ) async {
      final loading = await pumpTeiloRouter(
        tester,
        authState: const AuthState.bootstrapping(),
        bootState: const BootState.loading(),
        reducedMotion: true,
      );
      expect(loading.path, '/boot');
      expect(find.byType(BootScreen), findsOneWidget);
      loading.router.go('/groups/g-eur/expenses/e-dinner');
      await tester.pumpAndSettle();
      expect(loading.path, '/boot');
      expect(
        loading.uri.queryParameters['redirect'],
        '/groups/g-eur/expenses/e-dinner',
      );

      loading.auth.emit(const AuthState.signedOut());
      loading.boot.emit(const BootState.readySignedOut());
      await tester.pumpAndSettle();
      expect(loading.path, '/welcome');
      expect(
        loading.uri.queryParameters['redirect'],
        '/groups/g-eur/expenses/e-dinner',
      );
      expect(find.byType(WelcomeScreen), findsOneWidget);
    });
  });

  group('signed-in route sweep', () {
    testWidgets('every route renders its expected screen without exceptions', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedGroupDetailFixture(db);
      await seedLeftGroupFixture(db);
      final harness = await _signedInHarness(tester, db: db);

      final cases = <String, _Destination>{
        '/groups': (
          path: '/groups',
          screen: GroupsScreen,
          key: const Key('groups-sync-pill'),
        ),
        '/groups/g-eur': (
          path: '/groups/g-eur',
          screen: GroupDetailScreen,
          key: const Key('expenses-tab'),
        ),
        '/groups/g-eur?tab=balances': (
          path: '/groups/g-eur',
          screen: GroupDetailScreen,
          key: const Key('balances-tab'),
        ),
        '/groups/g-eur?tab=payments': (
          path: '/groups/g-eur',
          screen: GroupDetailScreen,
          key: const Key('payments-tab'),
        ),
        '/groups/g-eur?tab=unknown': (
          path: '/groups/g-eur',
          screen: GroupDetailScreen,
          key: const Key('expenses-tab'),
        ),
        '/groups/g-eur/payments': (
          path: '/groups/g-eur/payments',
          screen: GroupDetailScreen,
          key: const Key('payments-tab'),
        ),
        '/groups/g-eur/payments?tab=payments': (
          path: '/groups/g-eur/payments',
          screen: GroupDetailScreen,
          key: const Key('payments-tab'),
        ),
        '/groups/g-eur/expenses/e-dinner': (
          path: '/groups/g-eur/expenses/e-dinner',
          screen: ExpenseDetailScreen,
          key: const Key('expense-detail-screen'),
        ),
        '/groups/g-eur/expenses/e-dinner/edit': (
          path: '/groups/g-eur/expenses/e-dinner/edit',
          screen: null,
          key: const Key('expense-edit-route'),
        ),
        '/groups/g-eur/settle': (
          path: '/groups/g-eur/settle',
          screen: SettleUpScreen,
          key: const Key('settle-up-screen'),
        ),
        '/groups/g-eur/stats': (
          path: '/groups/g-eur/stats',
          screen: GroupStatsScreen,
          key: const Key('group-stats-screen'),
        ),
        '/groups/g-eur/settings': (
          path: '/groups/g-eur/settings',
          screen: GroupSettingsScreen,
          key: const Key('group-settings-screen'),
        ),
        '/groups/g-eur/members': (
          path: '/groups/g-eur/members',
          screen: MembersScreen,
          key: const Key('members-screen'),
        ),
        '/friends': (
          path: '/friends',
          screen: FriendsScreen,
          key: const Key('friends-screen'),
        ),
        '/friends/bob': (
          path: '/friends/bob',
          screen: FriendDetailScreen,
          key: const Key('friend-detail-screen'),
        ),
        '/activity': (
          path: '/activity',
          screen: ActivityScreen,
          key: const Key('activity-screen'),
        ),
        '/account': (
          path: '/account',
          screen: AccountScreen,
          key: const Key('account-screen'),
        ),
        '/account/profile': (
          path: '/account/profile',
          screen: ProfileEditScreen,
          key: const Key('profile-edit-screen'),
        ),
        '/account/notifications': (
          path: '/account/notifications',
          screen: NotificationSettingsScreen,
          key: const Key('notification-settings-screen'),
        ),
        '/account/left-groups': (
          path: '/account/left-groups',
          screen: LeftGroupsScreen,
          key: const Key('left-groups-screen'),
        ),
        '/account/left-groups/g-left': (
          path: '/account/left-groups/g-left',
          screen: GroupDetailScreen,
          key: const Key('group-readonly-lock'),
        ),
        '/account/about': (
          path: '/account/about',
          screen: AboutScreen,
          key: const Key('account-about-screen'),
        ),
        '/account/server': (
          path: '/account/server',
          screen: ServerAddressScreen,
          key: const Key('server-change-warning'),
        ),
        '/invite/tok-deep': (
          path: '/invite/tok-deep',
          screen: JoinPreviewScreen,
          key: const Key('join-preview-screen'),
        ),
        '/join/tok-deep': (
          path: '/join/tok-deep',
          screen: JoinPreviewScreen,
          key: const Key('join-preview-screen'),
        ),
        '/join-error': (
          path: '/join-error',
          screen: InviteExpiredScreen,
          key: const Key('invite-expired-screen'),
        ),
        '/join-error?reason=invalid': (
          path: '/join-error',
          screen: InviteExpiredScreen,
          key: const Key('invite-invalid-screen'),
        ),
      };

      for (final entry in cases.entries) {
        harness.router.go(entry.key);
        await tester.pumpAndSettle();
        final expected = entry.value;
        expect(harness.path, expected.path, reason: entry.key);
        final screen = expected.screen;
        if (screen != null) {
          expect(find.byType(screen), findsOneWidget, reason: entry.key);
        }
        final key = expected.key;
        if (key != null) {
          expect(find.byKey(key), findsOneWidget, reason: entry.key);
        }
        expect(tester.takeException(), isNull, reason: entry.key);
      }
    });

    testWidgets('auth and root routes redirect signed-in visitors to Groups', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      final harness = await _signedInHarness(tester, db: db);
      for (final route in <String>[
        '/',
        '/boot',
        '/welcome',
        '/sign-in',
        '/sign-up',
        '/check-email',
        '/forgot-password',
        '/reset-password',
        '/server',
        '/auth/callback',
      ]) {
        harness.router.go(route);
        await tester.pumpAndSettle();
        expect(harness.path, '/groups', reason: route);
        expect(find.byType(GroupsScreen), findsOneWidget, reason: route);
        expect(tester.takeException(), isNull, reason: route);
      }
    });

    testWidgets('unknown routes and missing targets stay safe', (tester) async {
      final db = openGroupsTestDb();
      await seedGroupDetailFixture(db);
      final harness = await _signedInHarness(tester, db: db);

      harness.router.go('/does-not-exist/deep');
      await tester.pumpAndSettle();
      expect(harness.path, '/groups');
      expect(find.byType(GroupsScreen), findsOneWidget);

      harness.router.go('/groups/missing-group');
      await tester.pumpAndSettle();
      expect(harness.path, '/groups/missing-group');
      expect(find.byType(GroupDetailScreen), findsOneWidget);
      expect(find.byKey(const Key('group-detail-screen')), findsOneWidget);

      harness.router.go('/groups/g-eur/expenses/missing-expense');
      await tester.pumpAndSettle();
      expect(find.byType(ExpenseDetailScreen), findsOneWidget);
      expect(find.byKey(const Key('expense-detail-screen')), findsOneWidget);

      harness.router.go('/friends/unknown-friend');
      await tester.pumpAndSettle();
      expect(find.byType(FriendDetailScreen), findsOneWidget);
      expect(find.byKey(const Key('friend-detail-screen')), findsOneWidget);

      harness.router.go('/account/left-groups/missing-left-group');
      await tester.pumpAndSettle();
      expect(find.byType(GroupDetailScreen), findsOneWidget);
      expect(find.byKey(const Key('group-readonly-lock')), findsOneWidget);

      expect(tester.takeException(), isNull);
    });

    testWidgets('group deep-link aliases resolve to expected tabs', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedGroupDetailFixture(db);
      final harness = await _signedInHarness(tester, db: db);
      final aliases = <String, Key>{
        '/groups/g-eur?tab=balances': const Key('balances-tab'),
        '/groups/g-eur?tab=payments': const Key('payments-tab'),
        '/groups/g-eur/payments': const Key('payments-tab'),
        '/groups/g-eur/payments?tab=balances': const Key('balances-tab'),
      };
      for (final entry in aliases.entries) {
        harness.router.go(entry.key);
        await tester.pumpAndSettle();
        expect(find.byKey(entry.value), findsOneWidget, reason: entry.key);
        expect(tester.takeException(), isNull, reason: entry.key);
      }
    });
  });

  group('deep-link map sweep (ui-spec §9.1)', () {
    testWidgets('every §9.1 link parses and resolves when signed in', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedGroupDetailFixture(db);
      final listener = TestAppLinkListener();
      addTearDown(listener.dispose);
      final harness = await _signedInHarness(
        tester,
        db: db,
        extraOverrides: <Override>[
          appLinkListenerProvider.overrideWithValue(listener),
        ],
      );

      const cases = <String, String>{
        'teilo://': '/groups',
        'https://teilo.app/': '/groups',
        'teilo://invite/tok-one': '/invite/tok-one',
        'https://teilo.app/join/tok-two': '/join/tok-two',
        'teilo://auth/callback?code=abc': '/groups',
        'teilo://reset-password?code=xyz': '/groups',
        'https://teilo.app/groups/g-eur': '/groups/g-eur',
        'https://teilo.app/groups/g-eur/expenses/e-dinner':
            '/groups/g-eur/expenses/e-dinner',
        'https://teilo.app/groups/g-eur/payments': '/groups/g-eur/payments',
        'https://teilo.app/groups/g-eur?tab=balances': '/groups/g-eur',
        'https://teilo.app/groups/g-eur/stats': '/groups/g-eur/stats',
        'https://teilo.app/groups/g-eur/settings': '/groups/g-eur/settings',
        'https://teilo.app/friends/bob': '/friends/bob',
      };

      for (final entry in cases.entries) {
        final uri = Uri.parse(entry.key);
        final target = parseAppLink(uri);
        expect(target.isUnknown, isFalse, reason: entry.key);
        listener.emit(uri);
        await tester.pumpAndSettle();
        expect(harness.path, entry.value, reason: entry.key);
        expect(tester.takeException(), isNull, reason: entry.key);
      }
      expect(find.byType(FriendsScreen), findsNothing);
      expect(find.byType(FriendDetailScreen), findsOneWidget);
    });

    testWidgets('signed-out deep links redirect or open public screens', (
      tester,
    ) async {
      final listener = TestAppLinkListener();
      addTearDown(listener.dispose);
      final harness = await _signedOutHarness(
        tester,
        extraOverrides: <Override>[
          appLinkListenerProvider.overrideWithValue(listener),
        ],
      );

      listener.emit(Uri.parse('teilo://'));
      await tester.pumpAndSettle();
      expect(harness.path, '/welcome');
      expect(find.byType(WelcomeScreen), findsOneWidget);

      listener.emit(Uri.parse('teilo://reset-password?code=reset-1'));
      await tester.pumpAndSettle();
      expect(harness.path, '/reset-password');
      expect(find.byType(ResetPasswordScreen), findsOneWidget);

      listener.emit(Uri.parse('teilo://auth/callback?code=mail-1'));
      await tester.pumpAndSettle();
      expect(harness.path, '/check-email');
      expect(find.byType(CheckEmailScreen), findsOneWidget);

      listener.emit(Uri.parse('https://teilo.app/invite/tok-one'));
      await tester.pumpAndSettle();
      expect(harness.path, '/welcome');
      expect(harness.uri.queryParameters['redirect'], '/invite/tok-one');

      listener.emit(Uri.parse('https://teilo.app/join/tok-two'));
      await tester.pumpAndSettle();
      expect(harness.path, '/welcome');
      expect(harness.uri.queryParameters['redirect'], '/join/tok-two');
      expect(tester.takeException(), isNull);
    });

    testWidgets('left group read-only deep link matches the §9.1 edge target', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedLeftGroupFixture(db);
      final harness = await _signedInHarness(tester, db: db);
      harness.router.go(TeiloRoutes.accountLeftGroup('g-left'));
      await tester.pumpAndSettle();
      expect(find.byType(GroupDetailScreen), findsOneWidget);
      expect(find.byKey(const Key('group-readonly-lock')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
