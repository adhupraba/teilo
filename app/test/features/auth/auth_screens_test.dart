import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/auth/auth_gateway.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/core/config/cached_config.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/sync/notice_controller.dart';
import 'package:teilo/design/tokens/teilo_colors.dart';
import 'package:teilo/features/auth/data/auth_repository.dart';
import 'package:teilo/features/auth/presentation/check_email_screen.dart';
import 'package:teilo/features/auth/presentation/forgot_password_screen.dart';
import 'package:teilo/features/auth/presentation/reset_password_screen.dart';
import 'package:teilo/features/auth/presentation/server_address_screen.dart';
import 'package:teilo/features/auth/presentation/sign_in_screen.dart';
import 'package:teilo/features/auth/presentation/sign_up_screen.dart';
import 'package:teilo/features/auth/presentation/welcome_screen.dart';
import 'package:teilo/features/common/presentation/confirm_sheet.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

import '../../core/config/test_config_fixtures.dart';
import '../../support/fake_auth_gateway.dart';
import '../../support/golden.dart';
import '../../support/pump.dart';
import 'auth_test_helpers.dart';

const AuthSession _signedInSession = AuthSession(
  userId: 'user-1',
  accessToken: 'access-token-1',
  refreshToken: 'refresh-token-1',
  email: 'alice@example.com',
);

const ServerLimits _limits = ServerLimits(
  maxGroupMembers: 64,
  maxNameLength: 80,
  maxDescriptionLength: 200,
  maxNotesLength: 2000,
  maxCommentLength: 2000,
  maxSettlementNoteLength: 200,
  maxExpenseAmountMinor: 999999999999,
  inviteDefaultExpiryDays: 7,
  inviteMaxUses: 10,
);

final ServerConfig _changeConfig = ServerConfig(
  apiVersion: 'v1',
  authUrl: Uri.parse('https://auth.new.example.com'),
  publishableKey: 'new-key',
  limits: _limits,
);

class DelayedGateway extends FakeAuthGateway {
  final Completer<void> signInGate = Completer<void>();
  final Completer<void> signUpGate = Completer<void>();
  final Completer<void> resetGate = Completer<void>();
  final Completer<void> updateGate = Completer<void>();

  @override
  Future<void> signInWithPassword(String email, String password) async {
    await signInGate.future;
    await super.signInWithPassword(email, password);
  }

  @override
  Future<SignUpResult> signUp(
    String email,
    String password,
    String displayName, {
    String? redirectTo,
  }) async {
    await signUpGate.future;
    return await super.signUp(
      email,
      password,
      displayName,
      redirectTo: redirectTo,
    );
  }

  @override
  Future<void> sendPasswordReset(String email, {String? redirectTo}) async {
    await resetGate.future;
    await super.sendPasswordReset(email, redirectTo: redirectTo);
  }

  @override
  Future<void> updatePassword(String newPassword) async {
    await updateGate.future;
    await super.updatePassword(newPassword);
  }
}

class ErrorGateway extends FakeAuthGateway {
  new({
    this.resendError,
    this.resetError,
    this.updateError,
    super.signInError,
    super.signUpError,
    super.restoredSession,
    super.signUpResult,
  });

  final Exception? resendError;
  final Exception? resetError;
  final Exception? updateError;

  @override
  Future<void> resendVerificationEmail(
    String email, {
    String? redirectTo,
  }) async {
    calls.add('resendVerificationEmail');
    resendEmails.add(email);
    final error = resendError;
    if (error != null) {
      throw error;
    }
  }

  @override
  Future<void> sendPasswordReset(String email, {String? redirectTo}) async {
    calls.add('sendPasswordReset');
    resetEmails.add(email);
    final error = resetError;
    if (error != null) {
      throw error;
    }
  }

  @override
  Future<void> updatePassword(String newPassword) async {
    calls.add('updatePassword');
    updatedPasswords.add(newPassword);
    final error = updateError;
    if (error != null) {
      throw error;
    }
  }
}

AppLocalizations _l10n(WidgetTester tester) {
  return AppLocalizations.of(tester.element(find.byType(Scaffold).first))!;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Welcome screen', () {
    testWidgets('renders copy, host and navigates to auth routes', (
      tester,
    ) async {
      final harness = await AuthHarness.start();
      await harness.pumpApp(tester);
      final l10n = _l10n(tester);

      expect(harness.path, '/welcome');
      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(find.text(l10n.welcomeBrandKicker.toUpperCase()), findsOneWidget);
      expect(find.text(l10n.welcomeTagline), findsOneWidget);
      expect(find.text(l10n.welcomeBentoTitle), findsOneWidget);
      expect(find.text(l10n.welcomeBentoOfflineValue), findsOneWidget);
      expect(find.text(l10n.welcomeBentoExactSymbol), findsOneWidget);
      expect(
        find.text(l10n.welcomeServerEntry('api.example.com').toUpperCase()),
        findsOneWidget,
      );
      expect(find.byKey(const Key('welcome-sign-in')), findsOneWidget);
      expect(find.byKey(const Key('welcome-sign-up')), findsOneWidget);

      await tester.tap(find.byKey(const Key('welcome-sign-in')));
      await tester.pumpAndSettle();
      expect(harness.path, '/sign-in');
      expect(find.byType(SignInScreen), findsOneWidget);

      await tester.tap(find.byKey(const Key('auth-back')));
      await tester.pumpAndSettle();
      expect(harness.path, '/welcome');

      await tester.tap(find.byKey(const Key('welcome-sign-up')));
      await tester.pumpAndSettle();
      expect(harness.path, '/sign-up');
      expect(find.byType(SignUpScreen), findsOneWidget);
    });

    testWidgets('shows unreachable strip with retry and server action', (
      tester,
    ) async {
      final harness = await AuthHarness.start(queueConfig: false);
      harness.adapter.enqueueThrow(DioExceptionType.connectionError);
      await harness.pumpApp(tester);
      final l10n = _l10n(tester);

      expect(harness.path, '/welcome');
      expect(find.byKey(const Key('server-unreachable')), findsOneWidget);
      expect(find.text(l10n.serverUnreachable), findsOneWidget);
      expect(find.byKey(const Key('welcome-retry')), findsOneWidget);
      expect(find.byKey(const Key('welcome-error-server')), findsOneWidget);

      harness.adapter.enqueueJson(validConfigJson());
      await tester.tap(find.byKey(const Key('welcome-retry')));
      await tester.pumpAndSettle();
      expect(
        harness.container.read(bootControllerProvider),
        const BootState.readySignedOut(),
      );
      expect(find.byKey(const Key('server-unreachable')), findsNothing);
    });

    testWidgets('quiet server entry opens Server address pushed', (
      tester,
    ) async {
      final harness = await AuthHarness.start();
      await harness.pumpApp(tester);

      await tester.ensureVisible(find.byKey(const Key('welcome-server')));
      await tester.tap(find.byKey(const Key('welcome-server')));
      await tester.pumpAndSettle();
      expect(harness.path, '/server');
      expect(find.byType(ServerAddressScreen), findsOneWidget);
    });
  });

  group('Sign in screen', () {
    testWidgets('validates empty fields inline', (tester) async {
      final harness = await AuthHarness.start();
      await harness.pumpApp(tester, route: '/sign-in');
      final l10n = _l10n(tester);

      await tester.tap(find.byKey(const Key('sign-in-cta')));
      await tester.pumpAndSettle();

      expect(find.text(l10n.errorEnterEmail), findsOneWidget);
      expect(find.text(l10n.errorEnterPassword), findsOneWidget);
      expect(harness.gateway.calls, isNot(contains('signInWithPassword')));
    });

    testWidgets('validates email format', (tester) async {
      final harness = await AuthHarness.start();
      await harness.pumpApp(tester, route: '/sign-in');
      final l10n = _l10n(tester);

      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'not-an-email');
      await tester.enterText(fields.at(1), 'password-1');
      await tester.tap(find.byKey(const Key('sign-in-cta')));
      await tester.pumpAndSettle();

      expect(find.text(l10n.errorInvalidEmail), findsOneWidget);
      expect(harness.gateway.calls, isNot(contains('signInWithPassword')));
    });

    testWidgets('shows busy CTA while submitting then lands on Groups', (
      tester,
    ) async {
      final gateway = DelayedGateway();
      final harness = await AuthHarness.start(initialGateway: gateway);
      await harness.pumpApp(tester, route: '/sign-in');
      final l10n = _l10n(tester);

      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'alice@example.com');
      await tester.enterText(fields.at(1), 'password-1');
      await tester.tap(find.byKey(const Key('sign-in-cta')));
      await tester.pump();

      expect(find.text(l10n.signingIn.toUpperCase()), findsOneWidget);

      gateway.signInGate.complete();
      await tester.pumpAndSettle();

      expect(gateway.signInEmails, ['alice@example.com']);
      expect(harness.path, '/groups');
    });

    testWidgets('shows inline error for invalid credentials', (tester) async {
      const error = AuthGatewayException.fromCode(
        AuthErrorCode.invalidCredentials,
      );
      final harness = await AuthHarness.start(
        initialGateway: FakeAuthGateway(signInError: error),
      );
      await harness.pumpApp(tester, route: '/sign-in');
      final l10n = _l10n(tester);

      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'alice@example.com');
      await tester.enterText(fields.at(1), 'wrong-password');
      await tester.tap(find.byKey(const Key('sign-in-cta')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('auth-error-card')), findsOneWidget);
      expect(find.text(l10n.errorInvalidCredentials), findsOneWidget);
      expect(harness.path, '/sign-in');
    });

    testWidgets('shows inline error for network failure', (tester) async {
      const error = AuthGatewayException.fromCode(AuthErrorCode.network);
      final harness = await AuthHarness.start(
        initialGateway: FakeAuthGateway(signInError: error),
      );
      await harness.pumpApp(tester, route: '/sign-in');
      final l10n = _l10n(tester);

      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'alice@example.com');
      await tester.enterText(fields.at(1), 'password-1');
      await tester.tap(find.byKey(const Key('sign-in-cta')));
      await tester.pumpAndSettle();

      expect(find.text(l10n.errorNetwork), findsOneWidget);
    });

    testWidgets('Google and Apple keys call the gateway and sign in', (
      tester,
    ) async {
      final harness = await AuthHarness.start();
      await harness.pumpApp(tester, route: '/sign-in');

      await tester.tap(find.byKey(const Key('sign-in-google')));
      await tester.pumpAndSettle();
      expect(harness.gateway.calls, contains('signInWithGoogle'));
      expect(harness.path, '/groups');
    });

    testWidgets('forgot link opens Forgot password', (tester) async {
      final harness = await AuthHarness.start();
      await harness.pumpApp(tester, route: '/sign-in');

      await tester.tap(find.byKey(const Key('sign-in-forgot')));
      await tester.pumpAndSettle();
      expect(harness.path, '/forgot-password');
      expect(find.byType(ForgotPasswordScreen), findsOneWidget);
    });

    testWidgets('Apple key signs in', (tester) async {
      final harness = await AuthHarness.start();
      await harness.pumpApp(tester, route: '/sign-in');
      await tester.tap(find.byKey(const Key('sign-in-apple')));
      await tester.pumpAndSettle();
      expect(harness.gateway.calls, contains('signInWithApple'));
      expect(harness.path, '/groups');
    });
  });

  group('Sign up screen', () {
    testWidgets('validates empty fields and short password', (tester) async {
      final harness = await AuthHarness.start();
      await harness.pumpApp(tester, route: '/sign-up');
      final l10n = _l10n(tester);

      await tester.tap(find.byKey(const Key('sign-up-cta')));
      await tester.pumpAndSettle();

      expect(find.text(l10n.errorEnterName), findsOneWidget);
      expect(find.text(l10n.errorEnterEmail), findsOneWidget);
      expect(find.text(l10n.errorPasswordLength), findsOneWidget);
      expect(harness.gateway.calls, isNot(contains('signUp')));
      expect(find.text(l10n.signUpVerificationHint), findsOneWidget);
    });

    testWidgets('shows busy CTA while creating account', (tester) async {
      final gateway = DelayedGateway();
      final harness = await AuthHarness.start(initialGateway: gateway);
      await harness.pumpApp(tester, route: '/sign-up');
      final l10n = _l10n(tester);

      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'Alice');
      await tester.enterText(fields.at(1), 'alice@example.com');
      await tester.enterText(fields.at(2), 'password-1');
      await tester.tap(find.byKey(const Key('sign-up-cta')));
      await tester.pump();

      expect(find.text(l10n.creatingAccount.toUpperCase()), findsOneWidget);

      gateway.signUpGate.complete();
      await tester.pumpAndSettle();
      expect(harness.path, '/groups');
    });

    testWidgets('routes to Check email when confirmation is required', (
      tester,
    ) async {
      final harness = await AuthHarness.start(
        initialGateway: FakeAuthGateway(
          signUpResult: const SignUpResult(requiresEmailConfirmation: true),
        ),
      );
      await harness.pumpApp(tester, route: '/sign-up');
      final l10n = _l10n(tester);

      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'Alice');
      await tester.enterText(fields.at(1), 'alice@example.com');
      await tester.enterText(fields.at(2), 'password-1');
      await tester.tap(find.byKey(const Key('sign-up-cta')));
      await tester.pumpAndSettle();

      expect(harness.gateway.calls, contains('signUp'));
      expect(harness.gateway.signUpDisplayNames, ['Alice']);
      expect(harness.path, '/check-email');
      expect(harness.uri.queryParameters['email'], 'alice@example.com');
      expect(find.byType(CheckEmailScreen), findsOneWidget);
      expect(find.text(l10n.checkEmailTitle), findsOneWidget);
      expect(find.textContaining('alice@example.com'), findsOneWidget);
    });

    testWidgets('immediate sign-in enters Groups without confirmation', (
      tester,
    ) async {
      final harness = await AuthHarness.start();
      await harness.pumpApp(tester, route: '/sign-up');

      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'Alice');
      await tester.enterText(fields.at(1), 'alice@example.com');
      await tester.enterText(fields.at(2), 'password-1');
      await tester.tap(find.byKey(const Key('sign-up-cta')));
      await tester.pumpAndSettle();

      expect(harness.gateway.calls, contains('signUp'));
      expect(harness.path, '/groups');
    });

    testWidgets('shows duplicate email error inline', (tester) async {
      const error = AuthGatewayException.fromCode(AuthErrorCode.emailInUse);
      final harness = await AuthHarness.start(
        initialGateway: FakeAuthGateway(signUpError: error),
      );
      await harness.pumpApp(tester, route: '/sign-up');
      final l10n = _l10n(tester);

      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'Alice');
      await tester.enterText(fields.at(1), 'alice@example.com');
      await tester.enterText(fields.at(2), 'password-1');
      await tester.tap(find.byKey(const Key('sign-up-cta')));
      await tester.pumpAndSettle();

      expect(find.text(l10n.errorEmailInUse), findsOneWidget);
    });
  });

  group('Check email screen', () {
    testWidgets('resend calls gateway and enqueues a typed notice', (
      tester,
    ) async {
      final harness = await AuthHarness.start();
      await harness.pumpApp(
        tester,
        route: '/check-email?email=alice%40example.com',
      );

      expect(find.byType(CheckEmailScreen), findsOneWidget);
      await tester.tap(find.byKey(const Key('check-email-resend')));
      await tester.pumpAndSettle();

      expect(harness.gateway.resendEmails, ['alice@example.com']);
      final notice = harness.container.read(noticeControllerProvider).current;
      expect(notice, isA<ConfirmationEmailResentNotice>());
      expect(
        (notice! as ConfirmationEmailResentNotice).email,
        'alice@example.com',
      );
      expect(notice.toString(), isNot(contains('alice@example.com')));
    });

    testWidgets('shows resend busy and failure states', (tester) async {
      const l10nError = AuthGatewayException.fromCode(AuthErrorCode.network);
      final harness = await AuthHarness.start(
        initialGateway: ErrorGateway(resendError: l10nError),
      );
      await harness.pumpApp(
        tester,
        route: '/check-email?email=alice%40example.com',
      );
      final l10n = _l10n(tester);

      await tester.tap(find.byKey(const Key('check-email-resend')));
      await tester.pumpAndSettle();
      expect(find.text(l10n.resendFailedNotice), findsOneWidget);
    });
  });

  group('Forgot password screen', () {
    testWidgets('validates empty email', (tester) async {
      final harness = await AuthHarness.start();
      await harness.pumpApp(tester, route: '/forgot-password');
      final l10n = _l10n(tester);

      await tester.tap(find.byKey(const Key('forgot-submit')));
      await tester.pumpAndSettle();
      expect(find.text(l10n.errorEnterEmail), findsOneWidget);
      expect(harness.gateway.resetEmails, isEmpty);
    });

    testWidgets('shows busy, then neutral sent state for any email', (
      tester,
    ) async {
      final gateway = DelayedGateway();
      final harness = await AuthHarness.start(initialGateway: gateway);
      await harness.pumpApp(tester, route: '/forgot-password');
      final l10n = _l10n(tester);

      await tester.enterText(find.byType(TextField), 'nobody@example.com');
      await tester.tap(find.byKey(const Key('forgot-submit')));
      await tester.pump();
      expect(find.text(l10n.sendingResetLink.toUpperCase()), findsOneWidget);

      gateway.resetGate.complete();
      await tester.pumpAndSettle();
      expect(gateway.resetEmails, ['nobody@example.com']);
      expect(find.text(l10n.checkInboxTitle), findsOneWidget);
      expect(
        find.text(l10n.checkInboxBody('nobody@example.com')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('forgot-sent-back')));
      await tester.pumpAndSettle();
      expect(harness.path, '/sign-in');
    });

    testWidgets('shows network error inline', (tester) async {
      const error = AuthGatewayException.fromCode(AuthErrorCode.network);
      final harness = await AuthHarness.start(
        initialGateway: ErrorGateway(resetError: error),
      );
      await harness.pumpApp(tester, route: '/forgot-password');
      final l10n = _l10n(tester);

      await tester.enterText(find.byType(TextField), 'alice@example.com');
      await tester.tap(find.byKey(const Key('forgot-submit')));
      await tester.pumpAndSettle();
      expect(find.text(l10n.errorNetwork), findsOneWidget);
      expect(find.text(l10n.checkInboxTitle), findsNothing);
    });
  });

  group('Reset password screen', () {
    testWidgets('validates mismatch and short password', (tester) async {
      final harness = await AuthHarness.start();
      await harness.pumpApp(tester, route: '/reset-password');
      final l10n = _l10n(tester);

      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'password-1');
      await tester.enterText(fields.at(1), 'password-2');
      await tester.tap(find.byKey(const Key('reset-submit')));
      await tester.pumpAndSettle();
      expect(find.text(l10n.errorPasswordMismatch), findsOneWidget);
      expect(harness.gateway.updatedPasswords, isEmpty);

      await tester.enterText(fields.at(0), 'short');
      await tester.enterText(fields.at(1), 'short');
      await tester.tap(find.byKey(const Key('reset-submit')));
      await tester.pumpAndSettle();
      expect(find.text(l10n.errorPasswordLength), findsOneWidget);
    });

    testWidgets('shows busy, success and Sign in CTA', (tester) async {
      final gateway = DelayedGateway();
      final harness = await AuthHarness.start(initialGateway: gateway);
      await harness.pumpApp(tester, route: '/reset-password');
      final l10n = _l10n(tester);

      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'new-password');
      await tester.enterText(fields.at(1), 'new-password');
      await tester.tap(find.byKey(const Key('reset-submit')));
      await tester.pump();
      expect(find.text(l10n.updatingPassword.toUpperCase()), findsOneWidget);

      gateway.updateGate.complete();
      await tester.pumpAndSettle();
      expect(gateway.updatedPasswords, ['new-password']);
      expect(find.text(l10n.passwordUpdatedTitle), findsOneWidget);
      expect(find.text(l10n.passwordUpdatedBody), findsOneWidget);

      await tester.tap(find.byKey(const Key('reset-success-signin')));
      await tester.pumpAndSettle();
      expect(harness.path, '/sign-in');
    });

    testWidgets('shows inline expired link error card inside the form', (
      tester,
    ) async {
      final harness = await AuthHarness.start(
        initialGateway: ErrorGateway(
          updateError: const AuthGatewayException.fromCode(
            AuthErrorCode.unknown,
          ),
        ),
      );
      await harness.pumpApp(tester, route: '/reset-password');
      final l10n = _l10n(tester);

      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'new-password');
      await tester.enterText(fields.at(1), 'new-password');
      await tester.tap(find.byKey(const Key('reset-submit')));
      await tester.pumpAndSettle();

      expect(find.byType(TextField), findsNWidgets(2));
      expect(find.text(l10n.resetPasswordTitle), findsOneWidget);
      expect(find.byKey(const Key('auth-error-card')), findsOneWidget);
      expect(find.text(l10n.resetLinkExpired), findsOneWidget);
      expect(find.text(l10n.requestNewLink.toUpperCase()), findsOneWidget);
      expect(find.byIcon(LucideIcons.circleAlert), findsOneWidget);
      await tester.tap(find.byKey(const Key('reset-expired-action')));
      await tester.pumpAndSettle();
      expect(harness.path, '/forgot-password');
      expect(find.byType(ForgotPasswordScreen), findsOneWidget);
    });
  });

  group('Server address screen', () {
    testWidgets('signed-out invalid URL shows inline error', (tester) async {
      final harness = await AuthHarness.start();
      await harness.pumpApp(tester, route: '/server');
      final l10n = _l10n(tester);
      final requestsBefore = harness.adapter.requests.length;

      await tester.enterText(find.byType(TextField), 'http://example.com');
      await tester.tap(find.byKey(const Key('server-submit')));
      await tester.pumpAndSettle();

      expect(find.text(l10n.serverUrlInvalidError), findsOneWidget);
      expect(harness.adapter.requests, hasLength(requestsBefore));
      expect(harness.path, '/server');
    });

    testWidgets('signed-out config failure retries then saves and returns', (
      tester,
    ) async {
      final harness = await AuthHarness.start();
      await harness.pumpApp(tester);
      final l10n = _l10n(tester);
      final oldGateway = harness.gateway;

      await tester.ensureVisible(find.byKey(const Key('welcome-server')));
      await tester.tap(find.byKey(const Key('welcome-server')));
      await tester.pumpAndSettle();
      expect(harness.path, '/server');
      expect(find.byType(ServerAddressScreen), findsOneWidget);
      expect(find.text(l10n.useThisServer.toUpperCase()), findsOneWidget);
      expect(find.text(l10n.serverNote), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'https://new.example.com');
      harness.adapter.enqueueThrow(DioExceptionType.connectionError);
      await tester.tap(find.byKey(const Key('server-submit')));
      await tester.pumpAndSettle();

      expect(find.text(l10n.serverReachError), findsOneWidget);
      expect(find.byKey(const Key('server-retry')), findsOneWidget);
      expect(harness.path, '/server');

      harness.adapter.enqueueJson(
        validConfigJson(authUrl: 'https://auth.new.example.com'),
      );
      await tester.tap(find.byKey(const Key('server-retry')));
      await tester.pumpAndSettle();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pumpAndSettle();

      final notice = harness.container.read(noticeControllerProvider).current;
      expect(notice, isA<ServerSavedNotice>());
      expect(harness.path, '/welcome');
      expect(oldGateway.signOutCalls, 0);
      expect(
        await harness.db.localMetaDao.get(LocalMetaKeys.serverUrl),
        'https://new.example.com',
      );
      expect(
        harness.container.read(authControllerProvider.notifier).serverUrl(),
        'https://new.example.com',
      );
    });

    testWidgets(
      'signed-in variant shows warning and confirms wipe to Welcome',
      (tester) async {
        final oldGateway = FakeAuthGateway(restoredSession: _signedInSession);
        final harness = await AuthHarness.start(initialGateway: oldGateway);
        await tester.runAsync(() async {
          await harness.db.localMetaDao.set(
            LocalMetaKeys.installationId,
            'install-1',
          );
          await harness.db.localMetaDao.set(
            LocalMetaKeys.serverUrl,
            'https://api.example.com',
          );
          await harness.db.localMetaDao.set(LocalMetaKeys.userId, 'user-1');
          await harness.db.localMetaDao.set(LocalMetaKeys.cursor, '10');
          await harness.db.outboxDao.upsert(
            scopeKey: 'group:g1',
            entityType: 'group',
            entityId: 'g1',
            op: 'create',
          );
          await harness.db
              .into(harness.db.profiles)
              .insert(
                ProfilesCompanion.insert(
                  id: 'user-1',
                  email: 'alice@example.com',
                  displayName: 'Alice',
                  avatarColor: 1,
                  locale: 'en',
                  notificationPrefs: '{}',
                  serverVersion: 1,
                  updatedAt: DateTime.utc(2026, 6),
                ),
              );
        });
        await harness.pumpApp(tester, route: '/account/server');
        final l10n = _l10n(tester);

        expect(find.byType(ServerAddressScreen), findsOneWidget);
        expect(find.byKey(const Key('server-change-warning')), findsOneWidget);
        expect(
          find.text(l10n.beforeChangeServer.toUpperCase()),
          findsOneWidget,
        );
        expect(find.text(l10n.changeServerWarning), findsOneWidget);
        expect(find.text(l10n.changeServer.toUpperCase()), findsOneWidget);

        await tester.enterText(
          find.byType(TextField),
          'https://new.example.com',
        );
        harness.adapter.enqueueJson(
          validConfigJson(
            authUrl: _changeConfig.authUrl.toString(),
            publishableKey: _changeConfig.publishableKey,
          ),
        );
        await tester.tap(find.byKey(const Key('server-submit')));
        await tester.pumpAndSettle();

        expect(find.byType(ConfirmSheet), findsOneWidget);
        expect(find.text(l10n.confirmChangeServerTitle), findsOneWidget);
        expect(find.text(l10n.confirmChangeServerBody), findsNWidgets(2));
        expect(
          find.text(l10n.confirmChangeServerCta.toUpperCase()),
          findsWidgets,
        );

        await tester.tap(find.byKey(const Key('confirm-cta')));
        await tester.pumpAndSettle();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pumpAndSettle();

        expect(harness.path, '/welcome');
        expect(
          harness.container.read(bootControllerProvider),
          const BootState.readySignedOut(),
        );
        expect(
          harness.container.read(authControllerProvider),
          const AuthState.signedOut(),
        );
        expect(oldGateway.signOutCalls, 1);
        expect(await harness.db.select(harness.db.profiles).get(), isEmpty);
        expect(await harness.db.outboxDao.getAll(), isEmpty);
        expect(
          await harness.db.localMetaDao.get(LocalMetaKeys.serverUrl),
          'https://new.example.com',
        );
        expect(
          await harness.db.localMetaDao.get(LocalMetaKeys.installationId),
          'install-1',
        );
        expect(
          harness.container.read(noticeControllerProvider).current,
          const ServerChangedNotice(),
        );
      },
    );

    testWidgets('signed-in config failure stays signed in with retry', (
      tester,
    ) async {
      final oldGateway = FakeAuthGateway(restoredSession: _signedInSession);
      final harness = await AuthHarness.start(initialGateway: oldGateway);
      await harness.pumpApp(tester, route: '/account/server');
      final l10n = _l10n(tester);

      await tester.enterText(find.byType(TextField), 'https://new.example.com');
      harness.adapter.enqueueThrow(DioExceptionType.connectionError);
      await tester.tap(find.byKey(const Key('server-submit')));
      await tester.pumpAndSettle();

      expect(find.text(l10n.serverReachError), findsOneWidget);
      expect(find.byType(ConfirmSheet), findsNothing);
      expect(oldGateway.signOutCalls, 0);
      expect(
        harness.container.read(authControllerProvider),
        const AuthState.signedIn('user-1'),
      );
      expect(harness.path, '/account/server');
    });
  });

  group('ConfirmSheet', () {
    testWidgets('renders exact copy and fires actions for every kind', (
      tester,
    ) async {
      var confirmed = 0;
      var cancelled = 0;
      for (final kind in ConfirmKind.values) {
        await pumpTeilo(
          tester,
          ConfirmSheet(
            kind: kind,
            groupName: 'Lisbon Weekend',
            memberName: 'Bob',
            onConfirm: () => confirmed++,
            onCancel: () => cancelled++,
          ),
        );
        await tester.pumpAndSettle();
        final l10n = AppLocalizations.of(
          tester.element(find.byType(ConfirmSheet)),
        )!;
        final title = ConfirmSheet.titleFor(
          l10n,
          kind,
          groupName: 'Lisbon Weekend',
          memberName: 'Bob',
        );
        final body = ConfirmSheet.bodyFor(
          l10n,
          kind,
          groupName: 'Lisbon Weekend',
          memberName: 'Bob',
        );
        final cta = ConfirmSheet.ctaFor(l10n, kind);
        expect(find.text('PLEASE CONFIRM'), findsOneWidget, reason: '$kind');
        expect(find.text(title), findsOneWidget, reason: '$kind');
        expect(find.text(body), findsOneWidget, reason: '$kind');
        expect(find.text(cta.toUpperCase()), findsOneWidget, reason: '$kind');
        await tester.tap(find.byKey(const Key('confirm-cta')));
        await tester.pumpAndSettle();
      }
      expect(confirmed, ConfirmKind.values.length);
      expect(cancelled, 0);

      await pumpTeilo(
        tester,
        ConfirmSheet(
          kind: ConfirmKind.deleteExpense,
          onCancel: () => cancelled++,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm-cancel')));
      await tester.pumpAndSettle();
      expect(cancelled, 1);
    });

    testWidgets('exact ui-spec copy for destructive kinds', (tester) async {
      await pumpTeilo(
        tester,
        const ConfirmSheet(kind: ConfirmKind.deleteSettlement, onCancel: _noop),
      );
      await tester.pumpAndSettle();
      expect(find.text('Delete this payment?'), findsOneWidget);
      expect(
        find.text(
          'The payment disappears from lists and balances for everyone. '
          'Its history entry stays as deleted.',
        ),
        findsOneWidget,
      );
      expect(find.text('DELETE PAYMENT'), findsOneWidget);

      await pumpTeilo(
        tester,
        const ConfirmSheet(kind: ConfirmKind.deleteAccount, onCancel: _noop),
      );
      await tester.pumpAndSettle();
      expect(find.text('Delete your account?'), findsOneWidget);
      expect(
        find.text(
          'This is permanent. Your profile is anonymised to “Deleted user”, '
          'your email and devices are removed, and historical expenses stay '
          'correct for other members.',
        ),
        findsOneWidget,
      );
    });
  });

  group('AuthRepository', () {
    test(
      'delegates auth calls, resend, reset, update and sign out wipe',
      () async {
        final harness = await AuthHarness.start(boot: true);
        final repository = harness.container.read(authRepositoryProvider);
        final gateway = harness.gateway;

        await repository.signInWithPassword('alice@example.com', 'password-1');
        expect(gateway.signInEmails, ['alice@example.com']);

        final result = await repository.signUp(
          'bob@example.com',
          'password-2',
          'Bob',
        );
        expect(result.requiresEmailConfirmation, isFalse);
        expect(gateway.signUpDisplayNames, ['Bob']);
        expect(gateway.signUpRedirects, [AuthRedirects.authCallback]);

        await repository.signInWithGoogle();
        await repository.signInWithApple();
        expect(
          gateway.calls,
          containsAll(<String>['signInWithGoogle', 'signInWithApple']),
        );

        await repository.sendPasswordReset('bob@example.com');
        await repository.resendVerificationEmail('alice@example.com');
        await repository.updatePassword('new-password');
        expect(gateway.resetEmails, ['bob@example.com']);
        expect(gateway.resendEmails, ['alice@example.com']);
        expect(gateway.updatedPasswords, ['new-password']);
        expect(gateway.resetRedirects, [AuthRedirects.resetPassword]);
        expect(gateway.resendRedirects, [AuthRedirects.authCallback]);

        await harness.db.localMetaDao.set(LocalMetaKeys.installationId, 'i1');
        await harness.db.localMetaDao.set(
          LocalMetaKeys.serverUrl,
          'https://api.example.com',
        );
        await harness.db.outboxDao.upsert(
          scopeKey: 'group:g1',
          entityType: 'group',
          entityId: 'g1',
          op: 'create',
        );
        await repository.signOut();
        expect(gateway.signOutCalls, 1);
        expect(await harness.db.outboxDao.getAll(), isEmpty);
        expect(
          await harness.db.localMetaDao.get(LocalMetaKeys.serverUrl),
          'https://api.example.com',
        );
        expect(
          await harness.db.localMetaDao.get(LocalMetaKeys.installationId),
          'i1',
        );
      },
    );

    test('handles auth callback exchange applying signed-in session', () async {
      final gateway = FakeAuthGateway(
        exchangeResult: const AuthLinkSignedIn(session: _signedInSession),
      );
      final harness = await AuthHarness.start(
        initialGateway: gateway,
        boot: true,
      );
      final repository = harness.container.read(authRepositoryProvider);

      await repository.handleAuthCallback(
        Uri.parse('teilo://auth/callback?code=callback-code&token=secret'),
      );
      await pumpEventQueue();

      expect(gateway.exchangeCodes, ['callback-code']);
      expect(gateway.calls, contains('exchangeAuthCode'));
      expect(
        harness.container.read(authControllerProvider),
        const AuthState.signedIn('user-1'),
      );
      expect(
        harness.container.read(bootControllerProvider),
        isA<BootReadyAuthenticated>(),
      );
    });

    test(
      'handles recovery exchange and clears session after password update',
      () async {
        final gateway = FakeAuthGateway(
          exchangeResult: const AuthLinkPasswordRecovery(
            session: _signedInSession,
          ),
        );
        final harness = await AuthHarness.start(
          initialGateway: gateway,
          boot: true,
        );
        final repository = harness.container.read(authRepositoryProvider);

        await repository.handlePasswordRecovery(
          Uri.parse('teilo://reset-password?code=reset-code&token=secret'),
        );
        expect(gateway.exchangeCodes, ['reset-code']);
        expect(harness.container.read(passwordRecoveryProvider), isTrue);
        expect(
          harness.container.read(authControllerProvider),
          const AuthState.signedOut(),
        );

        await repository.updatePassword('new-password');
        expect(gateway.updatedPasswords, ['new-password']);
        expect(harness.container.read(passwordRecoveryProvider), isFalse);
        expect(gateway.clearRecoverySessionCalls, 1);
        expect(
          harness.container.read(authControllerProvider),
          const AuthState.signedOut(),
        );
      },
    );

    test('rejects callback error links without exchanging code', () async {
      final gateway = FakeAuthGateway();
      final harness = await AuthHarness.start(
        initialGateway: gateway,
        boot: true,
      );
      final repository = harness.container.read(authRepositoryProvider);

      await expectLater(
        repository.handleAuthCallback(
          Uri.parse(
            'teilo://auth/callback?error=access_denied&error_code=otp_expired',
          ),
        ),
        throwsA(isA<AuthGatewayException>()),
      );
      expect(gateway.exchangeCodes, isEmpty);
    });

    test(
      'changeServer failure leaves current server/session/data intact',
      () async {
        final oldGateway = FakeAuthGateway(restoredSession: _signedInSession);
        final harness = await AuthHarness.start(
          initialGateway: oldGateway,
          boot: true,
        );
        final repository = harness.container.read(authRepositoryProvider);
        await harness.db.localMetaDao.set(
          LocalMetaKeys.serverUrl,
          'https://api.example.com',
        );
        await harness.db.localMetaDao.set(LocalMetaKeys.installationId, 'i1');
        await harness.db.outboxDao.upsert(
          scopeKey: 'group:g1',
          entityType: 'group',
          entityId: 'g1',
          op: 'create',
        );
        harness.adapter.enqueueThrow(DioExceptionType.connectionError);

        await expectLater(
          repository.changeServer(Uri.parse('https://new.example.com')),
          throwsA(anything),
        );

        expect(oldGateway.signOutCalls, 0);
        expect(await harness.db.outboxDao.getAll(), hasLength(1));
        expect(
          await harness.db.localMetaDao.get(LocalMetaKeys.serverUrl),
          'https://api.example.com',
        );
        expect(
          harness.container.read(authControllerProvider),
          const AuthState.signedIn('user-1'),
        );
        expect(
          harness.container.read(noticeControllerProvider).current,
          isNull,
        );
      },
    );

    test('changeServer forces sign-out even for the same URL', () async {
      final oldGateway = FakeAuthGateway(restoredSession: _signedInSession);
      final harness = await AuthHarness.start(
        initialGateway: oldGateway,
        boot: true,
      );
      final repository = harness.container.read(authRepositoryProvider);
      await harness.db.localMetaDao.set(LocalMetaKeys.installationId, 'i1');
      harness.adapter.enqueueJson(validConfigJson());

      await repository.changeServer(Uri.parse(apiBaseUrl));

      expect(oldGateway.signOutCalls, 1);
      expect(
        harness.container.read(bootControllerProvider),
        const BootState.readySignedOut(),
      );
      expect(
        harness.container.read(noticeControllerProvider).current,
        const ServerChangedNotice(),
      );
      expect(
        await harness.db.localMetaDao.get(LocalMetaKeys.installationId),
        'i1',
      );
    });
  });

  group('ARB copy', () {
    test(
      'all auth and confirm keys exist with descriptions and exact copy',
      () {
        final raw = File('lib/l10n/app_en.arb').readAsStringSync();
        final doc = jsonDecode(raw) as Map<String, dynamic>;
        final keys = <String>[
          'welcomeBrandKicker',
          'welcomeBentoKicker',
          'welcomeBentoTitle',
          'welcomeBentoOfflineKicker',
          'welcomeBentoOfflineValue',
          'welcomeBentoOfflineCaption',
          'welcomeBentoExactKicker',
          'welcomeBentoExactSymbol',
          'welcomeBentoExactCaption',
          'welcomeServerEntry',
          'welcomeFooterOpenSource',
          'welcomeFooterNoTelemetry',
          'signInKicker',
          'forgotPasswordLink',
          'signingIn',
          'orContinueWith',
          'continueWithGoogle',
          'continueWithApple',
          'newToTeilo',
          'signInLegalNote',
          'signUpJoinKicker',
          'signUpKicker',
          'passwordHelper',
          'signUpVerificationHint',
          'creatingAccount',
          'alreadyHaveAccount',
          'checkEmailKicker',
          'checkEmailBody',
          'resendEmail',
          'useDifferentEmail',
          'checkEmailNote',
          'checkEmailLinkExpiredError',
          'confirmationResentNotice',
          'forgotPasswordKicker',
          'forgotPasswordLede',
          'sendResetLink',
          'backToSignIn',
          'checkInboxTitle',
          'checkInboxBody',
          'resetKicker',
          'newPasswordLabel',
          'confirmPasswordLabel',
          'updatePassword',
          'resetNote',
          'passwordUpdatedTitle',
          'passwordUpdatedBody',
          'resetLinkExpired',
          'requestNewLink',
          'serverKicker',
          'serverSubKicker',
          'serverLede',
          'serverUrlLabel',
          'beforeChangeServer',
          'changeServerWarning',
          'serverHint',
          'useThisServer',
          'changeServer',
          'serverNote',
          'serverReachError',
          'serverUrlInvalidError',
          'serverChangedNotice',
          'serverSavedNotice',
          'confirmKicker',
          'confirmLeaveTitle',
          'confirmLeaveBody',
          'confirmLeaveCta',
          'confirmDeleteGroupTitle',
          'confirmDeleteGroupBody',
          'confirmDeleteGroupCta',
          'confirmDeleteExpenseTitle',
          'confirmDeleteExpenseBody',
          'confirmDeleteExpenseCta',
          'confirmDeleteSettlementTitle',
          'confirmDeleteSettlementBody',
          'confirmDeleteSettlementCta',
          'confirmDeleteAccountTitle',
          'confirmDeleteAccountBody',
          'confirmDeleteAccountCta',
          'confirmRemoveMemberTitle',
          'confirmRemoveMemberBody',
          'confirmRemoveMemberCta',
          'confirmChangeServerTitle',
          'confirmChangeServerBody',
          'confirmChangeServerCta',
          'cancel',
        ];
        for (final key in keys) {
          expect(doc[key], isA<String>(), reason: key);
          expect((doc[key]! as String).isNotEmpty, isTrue, reason: key);
          final meta = doc['@$key'];
          expect(meta, isA<Map<String, dynamic>>(), reason: '@$key');
          expect(
            (meta! as Map<String, dynamic>)['description'],
            isA<String>(),
            reason: '@$key description',
          );
        }
        expect(doc['confirmKicker'], 'Please confirm');
        expect(doc['confirmDeleteSettlementTitle'], 'Delete this payment?');
        expect(doc['confirmDeleteSettlementCta'], 'Delete payment');
        expect(
          doc['confirmDeleteSettlementBody'],
          'The payment disappears from lists and balances for everyone. '
          'Its history entry stays as deleted.',
        );
      },
    );
  });

  group('Auth forward navigation and system back', () {
    Future<void> back(WidgetTester tester) async {
      final handled = await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(handled, isTrue);
    }

    testWidgets('Welcome → Sign in → system back returns to Welcome', (
      tester,
    ) async {
      final harness = await AuthHarness.start();
      await harness.pumpApp(tester);
      await tester.tap(find.byKey(const Key('welcome-sign-in')));
      await tester.pumpAndSettle();
      expect(find.byType(SignInScreen), findsOneWidget);

      await back(tester);
      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(harness.path, '/welcome');
    });

    testWidgets('Welcome → Sign up → system back returns to Welcome', (
      tester,
    ) async {
      final harness = await AuthHarness.start();
      await harness.pumpApp(tester);
      await tester.tap(find.byKey(const Key('welcome-sign-up')));
      await tester.pumpAndSettle();
      expect(find.byType(SignUpScreen), findsOneWidget);

      await back(tester);
      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(harness.path, '/welcome');
    });

    testWidgets('Welcome → Server → system back returns to Welcome', (
      tester,
    ) async {
      final harness = await AuthHarness.start();
      await harness.pumpApp(tester);
      await tester.ensureVisible(find.byKey(const Key('welcome-server')));
      await tester.tap(find.byKey(const Key('welcome-server')));
      await tester.pumpAndSettle();
      expect(find.byType(ServerAddressScreen), findsOneWidget);

      await back(tester);
      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(harness.path, '/welcome');
    });

    testWidgets('Sign in → Forgot password → system back returns to Sign in', (
      tester,
    ) async {
      final harness = await AuthHarness.start();
      await harness.pumpApp(tester, route: '/sign-in');
      await tester.tap(find.byKey(const Key('sign-in-forgot')));
      await tester.pumpAndSettle();
      expect(find.byType(ForgotPasswordScreen), findsOneWidget);

      await back(tester);
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(harness.path, '/sign-in');
    });

    testWidgets(
      'Sign in → Create an account → system back returns to Sign in',
      (tester) async {
        final harness = await AuthHarness.start();
        await harness.pumpApp(tester, route: '/sign-in');
        final l10n = _l10n(tester);
        await tester.ensureVisible(find.text(l10n.createAccount));
        await tester.tap(find.text(l10n.createAccount));
        await tester.pumpAndSettle();
        expect(find.byType(SignUpScreen), findsOneWidget);

        await back(tester);
        expect(find.byType(SignInScreen), findsOneWidget);
        expect(harness.path, '/sign-in');
      },
    );

    testWidgets('Sign in → Server → system back returns to Sign in', (
      tester,
    ) async {
      final harness = await AuthHarness.start();
      await harness.pumpApp(tester, route: '/sign-in');
      await tester.ensureVisible(find.byKey(const Key('sign-in-server')));
      await tester.tap(find.byKey(const Key('sign-in-server')));
      await tester.pumpAndSettle();
      expect(find.byType(ServerAddressScreen), findsOneWidget);

      await back(tester);
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(harness.path, '/sign-in');
    });

    testWidgets('Sign up → Check email → system back returns to Sign up', (
      tester,
    ) async {
      final harness = await AuthHarness.start(
        initialGateway: FakeAuthGateway(
          signUpResult: const SignUpResult(requiresEmailConfirmation: true),
        ),
      );
      await harness.pumpApp(tester, route: '/sign-up');
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'Alice');
      await tester.enterText(fields.at(1), 'alice@example.com');
      await tester.enterText(fields.at(2), 'password-1');
      await tester.tap(find.byKey(const Key('sign-up-cta')));
      await tester.pumpAndSettle();
      expect(find.byType(CheckEmailScreen), findsOneWidget);

      await back(tester);
      expect(find.byType(SignUpScreen), findsOneWidget);
      expect(harness.path, '/sign-up');
    });

    testWidgets(
      'Reset password Request a new link pushes Forgot and system back returns',
      (tester) async {
        final harness = await AuthHarness.start(
          initialGateway: ErrorGateway(
            updateError: const AuthGatewayException.fromCode(
              AuthErrorCode.unknown,
            ),
          ),
        );
        await harness.pumpApp(tester, route: '/reset-password');
        final fields = find.byType(TextField);
        await tester.enterText(fields.at(0), 'new-password');
        await tester.enterText(fields.at(1), 'new-password');
        await tester.tap(find.byKey(const Key('reset-submit')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('reset-expired-action')));
        await tester.pumpAndSettle();
        expect(find.byType(ForgotPasswordScreen), findsOneWidget);

        await back(tester);
        expect(find.byType(ResetPasswordScreen), findsOneWidget);
      },
    );
  });

  group('Goldens', () {
    for (final entry in <String, Widget Function()>{
      'auth_welcome': () => const ProviderScope(child: WelcomeScreen()),
      'auth_sign_in': () => const ProviderScope(child: SignInScreen()),
      'auth_sign_up': () => const ProviderScope(child: SignUpScreen()),
      'auth_check_email': () => const ProviderScope(
        child: CheckEmailScreen(email: 'alice@example.com'),
      ),
      'auth_forgot_password': () =>
          const ProviderScope(child: ForgotPasswordScreen()),
      'auth_reset_password': () =>
          const ProviderScope(child: ResetPasswordScreen()),
      'auth_server': () => const ProviderScope(child: ServerAddressScreen()),
      'auth_server_signed_in': () =>
          const ProviderScope(child: ServerAddressScreen(signedIn: true)),
      'auth_confirm_leave': () => const ProviderScope(
        child: Scaffold(
          backgroundColor: TeiloColors.graphite,
          body: ConfirmSheet(
            kind: ConfirmKind.leaveGroup,
            groupName: 'Lisbon Weekend',
            onCancel: _noop,
          ),
        ),
      ),
    }.entries) {
      goldenTest(
        entry.key,
        (context) => entry.value(),
        platforms: const <TargetPlatform>[
          TargetPlatform.iOS,
          TargetPlatform.android,
        ],
        phases: const <double>[1],
        phaseDuration: const Duration(milliseconds: 800),
      );
      goldenTest(
        '${entry.key}_reduced',
        (context) => entry.value(),
        platforms: const <TargetPlatform>[
          TargetPlatform.iOS,
          TargetPlatform.android,
        ],
        reducedMotion: true,
        phases: const <double>[0],
      );
    }

    goldenTest(
      'auth_confirm_leave_scale200',
      (context) => const ProviderScope(
        child: Scaffold(
          backgroundColor: TeiloColors.graphite,
          body: ConfirmSheet(
            kind: ConfirmKind.leaveGroup,
            groupName: 'Lisbon Weekend',
            onCancel: _noop,
          ),
        ),
      ),
      platforms: const <TargetPlatform>[
        TargetPlatform.iOS,
        TargetPlatform.android,
      ],
      textScale: 2,
      reducedMotion: true,
      phases: const <double>[0],
    );
  });
}

void _noop() {}
