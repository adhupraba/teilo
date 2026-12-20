import 'package:flutter_test/flutter_test.dart';
import 'package:teilo/core/auth/auth_gateway.dart';
import 'package:teilo/core/config/cached_config.dart';

import '../../support/fake_auth_gateway.dart';

void main() {
  group('FakeAuthGateway', () {
    test('sign-in records the call and emits a session', () async {
      final gateway = FakeAuthGateway();
      final events = <AuthSession?>[];
      gateway.authStateChanges().listen(events.add);

      await gateway.signInWithPassword('alice@example.com', 'password-1');

      expect(
        gateway.calls,
        containsAllInOrder(<String>['authStateChanges', 'signInWithPassword']),
      );
      expect(gateway.signInEmails, ['alice@example.com']);
      expect(events, hasLength(1));
      expect(events.single!.userId, 'user-1');
      expect(events.single!.email, 'alice@example.com');
      expect(events.single!.accessToken, isNotEmpty);
      await gateway.dispose();
    });

    test('uses a scripted session for password sign-in', () async {
      const session = AuthSession(
        userId: 'user-9',
        accessToken: 'access-token-9',
        refreshToken: 'refresh-token-9',
        email: 'demo@example.com',
      );
      final gateway = FakeAuthGateway(signInSession: session);
      final events = <AuthSession?>[];
      gateway.authStateChanges().listen(events.add);

      await gateway.signInWithPassword(
        'demo@example.com',
        'synthetic-password',
      );
      await pumpEventQueue();

      expect(events.single, session);
      expect(gateway.restoredSession, same(session));
      expect(gateway.currentSession, same(session));
      await gateway.dispose();
    });

    test('sign-up reports email confirmation vs immediate session', () async {
      final confirmationGateway = FakeAuthGateway(
        signUpResult: const SignUpResult(requiresEmailConfirmation: true),
      );
      final events = <AuthSession?>[];
      confirmationGateway.authStateChanges().listen(events.add);

      final result = await confirmationGateway.signUp(
        'alice@example.com',
        'password-1',
        'Alice',
      );

      expect(result.requiresEmailConfirmation, isTrue);
      expect(confirmationGateway.signUpDisplayNames, ['Alice']);
      expect(confirmationGateway.calls, contains('signUp'));
      expect(events, isEmpty);

      final immediateGateway = FakeAuthGateway();
      immediateGateway.authStateChanges().listen(events.add);

      final immediate = await immediateGateway.signUp(
        'bob@example.com',
        'password-2',
        'Bob',
      );

      expect(immediate.requiresEmailConfirmation, isFalse);
      await pumpEventQueue();
      expect(events, hasLength(1));
      expect(events.single!.email, 'bob@example.com');
      await confirmationGateway.dispose();
      await immediateGateway.dispose();
    });

    test('resend, reset and password update record calls', () async {
      final gateway = FakeAuthGateway();

      await gateway.resendVerificationEmail('alice@example.com');
      await gateway.sendPasswordReset('bob@example.com');
      await gateway.updatePassword('new-password');

      expect(gateway.resendEmails, ['alice@example.com']);
      expect(gateway.resetEmails, ['bob@example.com']);
      expect(gateway.updatedPasswords, ['new-password']);
      expect(gateway.calls, <String>[
        'resendVerificationEmail',
        'sendPasswordReset',
        'updatePassword',
      ]);
      await gateway.dispose();
    });

    test('social sign-in calls are tracked and emit sessions', () async {
      final gateway = FakeAuthGateway();
      final events = <AuthSession?>[];
      gateway.authStateChanges().listen(events.add);

      await gateway.signInWithGoogle();
      await gateway.signInWithApple();

      expect(
        gateway.calls,
        containsAllInOrder(<String>[
          'authStateChanges',
          'signInWithGoogle',
          'signInWithApple',
        ]),
      );
      await pumpEventQueue();
      expect(events.map((session) => session?.userId), [
        'google-user',
        'apple-user',
      ]);
      await gateway.dispose();
    });

    test('records redirectTo targets and exchanges auth link codes', () async {
      const session = AuthSession(
        userId: 'user-1',
        accessToken: 'access-token-1',
        refreshToken: 'refresh-token-1',
        email: 'alice@example.com',
      );
      final gateway = FakeAuthGateway(
        exchangeResult: const AuthLinkSignedIn(session: session),
      );
      await gateway.signUp(
        'alice@example.com',
        'password-1',
        'Alice',
        redirectTo: AuthRedirects.authCallback,
      );
      await gateway.resendVerificationEmail(
        'alice@example.com',
        redirectTo: AuthRedirects.authCallback,
      );
      await gateway.sendPasswordReset(
        'alice@example.com',
        redirectTo: AuthRedirects.resetPassword,
      );

      expect(gateway.signUpRedirects, [AuthRedirects.authCallback]);
      expect(gateway.resendRedirects, [AuthRedirects.authCallback]);
      expect(gateway.resetRedirects, [AuthRedirects.resetPassword]);

      final exchanged = await gateway.exchangeAuthCode('callback-code');
      expect(exchanged, const AuthLinkSignedIn(session: session));
      expect(gateway.exchangeCodes, ['callback-code']);
      expect(gateway.calls, contains('exchangeAuthCode'));

      const recovery = AuthLinkPasswordRecovery(session: session);
      final recoveryGateway = FakeAuthGateway(exchangeResult: recovery);
      expect(await recoveryGateway.exchangeAuthCode('reset-code'), recovery);

      const error = AuthGatewayException.fromCode(AuthErrorCode.unknown);
      final failing = FakeAuthGateway(exchangeError: error);
      await expectLater(
        failing.exchangeAuthCode('bad-code'),
        throwsA(same(error)),
      );
      await gateway.dispose();
      await recoveryGateway.dispose();
      await failing.dispose();
    });

    test('sign-out clears session, emits null and tracks dispose', () async {
      final gateway = FakeAuthGateway()
        ..emitAuthState(const AuthSession(userId: 'u1', accessToken: 'token'));
      final events = <AuthSession?>[];
      gateway.authStateChanges().listen(events.add);

      await gateway.signOut();

      expect(gateway.signOutCalls, 1);
      expect(gateway.calls, contains('signOut'));
      expect(gateway.currentSession, isNull);
      await pumpEventQueue();
      expect(events, <AuthSession?>[null]);

      await gateway.dispose();
      expect(gateway.disposeCalls, 1);
      expect(gateway.isDisposed, isTrue);
      await gateway.dispose();
      expect(gateway.disposeCalls, 2);
    });

    test('refresh returns scripted session or null', () async {
      final gateway = FakeAuthGateway(
        refreshedSession: const AuthSession(
          userId: 'u1',
          accessToken: 'new-token',
        ),
      );
      final events = <AuthSession?>[];
      gateway.authStateChanges().listen(events.add);

      expect((await gateway.refreshSession())!.accessToken, 'new-token');
      expect((await gateway.refreshSession())!.accessToken, 'new-token');
      expect(
        gateway.calls.where((call) => call == 'refreshSession'),
        hasLength(2),
      );
      await pumpEventQueue();
      expect(events, hasLength(2));

      final failing = FakeAuthGateway();
      expect(await failing.refreshSession(), isNull);
      await gateway.dispose();
      await failing.dispose();
    });

    test('supports scripted errors on every failing operation', () async {
      const error = AuthGatewayException.fromCode(AuthErrorCode.cancelled);
      final gateway = FakeAuthGateway(
        signInError: error,
        signUpError: error,
        refreshError: error,
        socialSignInError: error,
      );

      await expectLater(
        gateway.signInWithPassword('alice@example.com', 'pw'),
        throwsA(same(error)),
      );
      await expectLater(
        gateway.signUp('alice@example.com', 'pw', 'Alice'),
        throwsA(same(error)),
      );
      await expectLater(gateway.refreshSession(), throwsA(same(error)));
      await expectLater(gateway.signInWithGoogle(), throwsA(same(error)));
      await expectLater(gateway.signInWithApple(), throwsA(same(error)));
      await gateway.dispose();
    });
  });

  group('FakeAuthGatewayFactory', () {
    test(
      'creates a fresh gateway per config and disposes the old one',
      () async {
        final factory = FakeAuthGatewayFactory();
        final configA = ServerConfig(
          apiVersion: 'v1',
          authUrl: Uri.parse('https://auth-a.example.com'),
          publishableKey: 'key-a',
          limits: _limits,
        );
        final configB = ServerConfig(
          apiVersion: 'v1',
          authUrl: Uri.parse('https://auth-b.example.com'),
          publishableKey: 'key-b',
          limits: _limits,
        );

        final first = await factory.create(configA) as FakeAuthGateway;
        final second = await factory.create(configB) as FakeAuthGateway;

        expect(first, isNot(same(second)));
        expect(first.isDisposed, isTrue);
        expect(second.isDisposed, isFalse);
        expect(factory.createdConfigs, [configA, configB]);
        expect(factory.active, same(second));
        await second.dispose();
      },
    );
  });
}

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
