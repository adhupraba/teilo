import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/api/api.dart' as api;
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/auth/auth_gateway.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/core/sync/notice_controller.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/features/account/data/account_repository.dart';
import 'package:teilo/features/auth/presentation/server_address_screen.dart';
import 'package:teilo/features/auth/presentation/sign_in_screen.dart';
import 'package:teilo/features/auth/presentation/welcome_screen.dart';
import 'package:teilo/features/common/presentation/notice_copy.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

import '../../app/router_test_helpers.dart';
import '../../core/database/database_test_utils.dart';
import '../../support/fake_api.dart';
import '../../support/fake_auth_gateway.dart';
import '../account/account_test_helpers.dart';
import '../groups/groups_test_helpers.dart';
import 'auth_test_helpers.dart';

const AuthSession _session = AuthSession(
  userId: 'user-1',
  accessToken: 'access-token-1',
  refreshToken: 'refresh-token-1',
  email: 'alice@example.com',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Auth screen notices', () {
    testWidgets('renders ServerChanged notice on Welcome', (tester) async {
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedOut(),
        bootState: const BootState.readySignedOut(),
      );
      expect(find.byType(WelcomeScreen), findsOneWidget);

      harness.container
          .read(noticeControllerProvider.notifier)
          .enqueue(const NoticeEvent.serverChanged());
      await tester.pumpAndSettle();

      expect(find.text('Server changed. Sign in again.'), findsOneWidget);
      expect(find.byType(TeiloNoticeToast), findsOneWidget);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.byType(TeiloNoticeToast), findsNothing);
    });

    testWidgets('renders confirmation notice on Sign in', (tester) async {
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedOut(),
        bootState: const BootState.readySignedOut(),
      );
      harness.router.go('/sign-in');
      await tester.pumpAndSettle();
      expect(find.byType(SignInScreen), findsOneWidget);

      harness.container
          .read(noticeControllerProvider.notifier)
          .enqueue(
            const NoticeEvent.confirmationEmailResent(
              email: 'alice@example.com',
            ),
          );
      await tester.pumpAndSettle();

      expect(
        find.text('Confirmation email sent again to alice@example.com.'),
        findsOneWidget,
      );
    });

    testWidgets('renders ServerSaved notice on Server address', (tester) async {
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedOut(),
        bootState: const BootState.readySignedOut(),
      );
      harness.router.go('/server');
      await tester.pumpAndSettle();
      expect(find.byType(ServerAddressScreen), findsOneWidget);

      harness.container
          .read(noticeControllerProvider.notifier)
          .enqueue(const NoticeEvent.serverSaved());
      await tester.pumpAndSettle();

      expect(
        find.text('Server saved. Sign in with an account on this server.'),
        findsOneWidget,
      );
    });

    testWidgets('notices survive route changes', (tester) async {
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedOut(),
        bootState: const BootState.readySignedOut(),
      );
      harness.container
          .read(noticeControllerProvider.notifier)
          .enqueue(const NoticeEvent.serverSaved());
      await tester.pumpAndSettle();
      expect(
        find.text('Server saved. Sign in with an account on this server.'),
        findsOneWidget,
      );

      harness.router.go('/sign-in');
      await tester.pumpAndSettle();
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(
        find.text('Server saved. Sign in with an account on this server.'),
        findsOneWidget,
      );
    });

    testWidgets('queues notices and auto-dismisses from the root overlay', (
      tester,
    ) async {
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedOut(),
        bootState: const BootState.readySignedOut(),
      );
      harness.container.read(noticeControllerProvider.notifier)
        ..enqueue(const NoticeEvent.serverChanged())
        ..enqueue(const NoticeEvent.serverSaved());
      await tester.pumpAndSettle();

      expect(find.text('Server changed. Sign in again.'), findsOneWidget);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(
        find.text('Server saved. Sign in with an account on this server.'),
        findsOneWidget,
      );
    });
  });

  group('Shell and account notices', () {
    testWidgets('renders conflict notice with actor and item on tab shell, '
        'offset above nav', (tester) async {
      final db = openTestDatabase();
      addTearDown(db.close);
      await seedProfile(db, id: 'bob', displayName: 'Bob');
      await seedGroup(db, id: 'g1', name: 'Lisbon Weekend');
      await seedMember(db, groupId: 'g1', userId: 'user-1', role: 'owner');
      await seedExpense(
        db,
        id: 'e1',
        groupId: 'g1',
        description: 'Dinner at Time Out Market',
        amountMinor: 4500,
        payers: const <String, int>{'user-1': 4500},
        splits: const <String, int>{'user-1': 4500},
      );
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedIn('user-1'),
        bootState: const BootState.readyAuthenticated(testAuthUser),
        database: db,
      );
      expect(harness.path, '/groups');

      harness.container
          .read(noticeControllerProvider.notifier)
          .enqueue(
            const NoticeEvent.conflict(
              entityType: 'expense',
              actorUserId: 'bob',
              groupId: 'g1',
              entityId: 'e1',
            ),
          );
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Dinner at Time Out Market was changed by Bob; your edit was not '
          'applied.',
        ),
        findsOneWidget,
      );
      final toast = tester.getRect(find.byType(TeiloNoticeToast));
      final nav = tester.getRect(
        find.byKey(const Key('teilo-ios-nav-capsule')),
      );
      expect(toast.bottom, lessThanOrEqualTo(nav.top));
    });

    testWidgets('falls back to Someone for unknown actor', (tester) async {
      final db = openTestDatabase();
      addTearDown(db.close);
      await seedGroup(db, id: 'g1', name: 'Lisbon Weekend');
      await seedMember(db, groupId: 'g1', userId: 'user-1', role: 'owner');
      await seedExpense(
        db,
        id: 'e1',
        groupId: 'g1',
        description: 'Dinner at Time Out Market',
        amountMinor: 4500,
        payers: const <String, int>{'user-1': 4500},
        splits: const <String, int>{'user-1': 4500},
      );
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedIn('user-1'),
        bootState: const BootState.readyAuthenticated(testAuthUser),
        database: db,
      );
      harness.container
          .read(noticeControllerProvider.notifier)
          .enqueue(
            const NoticeEvent.conflict(
              entityType: 'expense',
              actorUserId: 'missing',
              groupId: 'g1',
              entityId: 'e1',
            ),
          );
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Dinner at Time Out Market was changed by Someone; your edit was '
          'not applied.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('problem, group lifecycle and account notices use ARB copy', (
      tester,
    ) async {
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedOut(),
        bootState: const BootState.readySignedOut(),
      );
      harness.container
          .read(noticeControllerProvider.notifier)
          .enqueue(
            const NoticeEvent.conflict(
              entityType: 'group',
              groupId: 'g1',
              entityId: 'g1',
              problemCode: 'group_not_empty',
            ),
          );
      await tester.pumpAndSettle();
      expect(
        find.text(
          "This group still has expenses or payments. It can't be deleted.",
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      harness.container
          .read(noticeControllerProvider.notifier)
          .enqueue(
            const NoticeEvent.groupLeft(
              groupId: 'g1',
              groupName: 'Lisbon Weekend',
            ),
          );
      await tester.pumpAndSettle();
      expect(find.text('You left Lisbon Weekend.'), findsOneWidget);

      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      harness.container
          .read(noticeControllerProvider.notifier)
          .enqueue(const NoticeEvent.profileSaved());
      await tester.pumpAndSettle();
      expect(find.text('Profile saved.'), findsOneWidget);

      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      harness.container
          .read(noticeControllerProvider.notifier)
          .enqueue(const NoticeEvent.leftGroup(groupId: 'g1'));
      await tester.pumpAndSettle();
      expect(find.text('You left this group.'), findsOneWidget);
    });

    test('problem codes map to exact action copy', () {
      final l10n = lookupAppLocalizations(const Locale('en'));
      expect(
        noticeCopyForEvent(
          l10n,
          const NoticeEvent.validationRejected(
            entityType: 'group',
            problemCode: 'group_currency_locked',
          ),
        ),
        "Currency can't change because expenses or payments exist.",
      );
      expect(
        noticeCopyForEvent(
          l10n,
          const NoticeEvent.conflict(
            entityType: 'group_member',
            problemCode: 'member_limit_reached',
          ),
        ),
        'This group has reached its member limit.',
      );
      expect(
        noticeCopyForEvent(
          l10n,
          const NoticeEvent.conflict(
            entityType: 'group_member',
            problemCode: 'balance_not_zero',
          ),
        ),
        'Settle this balance in this group first.',
      );
      expect(
        noticeCopyForEvent(
          l10n,
          const NoticeEvent.validationRejected(entityType: 'expense'),
        ),
        'Something went wrong. Try again.',
      );
      expect(
        noticeCopyForEvent(l10n, const NoticeEvent.refreshFromServer()),
        isNotEmpty,
      );
      expect(
        noticeCopyForEvent(l10n, const NoticeEvent.syncFailed()),
        "Couldn't sync. Your changes are safe on this device.",
      );
      expect(
        noticeCopyForEvent(l10n, const NoticeEvent.signedOutDiscarded()),
        'Signed out. Unsynced changes were discarded.',
      );
      expect(
        noticeCopyForEvent(
          l10n,
          const NoticeEvent.leftGroup(
            groupId: 'g1',
            entityType: 'expense',
            entityId: 'e1',
          ),
        ),
        'You left this group; your edit was not applied.',
      );
    });

    testWidgets('Account delete failure and success render one root notice', (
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
      await harness.pumpApp(tester, route: '/account');

      fakeApi.enqueueError('deleteMe', const api.NetworkFailure());
      final deleteRow = find.byKey(const Key('account-row-delete-account'));
      await tester.ensureVisible(deleteRow);
      await tester.tap(deleteRow);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm-cta')));
      await tester.pumpAndSettle();

      const failure =
          "Couldn't delete your account. Check your connection and try again.";
      expect(find.text(failure), findsOneWidget);
      expect(find.byType(TeiloNoticeToast), findsOneWidget);
      expect(find.byKey(const Key('account-notice')), findsNothing);

      fakeApi.enqueueResult('deleteMe', null);
      await tester.ensureVisible(deleteRow);
      await tester.tap(deleteRow);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm-cta')));
      await tester.pumpAndSettle();

      expect(harness.path, '/welcome');
      const deleted =
          'Your account was deleted. Group history stays correct for others.';
      expect(find.text(deleted), findsOneWidget);
      expect(find.text(failure), findsNothing);
      expect(find.byType(TeiloNoticeToast), findsOneWidget);
    });

    testWidgets('reduced motion and 200% text scale notice smoke', (
      tester,
    ) async {
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedOut(),
        bootState: const BootState.readySignedOut(),
        reducedMotion: true,
        textScale: 2,
      );
      harness.container
          .read(noticeControllerProvider.notifier)
          .enqueue(
            const NoticeEvent.conflict(
              entityType: 'expense',
              actorUserId: 'unknown',
              entityId: 'missing',
            ),
          );
      await tester.pumpAndSettle();
      expect(find.byType(TeiloNoticeToast), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(TeiloNoticeToast),
          matching: find.byType(SlideTransition),
        ),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
