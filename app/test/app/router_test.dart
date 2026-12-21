import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/deeplinks.dart';
import 'package:teilo/app/router.dart';
import 'package:teilo/app/routes.dart';
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/features/account/presentation/about_screen.dart';
import 'package:teilo/features/account/presentation/account_screen.dart';
import 'package:teilo/features/account/presentation/left_groups_screen.dart';
import 'package:teilo/features/account/presentation/notification_settings_screen.dart';
import 'package:teilo/features/account/presentation/profile_edit_screen.dart';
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
import 'package:teilo/features/groups/presentation/group_detail_screen.dart';
import 'package:teilo/features/groups/presentation/group_stats_screen.dart';
import 'package:teilo/features/groups/presentation/groups_screen.dart';
import 'package:teilo/features/invites/data/invite_flow_repository.dart';
import 'package:teilo/features/invites/presentation/invite_expired_screen.dart';
import 'package:teilo/features/invites/presentation/join_preview_screen.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

import '../features/invites/invite_test_helpers.dart';
import 'router_test_helpers.dart';

void main() {
  group('createTeiloRouter', () {
    testWidgets('starts on /boot while boot loading and holds the splash', (
      tester,
    ) async {
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedOut(),
        bootState: const BootState.loading(),
      );

      expect(
        harness.router.routerDelegate.currentConfiguration.uri.path,
        '/boot',
      );
      expect(find.byType(BootScreen), findsOneWidget);
      expect(find.byKey(const Key('boot-surface')), findsOneWidget);
      expect(find.text('Opening ledger'), findsOneWidget);

      harness.router.go('/groups');
      await tester.pumpAndSettle();
      expect(harness.path, '/boot');
    });

    testWidgets(
      'signed-out protected routes redirect to Welcome with redirect',
      (tester) async {
        final harness = await pumpTeiloRouter(
          tester,
          authState: const AuthState.signedOut(),
          bootState: const BootState.readySignedOut(),
        );

        expect(harness.path, '/welcome');
        expect(find.byType(WelcomeScreen), findsOneWidget);

        for (final protected in <String>[
          '/groups',
          '/friends',
          '/activity',
          '/account',
          '/account/profile',
          '/groups/g1/expenses/e1',
          '/groups/g1/expenses/e1/edit',
          '/friends/u1',
        ]) {
          harness.router.go(protected);
          await tester.pumpAndSettle();
          expect(harness.path, '/welcome');
          expect(find.byType(WelcomeScreen), findsOneWidget);
          expect(harness.uri.queryParameters['redirect'], protected);
        }
      },
    );

    testWidgets('server unreachable lands on Welcome error state', (
      tester,
    ) async {
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedOut(),
        bootState: const BootState.serverUnreachable('offline'),
      );

      expect(harness.path, '/welcome');
      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(find.byKey(const Key('server-unreachable')), findsOneWidget);
      final context = tester.element(find.byType(WelcomeScreen));
      final l10n = AppLocalizations.of(context)!;
      expect(find.text(l10n.serverUnreachable), findsOneWidget);
    });

    testWidgets('signed-in user enters Groups and auth routes go to Groups', (
      tester,
    ) async {
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedIn('user-1'),
        bootState: const BootState.readyAuthenticated(testAuthUser),
      );

      expect(harness.path, '/groups');
      expect(find.byType(GroupsScreen), findsOneWidget);
      expect(goGroup('g1'), '/groups/g1');

      for (final authRoute in <String>[
        '/sign-in',
        '/sign-up',
        '/check-email',
        '/forgot-password',
        '/reset-password',
        '/server',
        '/auth/callback',
      ]) {
        harness.router.go(authRoute);
        await tester.pumpAndSettle();
        expect(harness.path, '/groups');
      }
    });

    testWidgets('auth state changes trigger redirect refresh', (tester) async {
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedOut(),
        bootState: const BootState.readySignedOut(),
      );
      expect(harness.path, '/welcome');

      harness.auth.emit(const AuthState.signedIn('user-1'));
      harness.boot.emit(const BootState.readyAuthenticated(testAuthUser));
      await tester.pumpAndSettle();
      expect(harness.path, '/groups');
      expect(find.byType(GroupsScreen), findsOneWidget);

      harness.auth.emit(const AuthState.bootstrapping());
      harness.boot.emit(const BootState.loading());
      await tester.pumpAndSettle();
      expect(harness.path, '/boot');

      harness.auth.emit(const AuthState.signedOut());
      harness.boot.emit(const BootState.readySignedOut());
      await tester.pumpAndSettle();
      expect(harness.path, '/welcome');
    });

    testWidgets('deep-link splash redirect settles into Groups once ready', (
      tester,
    ) async {
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.bootstrapping(),
        bootState: const BootState.loading(),
        extraOverrides: [
          inviteFlowRepositoryProvider.overrideWithValue(
            FakeInviteFlowRepository(previewResult: fixtureInvitePreview()),
          ),
        ],
      );
      expect(harness.path, '/boot');

      harness.router.go('/invite/tok-splash');
      await tester.pumpAndSettle();
      expect(harness.path, '/boot');
      expect(harness.uri.queryParameters['redirect'], '/invite/tok-splash');

      harness.auth.emit(const AuthState.signedIn('user-1'));
      harness.boot.emit(const BootState.readyAuthenticated(testAuthUser));
      await tester.pumpAndSettle();
      expect(harness.path, '/invite/tok-splash');
      expect(find.byType(JoinPreviewScreen), findsOneWidget);
      expect(find.text('Porto Spring'), findsOneWidget);
    });

    testWidgets('boot preserves recovery deep link query until ready', (
      tester,
    ) async {
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.bootstrapping(),
        bootState: const BootState.loading(),
      );

      harness.router.go('/reset-password?code=recovery-code');
      await tester.pumpAndSettle();
      expect(harness.path, '/boot');
      expect(
        harness.uri.queryParameters['redirect'],
        '/reset-password?code=recovery-code',
      );

      harness.auth.emit(const AuthState.signedOut());
      harness.boot.emit(const BootState.readySignedOut());
      await tester.pumpAndSettle();
      expect(harness.path, '/reset-password');
      expect(harness.uri.queryParameters['code'], 'recovery-code');
      expect(find.byType(ResetPasswordScreen), findsOneWidget);
    });

    testWidgets('signed-out invite redirect resumes after sign-in', (
      tester,
    ) async {
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedOut(),
        bootState: const BootState.readySignedOut(),
        extraOverrides: [
          inviteFlowRepositoryProvider.overrideWithValue(
            FakeInviteFlowRepository(previewResult: fixtureInvitePreview()),
          ),
        ],
      );

      harness.router.go('/invite/invite-token-1');
      await tester.pumpAndSettle();
      expect(harness.path, '/welcome');
      expect(harness.uri.queryParameters['redirect'], '/invite/invite-token-1');

      await tester.tap(find.byKey(const Key('welcome-sign-in')));
      await tester.pumpAndSettle();
      expect(harness.path, '/sign-in');
      expect(harness.uri.queryParameters['redirect'], '/invite/invite-token-1');

      harness.auth.emit(const AuthState.signedIn('user-1'));
      harness.boot.emit(const BootState.readyAuthenticated(testAuthUser));
      await tester.pumpAndSettle();
      expect(harness.path, '/invite/invite-token-1');
      expect(find.byType(JoinPreviewScreen), findsOneWidget);
    });

    testWidgets('/join/:token preserves redirect through sign-in', (
      tester,
    ) async {
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedOut(),
        bootState: const BootState.readySignedOut(),
        extraOverrides: [
          inviteFlowRepositoryProvider.overrideWithValue(
            FakeInviteFlowRepository(previewResult: fixtureInvitePreview()),
          ),
        ],
      );

      harness.router.go('/join/join-token-2');
      await tester.pumpAndSettle();
      expect(harness.path, '/welcome');
      expect(harness.uri.queryParameters['redirect'], '/join/join-token-2');

      harness.auth.emit(const AuthState.signedIn('user-1'));
      harness.boot.emit(const BootState.readyAuthenticated(testAuthUser));
      await tester.pumpAndSettle();
      expect(harness.path, '/join/join-token-2');
      expect(find.byType(JoinPreviewScreen), findsOneWidget);
    });

    testWidgets('auth routes expose all placeholder screens', (tester) async {
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedOut(),
        bootState: const BootState.readySignedOut(),
      );

      final routes = <String, ({String path, Type screen})>{
        '/sign-in': (path: '/sign-in', screen: SignInScreen),
        '/sign-up': (path: '/sign-up', screen: SignUpScreen),
        '/check-email': (path: '/check-email', screen: CheckEmailScreen),
        '/forgot-password': (
          path: '/forgot-password',
          screen: ForgotPasswordScreen,
        ),
        '/reset-password': (
          path: '/reset-password',
          screen: ResetPasswordScreen,
        ),
        '/server': (path: '/server', screen: ServerAddressScreen),
        '/auth/callback': (path: '/check-email', screen: CheckEmailScreen),
        '/join-error': (path: '/join-error', screen: InviteExpiredScreen),
      };
      for (final entry in routes.entries) {
        harness.router.go(entry.key);
        await tester.pumpAndSettle();
        expect(harness.path, entry.value.path);
        expect(find.byType(entry.value.screen), findsOneWidget);
      }
    });

    testWidgets('route params and query tabs propagate to placeholders', (
      tester,
    ) async {
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedIn('user-1'),
        bootState: const BootState.readyAuthenticated(testAuthUser),
      );

      harness.router.go('/groups/g1?tab=balances');
      await tester.pumpAndSettle();
      expect(harness.path, '/groups/g1');
      expect(harness.uri.queryParameters['tab'], 'balances');
      expect(find.byType(GroupDetailScreen), findsOneWidget);
      expect(find.byKey(const Key('group-detail-screen')), findsOneWidget);

      harness.router.go('/groups/g1?tab=payments');
      await tester.pumpAndSettle();
      expect(harness.path, '/groups/g1');
      expect(harness.uri.queryParameters['tab'], 'payments');
      expect(find.byType(GroupDetailScreen), findsOneWidget);

      harness.router.go('/groups/g1/payments');
      await tester.pumpAndSettle();
      expect(harness.path, '/groups/g1/payments');
      expect(find.byType(GroupDetailScreen), findsOneWidget);

      harness.router.go('/groups/g1/expenses/e1');
      await tester.pumpAndSettle();
      expect(find.byType(ExpenseDetailScreen), findsOneWidget);
      expect(find.byKey(const Key('expense-detail-screen')), findsOneWidget);

      harness.router.go('/groups/g1/settle');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('settle-up-screen')), findsOneWidget);

      harness.router.go('/groups/g1/stats');
      await tester.pumpAndSettle();
      expect(find.byType(GroupStatsScreen), findsOneWidget);
      expect(find.byKey(const Key('group-stats-screen')), findsOneWidget);

      harness.router.go('/groups/g1/settings');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('group-settings-screen')), findsOneWidget);

      harness.router.go('/groups/g1/members');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('members-screen')), findsOneWidget);

      harness.router.go('/friends/u9');
      await tester.pumpAndSettle();
      expect(find.byType(FriendDetailScreen), findsOneWidget);
      expect(find.byKey(const Key('friend-detail-screen')), findsOneWidget);

      harness.router.go('/account');
      await tester.pumpAndSettle();
      expect(find.byType(AccountScreen), findsOneWidget);

      harness.router.go('/account/profile');
      await tester.pumpAndSettle();
      expect(find.byType(ProfileEditScreen), findsOneWidget);
      expect(find.byKey(const Key('profile-edit-screen')), findsOneWidget);

      harness.router.go('/account/notifications');
      await tester.pumpAndSettle();
      expect(find.byType(NotificationSettingsScreen), findsOneWidget);

      harness.router.go('/account/left-groups');
      await tester.pumpAndSettle();
      expect(find.byType(LeftGroupsScreen), findsOneWidget);

      harness.router.go('/account/left-groups/g2');
      await tester.pumpAndSettle();
      expect(find.byType(GroupDetailScreen), findsOneWidget);
      expect(find.byKey(const Key('group-detail-screen')), findsOneWidget);

      harness.router.go('/account/about');
      await tester.pumpAndSettle();
      expect(find.byType(AboutScreen), findsOneWidget);
      expect(find.byKey(const Key('account-about-screen')), findsOneWidget);

      harness.router.go('/account/server');
      await tester.pumpAndSettle();
      expect(find.byType(ServerAddressScreen), findsOneWidget);
      expect(find.byKey(const Key('server-change-warning')), findsOneWidget);
    });

    testWidgets('unknown routes fall back to the home destination', (
      tester,
    ) async {
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedIn('user-1'),
        bootState: const BootState.readyAuthenticated(testAuthUser),
      );

      harness.router.go('/does-not-exist');
      await tester.pumpAndSettle();
      expect(harness.path, '/groups');
      expect(find.byType(GroupsScreen), findsOneWidget);
    });

    testWidgets('unknown routes while signed out fall back to Welcome', (
      tester,
    ) async {
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedOut(),
        bootState: const BootState.readySignedOut(),
      );

      harness.router.go('/no-such-route/deep');
      await tester.pumpAndSettle();
      expect(harness.path, '/welcome');
      expect(find.byType(WelcomeScreen), findsOneWidget);
    });

    testWidgets('back navigation pops pushed routes', (tester) async {
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedIn('user-1'),
        bootState: const BootState.readyAuthenticated(testAuthUser),
      );

      harness.router.go('/groups');
      await tester.pumpAndSettle();
      harness.router.go('/groups/g1');
      await tester.pumpAndSettle();
      expect(find.byType(GroupDetailScreen), findsOneWidget);

      harness.router.go('/groups/g1/expenses/e1');
      await tester.pumpAndSettle();
      expect(find.byType(ExpenseDetailScreen), findsOneWidget);

      harness.router.pop();
      await tester.pumpAndSettle();
      expect(harness.path, '/groups/g1');
      expect(find.byType(GroupDetailScreen), findsOneWidget);

      harness.router.pop();
      await tester.pumpAndSettle();
      expect(harness.path, '/groups');
      expect(find.byType(GroupsScreen), findsOneWidget);
    });

    testWidgets('app link listener hook navigates to parsed targets', (
      tester,
    ) async {
      final listener = TestAppLinkListener(
        initial: Uri.parse('https://teilo.app/groups/g7'),
      );
      addTearDown(listener.dispose);

      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedIn('user-1'),
        bootState: const BootState.readyAuthenticated(testAuthUser),
        extraOverrides: [appLinkListenerProvider.overrideWithValue(listener)],
      );

      expect(harness.path, '/groups/g7');
      expect(find.byType(GroupDetailScreen), findsOneWidget);

      listener.emit(Uri.parse('teilo://friends/u2'));
      await tester.pumpAndSettle();
      expect(harness.path, '/friends/u2');
      expect(find.byType(FriendDetailScreen), findsOneWidget);

      listener.emit(Uri.parse('https://teilo.app/unknown'));
      await tester.pumpAndSettle();
      expect(harness.path, '/groups');
    });

    testWidgets('welcome preserves redirect while navigating to server', (
      tester,
    ) async {
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedOut(),
        bootState: const BootState.readySignedOut(),
      );
      harness.router.go('/invite/tok');
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('welcome-sign-in')));
      await tester.pumpAndSettle();
      expect(harness.path, '/sign-in');
      expect(harness.uri.queryParameters['redirect'], '/invite/tok');
    });

    testWidgets('router disposes cleanly', (tester) async {
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedOut(),
        bootState: const BootState.readySignedOut(),
      );
      expect(harness.container.read(teiloRouterProvider), isA<GoRouter>());
    });
  });
}
