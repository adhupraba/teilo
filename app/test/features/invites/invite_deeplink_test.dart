import 'dart:async';

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/app_links_service.dart';
import 'package:teilo/app/deeplinks.dart';
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/auth/auth_gateway.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/features/auth/presentation/check_email_screen.dart';
import 'package:teilo/features/auth/presentation/sign_in_screen.dart';
import 'package:teilo/features/auth/presentation/sign_up_screen.dart';
import 'package:teilo/features/auth/presentation/welcome_screen.dart';
import 'package:teilo/features/groups/data/groups_repository.dart';
import 'package:teilo/features/groups/presentation/group_detail_screen.dart';
import 'package:teilo/features/invites/data/invite_flow_repository.dart';
import 'package:teilo/features/invites/presentation/join_preview_screen.dart';

import '../../app/router_test_helpers.dart';
import '../../support/fake_api.dart';
import '../../support/fake_auth_gateway.dart';
import '../auth/auth_test_helpers.dart';
import 'invite_test_helpers.dart';

const AuthSession _signedInSession = AuthSession(
  userId: 'user-1',
  accessToken: 'access-token-1',
  refreshToken: 'refresh-token-1',
  email: 'alice@example.com',
);

class _FakeAppLinksPlatform implements AppLinksPlatform {
  final StreamController<Uri> controller = StreamController<Uri>.broadcast();
  Uri? initial;
  Exception? initialError;
  Exception? streamError;

  @override
  Future<Uri?> getInitialLink() async {
    final error = initialError;
    if (error != null) {
      throw error;
    }
    return initial;
  }

  @override
  Stream<Uri> get uriLinkStream {
    final error = streamError;
    if (error != null) {
      return Stream<Uri>.error(error);
    }
    return controller.stream;
  }

  Future<void> dispose() => controller.close();
}

List<String> _captureDebugPrint() {
  final logs = <String>[];
  final previous = debugPrint;
  debugPrint = (message, {wrapWidth}) {
    logs.add(message ?? '');
  };
  addTearDown(() {
    debugPrint = previous;
  });
  return logs;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CurrencyCatalog catalog;
  setUpAll(() async {
    catalog = await CurrencyCatalog.fromAsset();
  });

  group('Deep-link parser route map', () {
    test(
      'routes invite, reset, expense, group, payments, settings, friends',
      () {
        final cases = <Uri, String>{
          Uri.parse('teilo://invite/$secretInviteToken'):
              '/invite/$secretInviteToken',
          Uri.parse('https://teilo.app/invite/tok%20space'):
              '/invite/tok%20space',
          Uri.parse('https://api.teilo.app/join/$secretInviteToken'):
              '/join/$secretInviteToken',
          Uri.parse('teilo://reset-password?code=reset-456'):
              '/reset-password?code=reset-456',
          Uri.parse('https://teilo.app/groups/g1/expenses/e1'):
              '/groups/g1/expenses/e1',
          Uri.parse('https://teilo.app/groups/g1?tab=balances'):
              '/groups/g1?tab=balances',
          Uri.parse('https://teilo.app/groups/g1/payments'):
              '/groups/g1/payments',
          Uri.parse('teilo://groups/g1/settings'): '/groups/g1/settings',
          Uri.parse('teilo://friends/u1'): '/friends/u1',
        };
        for (final entry in cases.entries) {
          final target = parseAppLink(entry.key);
          expect(target.location, entry.value, reason: entry.key.toString());
        }
        expect(
          parseAppLink(Uri.parse('teilo://invite/tok%20space')),
          const InviteAppLinkTarget('tok space'),
        );
        expect(
          parseAppLink(Uri.parse('teilo://reset-password?code=reset-456')),
          const ResetPasswordAppLinkTarget(query: 'code=reset-456'),
        );
        expect(
          parseAppLink(Uri.parse('https://teilo.app/groups/g1/expenses/e1')),
          const ExpenseDetailAppLinkTarget('g1', 'e1'),
        );
        expect(
          parseAppLink(Uri.parse('https://teilo.app/groups/g1?tab=balances')),
          const GroupDetailAppLinkTarget('g1', tab: GroupLinkTab.balances),
        );
        expect(
          parseAppLink(Uri.parse('https://teilo.app/groups/g1/payments')),
          const GroupPaymentsAppLinkTarget('g1'),
        );
        expect(
          parseAppLink(Uri.parse('teilo://groups/g1/settings')),
          const GroupSettingsAppLinkTarget('g1'),
        );
        expect(
          parseAppLink(Uri.parse('teilo://friends/u1')),
          const FriendDetailAppLinkTarget('u1'),
        );
      },
    );

    test('invite and join targets redact tokens in toString', () {
      const invite = InviteAppLinkTarget('secret-invite-token');
      const join = JoinAppLinkTarget('secret-join-token');
      expect(invite.toString(), isNot(contains('secret-')));
      expect(join.toString(), isNot(contains('secret-')));
      expect(invite.toString(), contains('redacted'));
      expect(join.toString(), contains('redacted'));
    });
  });

  group('AppLinksService invite/join handling', () {
    test('forwards invite and join links without logging tokens', () async {
      final platform = _FakeAppLinksPlatform()
        ..initial = Uri.parse('teilo://invite/secret-invite-token');
      final logs = <String>[];
      final service = AppLinksService(platform: platform, logSink: logs.add);
      addTearDown(platform.dispose);
      addTearDown(service.dispose);

      final initial = await service.initialLink();
      expect(initial, Uri.parse('teilo://invite/secret-invite-token'));
      final events = <Uri>[];
      final sub = service.links.listen(events.add);
      addTearDown(sub.cancel);
      final join = Uri.parse('https://teilo.app/join/secret-join-token');
      platform.controller.add(join);
      await pumpEventQueue();

      expect(events, <Uri>[join]);
      expect(logs, isEmpty);
      expect(logs.join('\n'), isNot(contains('secret-invite-token')));
      expect(logs.join('\n'), isNot(contains('secret-join-token')));
    });

    test('surfaces invite link errors as runtime types only', () async {
      final platform = _FakeAppLinksPlatform()
        ..initialError = Exception('secret-invite-token-in-error')
        ..streamError = Exception('secret-join-token-in-error');
      final logs = <String>[];
      final service = AppLinksService(platform: platform, logSink: logs.add);
      addTearDown(platform.dispose);

      expect(await service.initialLink(), isNull);
      final sub = service.links.listen((_) {});
      addTearDown(sub.cancel);
      await pumpEventQueue();
      await service.dispose();

      expect(logs, isNotEmpty);
      final joined = logs.join('\n');
      expect(joined, isNot(contains('secret-invite-token')));
      expect(joined, isNot(contains('secret-join-token')));
      expect(logs.every((line) => line.contains('app-links:')), isTrue);
    });
  });

  group('Invite and join deep-link routing', () {
    testWidgets('signed-in invite link opens preview and never logs token', (
      tester,
    ) async {
      final db = openInviteTestDb();
      final repo = FakeInviteFlowRepository(
        previewResult: fixtureInvitePreview(),
      );
      final listener = TestAppLinkListener(
        initial: Uri.parse('teilo://invite/$secretInviteToken'),
      );
      addTearDown(listener.dispose);
      final logs = _captureDebugPrint();

      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedIn('user-1'),
        bootState: const BootState.readyAuthenticated(testAuthUser),
        database: db,
        extraOverrides: <Override>[
          inviteFlowRepositoryProvider.overrideWithValue(repo),
          appLinkListenerProvider.overrideWithValue(listener),
        ],
      );
      await tester.pumpAndSettle();

      expect(harness.path, '/invite/$secretInviteToken');
      expect(find.byType(JoinPreviewScreen), findsOneWidget);
      expect(find.text('Porto Spring'), findsOneWidget);
      expect(find.textContaining(secretInviteToken), findsNothing);
      expect(repo.previewTokens, <String>[secretInviteToken]);
      expect(logs.join('\n'), isNot(contains(secretInviteToken)));
      expect(
        const InviteAppLinkTarget(secretInviteToken).toString(),
        isNot(contains(secretInviteToken)),
      );

      listener.emit(Uri.parse('https://teilo.app/join/$secretInviteToken'));
      await tester.pumpAndSettle();
      expect(harness.path, '/join/$secretInviteToken');
      expect(find.byType(JoinPreviewScreen), findsOneWidget);
      expect(find.textContaining(secretInviteToken), findsNothing);
      expect(logs.join('\n'), isNot(contains(secretInviteToken)));
    });

    testWidgets('/join/:token signed in opens the same preview', (
      tester,
    ) async {
      final db = openInviteTestDb();
      final repo = FakeInviteFlowRepository(
        previewResult: fixtureInvitePreview(),
      );
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedIn('user-1'),
        bootState: const BootState.readyAuthenticated(testAuthUser),
        database: db,
        extraOverrides: <Override>[
          inviteFlowRepositoryProvider.overrideWithValue(repo),
        ],
      );
      harness.router.go('/join/$secretInviteToken');
      await tester.pumpAndSettle();

      expect(harness.path, '/join/$secretInviteToken');
      expect(find.byType(JoinPreviewScreen), findsOneWidget);
      expect(find.text('Porto Spring'), findsOneWidget);
      expect(repo.previewTokens, <String>[secretInviteToken]);
    });

    testWidgets('URL-encoded invite token reaches preview safely', (
      tester,
    ) async {
      final db = openInviteTestDb();
      final repo = FakeInviteFlowRepository(
        previewResult: fixtureInvitePreview(),
      );
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedIn('user-1'),
        bootState: const BootState.readyAuthenticated(testAuthUser),
        database: db,
        extraOverrides: <Override>[
          inviteFlowRepositoryProvider.overrideWithValue(repo),
        ],
      );
      harness.router.go('/invite/tok%20space');
      await tester.pumpAndSettle();

      expect(find.byType(JoinPreviewScreen), findsOneWidget);
      expect(repo.previewTokens, <String>['tok space']);
      expect(find.textContaining('tok space'), findsNothing);
    });

    testWidgets('signed-out invite deep link resumes preview after sign-in', (
      tester,
    ) async {
      final api = FakeApi();
      final gateway = FakeAuthGateway();
      final listener = TestAppLinkListener(
        initial: Uri.parse('teilo://invite/$secretInviteToken'),
      );
      addTearDown(listener.dispose);
      final logs = _captureDebugPrint();
      final harness = await AuthHarness.start(
        initialGateway: gateway,
        appLinkListener: listener,
        apiClientFactory: (baseUrl, tokenProvider, onSignOut) => api,
        extraOverrides: <Override>[
          currencyCatalogProvider.overrideWith((ref) async => catalog),
        ],
      );
      api.enqueueResult('previewInvite', fixtureInvitePreview());
      await harness.pumpApp(tester);

      expect(harness.path, '/welcome');
      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(
        harness.uri.queryParameters['redirect'],
        '/invite/$secretInviteToken',
      );

      await tester.tap(find.byKey(const Key('welcome-sign-in')));
      await tester.pumpAndSettle();
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(
        harness.uri.queryParameters['redirect'],
        '/invite/$secretInviteToken',
      );

      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'alice@example.com');
      await tester.enterText(fields.at(1), 'password-1');
      await tester.tap(find.byKey(const Key('sign-in-cta')));
      await tester.pumpAndSettle();

      expect(gateway.signInEmails, <String>['alice@example.com']);
      expect(harness.path, '/invite/$secretInviteToken');
      expect(find.byType(JoinPreviewScreen), findsOneWidget);
      expect(find.text('Porto Spring'), findsOneWidget);
      expect(find.textContaining(secretInviteToken), findsNothing);
      expect(logs.join('\n'), isNot(contains(secretInviteToken)));
    });

    testWidgets(
      'signed-out invite deep link resumes preview after immediate sign-up',
      (tester) async {
        final api = FakeApi();
        final gateway = FakeAuthGateway();
        final listener = TestAppLinkListener(
          initial: Uri.parse('teilo://invite/$secretInviteToken'),
        );
        addTearDown(listener.dispose);
        final logs = _captureDebugPrint();
        final harness = await AuthHarness.start(
          initialGateway: gateway,
          appLinkListener: listener,
          apiClientFactory: (baseUrl, tokenProvider, onSignOut) => api,
          extraOverrides: <Override>[
            currencyCatalogProvider.overrideWith((ref) async => catalog),
          ],
        );
        api.enqueueResult('previewInvite', fixtureInvitePreview());
        await harness.pumpApp(tester);
        expect(harness.path, '/welcome');
        expect(find.byType(WelcomeScreen), findsOneWidget);

        await tester.tap(find.byKey(const Key('welcome-sign-up')));
        await tester.pumpAndSettle();
        expect(find.byType(SignUpScreen), findsOneWidget);
        expect(harness.path, '/sign-up');
        expect(
          harness.uri.queryParameters['redirect'],
          '/invite/$secretInviteToken',
        );

        final fields = find.byType(TextField);
        await tester.enterText(fields.at(0), 'Alice');
        await tester.enterText(fields.at(1), 'alice@example.com');
        await tester.enterText(fields.at(2), 'password-1');
        await tester.tap(find.byKey(const Key('sign-up-cta')));
        await tester.pumpAndSettle();

        expect(gateway.signUpDisplayNames, <String>['Alice']);
        expect(gateway.signUpRedirects, <String?>[AuthRedirects.authCallback]);
        expect(harness.path, '/invite/$secretInviteToken');
        expect(find.byType(JoinPreviewScreen), findsOneWidget);
        expect(find.text('Porto Spring'), findsOneWidget);
        expect(find.textContaining(secretInviteToken), findsNothing);
        expect(logs.join('\n'), isNot(contains(secretInviteToken)));
      },
    );

    testWidgets(
      'signed-out invite resumes preview through sign-up email confirmation',
      (tester) async {
        final api = FakeApi();
        final gateway = FakeAuthGateway(
          signUpResult: const SignUpResult(requiresEmailConfirmation: true),
        );
        final listener = TestAppLinkListener(
          initial: Uri.parse('teilo://invite/$secretInviteToken'),
        );
        addTearDown(listener.dispose);
        final logs = _captureDebugPrint();
        final harness = await AuthHarness.start(
          initialGateway: gateway,
          appLinkListener: listener,
          apiClientFactory: (baseUrl, tokenProvider, onSignOut) => api,
          extraOverrides: <Override>[
            currencyCatalogProvider.overrideWith((ref) async => catalog),
          ],
        );
        api.enqueueResult('previewInvite', fixtureInvitePreview());
        await harness.pumpApp(tester);
        expect(harness.path, '/welcome');

        await tester.tap(find.byKey(const Key('welcome-sign-up')));
        await tester.pumpAndSettle();
        expect(find.byType(SignUpScreen), findsOneWidget);
        final fields = find.byType(TextField);
        await tester.enterText(fields.at(0), 'Alice');
        await tester.enterText(fields.at(1), 'alice@example.com');
        await tester.enterText(fields.at(2), 'password-1');
        await tester.tap(find.byKey(const Key('sign-up-cta')));
        await tester.pumpAndSettle();

        expect(find.byType(CheckEmailScreen), findsOneWidget);
        expect(harness.path, '/check-email');
        expect(harness.uri.queryParameters['email'], 'alice@example.com');
        expect(
          harness.uri.queryParameters['redirect'],
          '/invite/$secretInviteToken',
        );
        expect(find.textContaining(secretInviteToken), findsNothing);
        expect(logs.join('\n'), isNot(contains(secretInviteToken)));

        listener.emit(
          Uri.parse('https://teilo.app/auth/callback?code=mail-code-1'),
        );
        await tester.pumpAndSettle();

        expect(gateway.exchangeCodes, <String>['mail-code-1']);
        expect(harness.path, '/invite/$secretInviteToken');
        expect(find.byType(JoinPreviewScreen), findsOneWidget);
        expect(find.text('Porto Spring'), findsOneWidget);
        expect(find.textContaining(secretInviteToken), findsNothing);
        expect(logs.join('\n'), isNot(contains(secretInviteToken)));
      },
    );

    testWidgets(
      'accepted join fetches snapshot, opens group and stores no invite',
      (tester) async {
        final api = FakeApi();
        final gateway = FakeAuthGateway(restoredSession: _signedInSession);
        final listener = TestAppLinkListener(
          initial: Uri.parse('teilo://invite/$secretInviteToken'),
        );
        addTearDown(listener.dispose);
        final logs = _captureDebugPrint();
        final harness = await AuthHarness.start(
          initialGateway: gateway,
          appLinkListener: listener,
          apiClientFactory: (baseUrl, tokenProvider, onSignOut) => api,
          extraOverrides: <Override>[
            currencyCatalogProvider.overrideWith((ref) async => catalog),
          ],
        );
        api
          ..enqueueResult('previewInvite', fixtureInvitePreview())
          ..enqueueResult('acceptInvite', fixtureAcceptResponse())
          ..enqueueResult('groupSnapshot', fixtureJoinSnapshot());
        await harness.pumpApp(tester);
        await tester.pumpAndSettle();

        expect(harness.path, '/invite/$secretInviteToken');
        expect(find.byType(JoinPreviewScreen), findsOneWidget);
        expect(find.text('Porto Spring'), findsOneWidget);

        await tester.tap(find.byKey(const Key('join-cta')));
        await tester.pumpAndSettle();

        expect(
          api.calls.map((call) => call.operation).toList(),
          containsAllInOrder(<String>[
            'previewInvite',
            'acceptInvite',
            'groupSnapshot',
          ]),
        );
        expect(harness.path, '/groups/g-porto');
        expect(find.byType(GroupDetailScreen), findsOneWidget);
        expect(find.byKey(const Key('expenses-empty')), findsOneWidget);
        expect(find.text('NO EXPENSES YET'), findsOneWidget);
        final group = await harness.db.groupsDao.getGroup('g-porto');
        expect(group, isNotNull);
        expect(group!.name, 'Porto Spring');
        final member = await harness.db.groupMembersDao.getMember(
          'g-porto',
          'user-1',
        );
        expect(member, isNotNull);
        expect(member!.leftAt, isNull);
        expect(await harness.db.select(harness.db.localInvites).get(), isEmpty);
        expect(await harness.db.outboxDao.getAll(), isEmpty);
        expect(find.textContaining(secretInviteToken), findsNothing);
        expect(logs.join('\n'), isNot(contains(secretInviteToken)));
      },
    );
  });
}
