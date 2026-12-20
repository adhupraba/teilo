import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/app_links_service.dart';
import 'package:teilo/app/deeplinks.dart';
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/auth/auth_gateway.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/features/auth/data/auth_repository.dart';
import 'package:teilo/features/auth/presentation/check_email_screen.dart';
import 'package:teilo/features/auth/presentation/forgot_password_screen.dart';
import 'package:teilo/features/auth/presentation/reset_password_screen.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

import '../../app/router_test_helpers.dart';
import '../../support/fake_auth_gateway.dart';
import 'auth_test_helpers.dart';

const AuthSession _authSession = AuthSession(
  userId: 'user-1',
  accessToken: 'access-token-1',
  refreshToken: 'refresh-token-1',
  email: 'alice@example.com',
);

class FakeAppLinksPlatform implements AppLinksPlatform {
  final StreamController<Uri> controller = StreamController<Uri>.broadcast();
  Uri? initial;
  Exception? initialError;
  Exception? streamError;
  int initialCalls = 0;

  @override
  Future<Uri?> getInitialLink() async {
    initialCalls++;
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

void main() {
  group('AppLinksService', () {
    test(
      'forwards initial link and stream for auth callback and reset',
      () async {
        final platform = FakeAppLinksPlatform()
          ..initial = Uri.parse('teilo://auth/callback?code=callback-code');
        final logs = <String>[];
        final service = AppLinksService(platform: platform, logSink: logs.add);
        addTearDown(platform.dispose);
        addTearDown(service.dispose);

        final initial = await service.initialLink();
        expect(initial, Uri.parse('teilo://auth/callback?code=callback-code'));
        expect(platform.initialCalls, 1);
        expect(await service.initialLink(), initial);

        final events = <Uri>[];
        final sub = service.links.listen(events.add);
        addTearDown(sub.cancel);
        final reset = Uri.parse(
          'https://api.teilo.app/reset-password?code=reset-456&token=secret-token',
        );
        platform.controller.add(reset);
        await pumpEventQueue();

        expect(events, [reset]);
        expect(logs, isEmpty);
        expect(logs.join('\n'), isNot(contains('secret-token')));
      },
    );

    test('surfaces errors only as runtime types and no token logs', () async {
      final platform = FakeAppLinksPlatform()
        ..initialError = Exception('secret-invite-token')
        ..streamError = Exception('reset-token-789');
      final logs = <String>[];
      final service = AppLinksService(platform: platform, logSink: logs.add);
      addTearDown(platform.dispose);

      expect(await service.initialLink(), isNull);
      final sub = service.links.listen((_) {});
      addTearDown(sub.cancel);
      await pumpEventQueue();
      await service.dispose();

      expect(logs.join('\n'), isNot(contains('secret-invite-token')));
      expect(logs.join('\n'), isNot(contains('reset-token-789')));
      expect(logs.every((line) => line.contains('app-links:')), isTrue);
    });

    test('dispose is idempotent and cancels subscription', () async {
      final platform = FakeAppLinksPlatform();
      final service = AppLinksService(platform: platform);
      addTearDown(platform.dispose);

      final sub = service.links.listen((_) {});
      addTearDown(sub.cancel);
      await service.dispose();
      await service.dispose();
      expect(await service.initialLink(), isNull);
    });
  });

  group('Auth deep link routing', () {
    testWidgets('initial reset link opens Reset password with query', (
      tester,
    ) async {
      final listener = TestAppLinkListener(
        initial: Uri.parse('teilo://reset-password?code=reset-456'),
      );
      addTearDown(listener.dispose);

      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedOut(),
        bootState: const BootState.readySignedOut(),
        extraOverrides: [appLinkListenerProvider.overrideWithValue(listener)],
      );
      await tester.pumpAndSettle();

      expect(harness.path, '/reset-password');
      expect(harness.uri.queryParameters['code'], 'reset-456');
      expect(find.byType(ResetPasswordScreen), findsOneWidget);
    });

    testWidgets('signed-out auth callback routes to Check email flow', (
      tester,
    ) async {
      final listener = TestAppLinkListener();
      addTearDown(listener.dispose);
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedOut(),
        bootState: const BootState.readySignedOut(),
        extraOverrides: [appLinkListenerProvider.overrideWithValue(listener)],
      );

      listener.emit(Uri.parse('https://teilo.app/auth/callback?code=abc-123'));
      await tester.pumpAndSettle();

      expect(harness.path, '/check-email');
      expect(find.byType(CheckEmailScreen), findsOneWidget);
    });

    testWidgets('signed-in auth callback and reset links route to Groups', (
      tester,
    ) async {
      final listener = TestAppLinkListener();
      addTearDown(listener.dispose);
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedIn('user-1'),
        bootState: const BootState.readyAuthenticated(testAuthUser),
        extraOverrides: [appLinkListenerProvider.overrideWithValue(listener)],
      );

      listener.emit(Uri.parse('teilo://auth/callback?code=abc-123'));
      await tester.pumpAndSettle();
      expect(harness.path, '/groups');

      listener.emit(Uri.parse('teilo://reset-password?code=reset-456'));
      await tester.pumpAndSettle();
      expect(harness.path, '/groups');
    });
  });

  group('Auth PKCE deep-link flow', () {
    AppLocalizations l10nOf(WidgetTester tester) {
      return AppLocalizations.of(tester.element(find.byType(Scaffold).first))!;
    }

    testWidgets('signed-out callback exchanges code and signs in', (
      tester,
    ) async {
      final gateway = FakeAuthGateway(
        exchangeResult: const AuthLinkSignedIn(session: _authSession),
      );
      final listener = TestAppLinkListener(
        initial: Uri.parse(
          'https://api.teilo.app/auth/callback?code=callback-code&token=secret',
        ),
      );
      addTearDown(listener.dispose);
      final harness = await AuthHarness.start(
        initialGateway: gateway,
        appLinkListener: listener,
      );
      await harness.pumpApp(tester);

      expect(gateway.exchangeCodes, ['callback-code']);
      expect(
        harness.container.read(authControllerProvider),
        const AuthState.signedIn('user-1'),
      );
      expect(
        harness.container.read(bootControllerProvider),
        isA<BootReadyAuthenticated>(),
      );
      expect(harness.path, '/groups');
    });

    testWidgets('signed-out callback expired shows inline Check email error', (
      tester,
    ) async {
      final gateway = FakeAuthGateway(
        exchangeError: const AuthGatewayException.fromCode(
          AuthErrorCode.unknown,
        ),
      );
      final listener = TestAppLinkListener(
        initial: Uri.parse(
          'teilo://auth/callback?code=expired-code&token=secret-token',
        ),
      );
      addTearDown(listener.dispose);
      final harness = await AuthHarness.start(
        initialGateway: gateway,
        appLinkListener: listener,
      );
      await harness.pumpApp(tester);
      final l10n = l10nOf(tester);

      expect(gateway.exchangeCodes, ['expired-code']);
      expect(harness.path, '/check-email');
      expect(find.byType(CheckEmailScreen), findsOneWidget);
      expect(find.byKey(const Key('auth-error-card')), findsOneWidget);
      expect(find.text(l10n.checkEmailLinkExpiredError), findsOneWidget);
      expect(find.byKey(const Key('check-email-resend')), findsOneWidget);
    });

    testWidgets(
      'callback provider error query skips exchange and shows error',
      (tester) async {
        final gateway = FakeAuthGateway();
        final listener = TestAppLinkListener(
          initial: Uri.parse(
            'teilo://auth/callback?error=access_denied&error_code=otp_expired',
          ),
        );
        addTearDown(listener.dispose);
        final harness = await AuthHarness.start(
          initialGateway: gateway,
          appLinkListener: listener,
        );
        await harness.pumpApp(tester);
        final l10n = l10nOf(tester);

        expect(gateway.exchangeCodes, isEmpty);
        expect(harness.path, '/check-email');
        expect(find.text(l10n.checkEmailLinkExpiredError), findsOneWidget);
      },
    );

    testWidgets('recovery reset link exchanges code and updates password', (
      tester,
    ) async {
      final gateway = FakeAuthGateway(
        exchangeResult: const AuthLinkPasswordRecovery(session: _authSession),
      );
      final listener = TestAppLinkListener(
        initial: Uri.parse(
          'teilo://reset-password?code=reset-code&token=secret-token',
        ),
      );
      addTearDown(listener.dispose);
      final harness = await AuthHarness.start(
        initialGateway: gateway,
        appLinkListener: listener,
      );
      await harness.pumpApp(tester);
      final l10n = l10nOf(tester);

      expect(gateway.exchangeCodes, ['reset-code']);
      expect(harness.path, '/reset-password');
      expect(harness.uri.queryParameters['code'], isNull);
      expect(harness.uri.queryParameters['token'], isNull);
      expect(harness.container.read(passwordRecoveryProvider), isTrue);
      expect(
        harness.container.read(authControllerProvider),
        const AuthState.signedOut(),
      );
      expect(find.byType(ResetPasswordScreen), findsOneWidget);

      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'new-password');
      await tester.enterText(fields.at(1), 'new-password');
      await tester.tap(find.byKey(const Key('reset-submit')));
      await tester.pumpAndSettle();
      final noticeState = harness.container.read(passwordRecoveryProvider);
      expect(noticeState, isFalse);
      expect(gateway.updatedPasswords, ['new-password']);
      expect(gateway.clearRecoverySessionCalls, 1);
      expect(find.text(l10n.passwordUpdatedTitle), findsOneWidget);
      expect(
        harness.container.read(authControllerProvider),
        const AuthState.signedOut(),
      );
    });

    testWidgets('recovery reset expired shows inline error with form kept', (
      tester,
    ) async {
      final gateway = FakeAuthGateway(
        exchangeError: const AuthGatewayException.fromCode(
          AuthErrorCode.unknown,
        ),
      );
      final listener = TestAppLinkListener(
        initial: Uri.parse('teilo://reset-password?code=bad-code'),
      );
      addTearDown(listener.dispose);
      final harness = await AuthHarness.start(
        initialGateway: gateway,
        appLinkListener: listener,
      );
      await harness.pumpApp(tester);
      final l10n = l10nOf(tester);

      expect(gateway.exchangeCodes, ['bad-code']);
      expect(harness.path, '/reset-password');
      expect(find.byType(ResetPasswordScreen), findsOneWidget);
      expect(find.byType(TextField), findsNWidgets(2));
      expect(find.text(l10n.resetLinkExpired), findsOneWidget);
      expect(find.byKey(const Key('reset-expired-action')), findsOneWidget);
      await tester.tap(find.byKey(const Key('reset-expired-action')));
      await tester.pumpAndSettle();
      expect(find.byType(ForgotPasswordScreen), findsOneWidget);
    });

    testWidgets('signed-in recovery reset link opens reset and signs out', (
      tester,
    ) async {
      final gateway = FakeAuthGateway(
        restoredSession: _authSession,
        exchangeResult: const AuthLinkPasswordRecovery(session: _authSession),
      );
      final listener = TestAppLinkListener(
        initial: Uri.parse('teilo://reset-password?code=reset-code'),
      );
      addTearDown(listener.dispose);
      final harness = await AuthHarness.start(
        initialGateway: gateway,
        appLinkListener: listener,
      );
      await harness.pumpApp(tester);
      final l10n = l10nOf(tester);

      expect(gateway.exchangeCodes, ['reset-code']);
      expect(harness.path, '/reset-password');
      expect(harness.container.read(passwordRecoveryProvider), isTrue);
      expect(find.byType(ResetPasswordScreen), findsOneWidget);

      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'new-password');
      await tester.enterText(fields.at(1), 'new-password');
      await tester.tap(find.byKey(const Key('reset-submit')));
      await tester.pumpAndSettle();
      expect(gateway.updatedPasswords, ['new-password']);
      expect(harness.container.read(passwordRecoveryProvider), isFalse);
      expect(
        harness.container.read(authControllerProvider),
        const AuthState.signedOut(),
      );
      expect(
        harness.container.read(bootControllerProvider),
        const BootState.readySignedOut(),
      );
      expect(find.text(l10n.passwordUpdatedTitle), findsOneWidget);
      expect(harness.path, '/reset-password');
    });

    testWidgets('signed-in expired reset link stays in signed-in routing', (
      tester,
    ) async {
      final gateway = FakeAuthGateway(
        restoredSession: _authSession,
        exchangeError: const AuthGatewayException.fromCode(
          AuthErrorCode.unknown,
        ),
      );
      final listener = TestAppLinkListener(
        initial: Uri.parse('teilo://reset-password?code=expired-code'),
      );
      addTearDown(listener.dispose);
      final harness = await AuthHarness.start(
        initialGateway: gateway,
        appLinkListener: listener,
      );
      await harness.pumpApp(tester);

      expect(gateway.exchangeCodes, ['expired-code']);
      expect(harness.container.read(passwordRecoveryProvider), isFalse);
      expect(harness.path, '/groups');
    });
  });
}
