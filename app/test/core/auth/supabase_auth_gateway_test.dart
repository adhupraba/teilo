import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:teilo/core/auth/auth_gateway.dart';
import 'package:teilo/core/auth/secure_session_store.dart';
import 'package:teilo/core/auth/supabase_auth_gateway.dart';
import 'package:teilo/core/config/cached_config.dart';

import '../../support/fake_secure_storage.dart';

class _MockSupabaseClient extends Mock implements SupabaseClient;

class _MockGoTrueClient extends Mock implements GoTrueClient;

class _MockSocialSignIn extends Mock implements SocialSignIn;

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

ServerConfig _config({
  String authUrl = 'https://auth.example.com',
  String publishableKey = 'sb_publishable_placeholder',
}) {
  return ServerConfig(
    apiVersion: 'v1',
    authUrl: Uri.parse(authUrl),
    publishableKey: publishableKey,
    limits: _limits,
  );
}

User _user({String id = 'user-1', String email = 'alice@example.com'}) {
  return User(
    id: id,
    appMetadata: const <String, dynamic>{},
    userMetadata: const <String, dynamic>{'display_name': 'Alice'},
    aud: 'authenticated',
    email: email,
    createdAt: '2026-01-01T00:00:00.000Z',
  );
}

Session _session({
  String accessToken = 'access-token-secret',
  String? refreshToken = 'refresh-token-secret',
  String? email = 'alice@example.com',
}) {
  return Session(
    accessToken: accessToken,
    refreshToken: refreshToken,
    tokenType: 'bearer',
    user: _user(email: email ?? 'alice@example.com'),
  );
}

typedef _Harness = ({
  SupabaseAuthGateway gateway,
  _MockSupabaseClient client,
  _MockGoTrueClient auth,
  StreamController<AuthState> authStates,
  SecureSessionStore store,
  _MockSocialSignIn social,
  List<String> logs,
});

_Harness _buildHarness({
  String? persistedSession,
  Session? currentSession,
  SecureSessionStore? storeOverride,
}) {
  final storage = InMemorySecureStorage();
  if (persistedSession != null) {
    storage.data[SecureSessionStore.defaultKey] = persistedSession;
  }
  final store = storeOverride ?? SecureSessionStore(storage: storage);
  final client = _MockSupabaseClient();
  final auth = _MockGoTrueClient();
  final authStates = StreamController<AuthState>.broadcast();
  final social = _MockSocialSignIn();
  final logs = <String>[];

  when(() => client.auth).thenReturn(auth);
  when(client.dispose).thenAnswer((_) async {});
  when(() => auth.onAuthStateChange).thenAnswer((_) => authStates.stream);
  when(() => auth.currentSession).thenReturn(currentSession);

  final gateway = SupabaseAuthGateway(
    config: _config(),
    sessionStore: store,
    client: client,
    socialSignIn: social,
    logSink: logs.add,
  );

  return (
    gateway: gateway,
    client: client,
    auth: auth,
    authStates: authStates,
    store: store,
    social: social,
    logs: logs,
  );
}

void main() {
  setUpAll(() {
    registerFallbackValue(OtpType.signup);
    registerFallbackValue(OAuthProvider.google);
    registerFallbackValue(UserAttributes(password: 'fallback'));
  });

  group('SupabaseAuthGateway', () {
    test(
      'restores a persisted secure session and clears invalid storage',
      () async {
        final session = _session();
        final persisted = jsonEncode(session.toJson());
        final harness = _buildHarness(
          persistedSession: persisted,
          currentSession: session,
        );
        when(() => harness.auth.setInitialSession(persisted))
            .thenAnswer((_) async {});

        final restored = await harness.gateway.restoreSession();

        expect(restored, isNotNull);
        expect(restored!.userId, 'user-1');
        expect(restored.accessToken, 'access-token-secret');
        expect(restored.refreshToken, 'refresh-token-secret');
        expect(restored.email, 'alice@example.com');
        verify(() => harness.auth.setInitialSession(persisted)).called(1);

        final empty = _buildHarness();
        expect(await empty.gateway.restoreSession(), isNull);
        verifyNever(() => empty.auth.setInitialSession(any()));

        final invalid = _buildHarness(persistedSession: 'not-json');
        when(() => invalid.auth.setInitialSession('not-json'))
            .thenAnswer((_) async => throw const AuthException('bad session'));
        expect(await invalid.gateway.restoreSession(), isNull);
        expect(await invalid.store.accessToken(), isNull);
        expect(invalid.logs.join('\n'), isNot(contains('not-json')));

        await harness.gateway.dispose();
        await empty.gateway.dispose();
        await invalid.gateway.dispose();
      },
    );

    test(
      'authStateChanges maps events, persists sessions and clears on sign out',
      () async {
        final harness = _buildHarness();
        final events = <AuthSession?>[];
        harness.gateway.authStateChanges().listen(events.add);
        final session = _session();

        harness.authStates.add(AuthState(AuthChangeEvent.signedIn, session));
        await pumpEventQueue();

        expect(events, hasLength(1));
        expect(events.single!.userId, 'user-1');
        expect(events.single!.accessToken, 'access-token-secret');
        expect(
          jsonDecode((await harness.store.accessToken())!),
          session.toJson(),
        );

        harness.authStates.add(
          const AuthState(AuthChangeEvent.signedOut, null),
        );
        await pumpEventQueue();

        expect(events, hasLength(2));
        expect(events.last, isNull);
        expect(await harness.store.accessToken(), isNull);

        await harness.gateway.dispose();
      },
    );

    test('refreshSession returns mapped session and persists it', () async {
      final original = _session();
      final harness = _buildHarness(currentSession: original);
      final refreshed = _session(
        accessToken: 'new-access-token',
        refreshToken: 'new-refresh-token',
      );
      when(harness.auth.refreshSession).thenAnswer(
        (_) async => AuthResponse(session: refreshed, user: refreshed.user),
      );

      final result = await harness.gateway.refreshSession();

      expect(result!.accessToken, 'new-access-token');
      expect(result.refreshToken, 'new-refresh-token');
      expect(
        jsonDecode((await harness.store.accessToken())!),
        refreshed.toJson(),
      );

      when(
        harness.auth.refreshSession,
      ).thenThrow(const AuthException('refresh failed for alice@example.com'));
      expect(await harness.gateway.refreshSession(), isNull);
      expect(harness.logs.join('\n'), isNot(contains('alice@example.com')));

      await harness.gateway.dispose();
    });

    test('signInWithPassword maps Supabase auth errors without PII', () async {
      final harness = _buildHarness();
      final session = _session();
      when(
        () => harness.auth.signInWithPassword(
          email: 'alice@example.com',
          password: 'password-1',
        ),
      ).thenAnswer((_) async => AuthResponse(session: session));

      await harness.gateway.signInWithPassword(
        'alice@example.com',
        'password-1',
      );
      verify(
        () => harness.auth.signInWithPassword(
          email: 'alice@example.com',
          password: 'password-1',
        ),
      ).called(1);

      when(
        () => harness.auth.signInWithPassword(
          email: 'alice@example.com',
          password: 'wrong',
        ),
      ).thenThrow(
        const AuthException(
          'Invalid credentials for alice@example.com token-123',
          code: 'invalid_credentials',
        ),
      );
      try {
        await harness.gateway.signInWithPassword('alice@example.com', 'wrong');
        fail('expected AuthGatewayException');
      } on AuthGatewayException catch (error) {
        expect(error.code, AuthErrorCode.invalidCredentials);
        expect(error.messageKey, 'auth.invalidCredentials');
        expect(error.toString(), isNot(contains('alice@example.com')));
        expect(error.toString(), isNot(contains('token-123')));
      }
      expect(harness.logs.join('\n'), isNot(contains('alice@example.com')));
      expect(harness.logs.join('\n'), isNot(contains('token-123')));

      await harness.gateway.dispose();
    });

    test(
      'signUp reports confirmation requirement and sends display name',
      () async {
        final harness = _buildHarness();
        when(
          () => harness.auth.signUp(
            email: 'alice@example.com',
            password: 'password-1',
            data: <String, dynamic>{'display_name': 'Alice'},
          ),
        ).thenAnswer((_) async => AuthResponse());

        final confirmation = await harness.gateway.signUp(
          'alice@example.com',
          'password-1',
          'Alice',
        );
        expect(confirmation.requiresEmailConfirmation, isTrue);

        final session = _session();
        when(
          () => harness.auth.signUp(
            email: 'bob@example.com',
            password: 'password-2',
            data: <String, dynamic>{'display_name': 'Bob'},
          ),
        ).thenAnswer((_) async => AuthResponse(session: session));

        final immediate = await harness.gateway.signUp(
          'bob@example.com',
          'password-2',
          'Bob',
        );
        expect(immediate.requiresEmailConfirmation, isFalse);

        await harness.gateway.dispose();
      },
    );

    test('email and password management delegate to GoTrue', () async {
      final harness = _buildHarness();
      when(
        () => harness.auth.resend(
          email: 'alice@example.com',
          type: OtpType.signup,
        ),
      ).thenAnswer((_) async => ResendResponse());
      when(() => harness.auth.resetPasswordForEmail('alice@example.com'))
          .thenAnswer((_) async {});
      when(() => harness.auth.updateUser(any())).thenAnswer(
        (_) async => UserResponse.fromJson(<String, dynamic>{
          'id': 'user-1',
          'app_metadata': <String, dynamic>{},
          'user_metadata': <String, dynamic>{},
          'aud': 'authenticated',
          'created_at': '2026-01-01T00:00:00.000Z',
        }),
      );

      await harness.gateway.resendVerificationEmail('alice@example.com');
      await harness.gateway.sendPasswordReset('alice@example.com');
      await harness.gateway.updatePassword('new-password-1');

      verify(
        () => harness.auth.resend(
          email: 'alice@example.com',
          type: OtpType.signup,
        ),
      ).called(1);
      verify(() => harness.auth.resetPasswordForEmail('alice@example.com'))
          .called(1);
      final attributes =
          verify(() => harness.auth.updateUser(captureAny())).captured.single
              as UserAttributes;
      expect(attributes.password, 'new-password-1');

      await harness.gateway.dispose();
    });

    test(
      'forwards redirectTo targets and exchanges confirmation/recovery codes',
      () async {
        final harness = _buildHarness();
        when(
          () => harness.auth.signUp(
            email: 'alice@example.com',
            password: 'password-1',
            data: <String, dynamic>{'display_name': 'Alice'},
            emailRedirectTo: AuthRedirects.authCallback,
          ),
        ).thenAnswer((_) async => AuthResponse());
        when(
          () => harness.auth.resend(
            email: 'alice@example.com',
            type: OtpType.signup,
            emailRedirectTo: AuthRedirects.authCallback,
          ),
        ).thenAnswer((_) async => ResendResponse());
        when(
          () => harness.auth.resetPasswordForEmail(
            'alice@example.com',
            redirectTo: AuthRedirects.resetPassword,
          ),
        ).thenAnswer((_) async {});

        await harness.gateway.signUp(
          'alice@example.com',
          'password-1',
          'Alice',
          redirectTo: AuthRedirects.authCallback,
        );
        await harness.gateway.resendVerificationEmail(
          'alice@example.com',
          redirectTo: AuthRedirects.authCallback,
        );
        await harness.gateway.sendPasswordReset(
          'alice@example.com',
          redirectTo: AuthRedirects.resetPassword,
        );

        verify(
          () => harness.auth.signUp(
            email: 'alice@example.com',
            password: 'password-1',
            data: <String, dynamic>{'display_name': 'Alice'},
            emailRedirectTo: AuthRedirects.authCallback,
          ),
        ).called(1);
        verify(
          () => harness.auth.resend(
            email: 'alice@example.com',
            type: OtpType.signup,
            emailRedirectTo: AuthRedirects.authCallback,
          ),
        ).called(1);
        verify(
          () => harness.auth.resetPasswordForEmail(
            'alice@example.com',
            redirectTo: AuthRedirects.resetPassword,
          ),
        ).called(1);

        final session = _session();
        when(() => harness.auth.exchangeCodeForSession('callback-secret-code'))
            .thenAnswer(
              (_) async =>
                  AuthSessionUrlResponse(session: session, redirectType: null),
            );
        final confirmed = await harness.gateway.exchangeAuthCode(
          'callback-secret-code',
        );
        expect(confirmed, isA<AuthLinkSignedIn>());
        expect((confirmed as AuthLinkSignedIn).session.userId, 'user-1');
        expect(
          jsonDecode((await harness.store.accessToken())!),
          session.toJson(),
        );
        expect(
          harness.logs.join('\n'),
          isNot(contains('callback-secret-code')),
        );
        await harness.gateway.dispose();

        final recoveryHarness = _buildHarness();
        when(
          () =>
              recoveryHarness.auth.exchangeCodeForSession('reset-secret-code'),
        ).thenAnswer(
          (_) async => AuthSessionUrlResponse(
            session: session,
            redirectType: AuthChangeEvent.passwordRecovery.name,
          ),
        );
        final recovery = await recoveryHarness.gateway.exchangeAuthCode(
          'reset-secret-code',
        );
        expect(recovery, isA<AuthLinkPasswordRecovery>());
        expect((recovery as AuthLinkPasswordRecovery).session.userId, 'user-1');
        expect(await recoveryHarness.store.accessToken(), isNull);
        expect(
          recoveryHarness.logs.join('\n'),
          isNot(contains('reset-secret-code')),
        );

        when(
          () => recoveryHarness.auth.exchangeCodeForSession(
            'expired-secret-code',
          ),
        ).thenThrow(
          const AuthException(
            'expired code expired-secret-code token-secret',
            code: 'flow_state_not_found',
          ),
        );
        try {
          await recoveryHarness.gateway.exchangeAuthCode('expired-secret-code');
          fail('expected AuthGatewayException');
        } on AuthGatewayException catch (error) {
          expect(error.code, AuthErrorCode.unknown);
          expect(error.toString(), isNot(contains('expired-secret-code')));
          expect(error.toString(), isNot(contains('token-secret')));
        }
        expect(
          recoveryHarness.logs.join('\n'),
          isNot(contains('expired-secret-code')),
        );
        expect(
          recoveryHarness.logs.join('\n'),
          isNot(contains('token-secret')),
        );
        await recoveryHarness.gateway.dispose();
      },
    );

    test(
      'Google and Apple social sign-in use injected adapters and ID tokens',
      () async {
        final harness = _buildHarness();
        when(harness.social.googleIdToken)
            .thenAnswer((_) async => 'google-id-token');
        when(
          () => harness.auth.signInWithIdToken(
            provider: OAuthProvider.google,
            idToken: 'google-id-token',
          ),
        ).thenAnswer((_) async => AuthResponse(session: _session()));

        await harness.gateway.signInWithGoogle();
        verify(
          () => harness.auth.signInWithIdToken(
            provider: OAuthProvider.google,
            idToken: 'google-id-token',
          ),
        ).called(1);

        when(harness.social.appleIdToken).thenAnswer(
          (_) async => const AppleIdToken(
            idToken: 'apple-id-token',
            nonce: 'apple-nonce',
          ),
        );
        when(
          () => harness.auth.signInWithIdToken(
            provider: OAuthProvider.apple,
            idToken: 'apple-id-token',
            nonce: 'apple-nonce',
          ),
        ).thenAnswer((_) async => AuthResponse(session: _session()));

        await harness.gateway.signInWithApple();
        verify(
          () => harness.auth.signInWithIdToken(
            provider: OAuthProvider.apple,
            idToken: 'apple-id-token',
            nonce: 'apple-nonce',
          ),
        ).called(1);

        await harness.gateway.dispose();
      },
    );

    test('cancelled social sign-in throws a safe cancelled error', () async {
      final harness = _buildHarness();
      when(harness.social.googleIdToken).thenAnswer((_) async => null);
      when(harness.social.appleIdToken).thenAnswer((_) async => null);

      await expectLater(
        harness.gateway.signInWithGoogle(),
        throwsA(
          isA<AuthGatewayException>().having(
            (error) => error.code,
            'code',
            AuthErrorCode.cancelled,
          ),
        ),
      );
      await expectLater(
        harness.gateway.signInWithApple(),
        throwsA(
          isA<AuthGatewayException>().having(
            (error) => error.code,
            'code',
            AuthErrorCode.cancelled,
          ),
        ),
      );
      verifyNever(
        () => harness.auth.signInWithIdToken(
          provider: any(named: 'provider'),
          idToken: any(named: 'idToken'),
          nonce: any(named: 'nonce'),
        ),
      );

      await harness.gateway.dispose();
    });

    test(
      'signOut clears secure storage even when the server call fails',
      () async {
        final harness = _buildHarness();
        await harness.store.persistSession('stored-session');
        when(harness.auth.signOut)
            .thenThrow(const AuthException('network down'));

        await harness.gateway.signOut();

        expect(await harness.store.accessToken(), isNull);
        verify(harness.auth.signOut).called(1);
        expect(harness.logs.join('\n'), isNot(contains('network down')));

        await harness.gateway.dispose();
      },
    );

    test('signOut waits for queued persistence and clears storage', () async {
      final writeStarted = Completer<void>();
      final releaseWrite = Completer<void>();
      var blocked = false;
      final storage = InMemorySecureStorage(null, (key, value) async {
        if (!blocked && value != null) {
          blocked = true;
          writeStarted.complete();
          await releaseWrite.future;
        }
      });
      final store = SecureSessionStore(storage: storage);
      final harness = _buildHarness(storeOverride: store);
      when(harness.auth.signOut).thenAnswer((_) async {});

      harness.authStates.add(AuthState(AuthChangeEvent.signedIn, _session()));
      await writeStarted.future;
      final signOutFuture = harness.gateway.signOut();
      var signedOut = false;
      unawaited(signOutFuture.whenComplete(() => signedOut = true));
      await pumpEventQueue();
      expect(signedOut, isFalse);

      releaseWrite.complete();
      await signOutFuture;

      expect(await store.accessToken(), isNull);
      verify(harness.auth.signOut).called(1);
      await harness.gateway.dispose();
    });

    test(
      'clearLocalSession clears GoTrue session, storage and stale events',
      () async {
        final harness = _buildHarness(currentSession: _session());
        when(harness.auth.signOut).thenAnswer((_) async {});
        when(
          () => harness.auth.signInWithPassword(
            email: 'alice@example.com',
            password: 'password-1',
          ),
        ).thenAnswer((_) async => AuthResponse(session: _session()));
        await harness.store.persistSession('stored-session');
        final events = <AuthSession?>[];
        harness.gateway.authStateChanges().listen(events.add);

        await harness.gateway.clearLocalSession();

        verify(harness.auth.signOut).called(1);
        expect(await harness.store.accessToken(), isNull);
        expect(await harness.gateway.refreshSession(), isNull);
        verifyNever(harness.auth.refreshSession);
        final before = events.length;
        harness.authStates.add(
          AuthState(
            AuthChangeEvent.tokenRefreshed,
            _session(accessToken: 'late-token'),
          ),
        );
        await pumpEventQueue();
        expect(events, hasLength(before));
        expect(await harness.store.accessToken(), isNull);

        await harness.gateway.signInWithPassword(
          'alice@example.com',
          'password-1',
        );
        harness.authStates.add(
          AuthState(
            AuthChangeEvent.signedIn,
            _session(accessToken: 'fresh-token'),
          ),
        );
        await pumpEventQueue();
        expect(events.last!.accessToken, 'fresh-token');
        expect(await harness.store.accessToken(), isNotNull);

        await harness.gateway.dispose();
      },
    );

    test(
      'dispose waits for queued persistence before clearing storage',
      () async {
        final writeStarted = Completer<void>();
        final releaseWrite = Completer<void>();
        var blocked = false;
        final storage = InMemorySecureStorage(null, (key, value) async {
          if (!blocked && value != null) {
            blocked = true;
            writeStarted.complete();
            await releaseWrite.future;
          }
        });
        final store = SecureSessionStore(storage: storage);
        final harness = _buildHarness(storeOverride: store);

        harness.authStates.add(AuthState(AuthChangeEvent.signedIn, _session()));
        await writeStarted.future;

        final disposeFuture = harness.gateway.dispose();
        var disposed = false;
        unawaited(disposeFuture.whenComplete(() => disposed = true));
        await pumpEventQueue();
        expect(disposed, isFalse);

        releaseWrite.complete();
        await disposeFuture;
        await store.clear();

        expect(await store.accessToken(), isNull);
        verify(harness.client.dispose).called(1);
      },
    );

    test(
      'dispose cancels the subscription, closes the stream and disposes client',
      () async {
        final harness = _buildHarness();
        final done = harness.gateway.authStateChanges().drain<void>();

        await harness.gateway.dispose();
        await done;
        await harness.gateway.dispose();
        verify(harness.client.dispose).called(1);
      },
    );
  });

  group('SupabaseAuthGatewayFactory', () {
    test(
      'creates fresh clients per URL, disposes old and clears storage',
      () async {
        final store = SecureSessionStore(storage: InMemorySecureStorage());
        final clients = <_MockSupabaseClient>[];
        final auths = <_MockGoTrueClient>[];
        final createdConfigs = <ServerConfig>[];
        final controllers = <StreamController<AuthState>>[];

        SupabaseClient buildClient(ServerConfig config, SecureSessionStore _) {
          createdConfigs.add(config);
          final client = _MockSupabaseClient();
          final auth = _MockGoTrueClient();
          final controller = StreamController<AuthState>.broadcast();
          when(() => client.auth).thenReturn(auth);
          when(client.dispose).thenAnswer((_) async {});
          when(() => auth.onAuthStateChange)
              .thenAnswer((_) => controller.stream);
          when(() => auth.currentSession).thenReturn(null);
          clients.add(client);
          auths.add(auth);
          controllers.add(controller);
          return client;
        }

        final social = _MockSocialSignIn();
        final factory = SupabaseAuthGatewayFactory(
          sessionStore: store,
          socialSignIn: social,
          clientBuilder: buildClient,
        );

        await store.persistSession('old-session');
        final first = await factory.create(_config());
        expect(await store.accessToken(), 'old-session');

        final secondConfig = _config(
          authUrl: 'https://auth-b.example.com',
          publishableKey: 'key-b',
        );
        final second = await factory.create(secondConfig);

        expect(first, isNot(same(second)));
        expect(createdConfigs, hasLength(2));
        expect(
          createdConfigs.first.authUrl,
          Uri.parse('https://auth.example.com'),
        );
        expect(
          createdConfigs.last.authUrl,
          Uri.parse('https://auth-b.example.com'),
        );
        expect(createdConfigs.last.publishableKey, 'key-b');
        verify(() => clients.first.dispose()).called(1);
        verifyNever(() => clients.last.dispose());
        expect(await store.accessToken(), isNull);

        await factory.dispose();
        verify(() => clients.last.dispose()).called(1);
        for (final controller in controllers) {
          await controller.close();
        }
      },
    );

    test(
      'factory serializes old dispose and storage clear on server change',
      () async {
        final writeStarted = Completer<void>();
        final releaseWrite = Completer<void>();
        var blocked = false;
        final storage = InMemorySecureStorage(null, (key, value) async {
          if (!blocked && value != null) {
            blocked = true;
            writeStarted.complete();
            await releaseWrite.future;
          }
        });
        final store = SecureSessionStore(storage: storage);
        final controllers = <StreamController<AuthState>>[];
        final clients = <_MockSupabaseClient>[];
        final factory = SupabaseAuthGatewayFactory(
          sessionStore: store,
          socialSignIn: _MockSocialSignIn(),
          clientBuilder: (config, _) {
            final client = _MockSupabaseClient();
            final auth = _MockGoTrueClient();
            final controller = StreamController<AuthState>.broadcast();
            when(() => client.auth).thenReturn(auth);
            when(client.dispose).thenAnswer((_) async {});
            when(() => auth.onAuthStateChange)
                .thenAnswer((_) => controller.stream);
            when(() => auth.currentSession).thenReturn(null);
            clients.add(client);
            controllers.add(controller);
            return client;
          },
        );

        await factory.create(_config());
        expect(clients, hasLength(1));
        controllers.first.add(AuthState(AuthChangeEvent.signedIn, _session()));
        await writeStarted.future;

        final createFuture = factory.create(
          _config(
            authUrl: 'https://auth-b.example.com',
            publishableKey: 'key-b',
          ),
        );
        await pumpEventQueue();
        releaseWrite.complete();
        await createFuture;

        verify(clients.first.dispose).called(1);
        expect(clients, hasLength(2));
        expect(await store.accessToken(), isNull);
        await factory.dispose();
        for (final controller in controllers) {
          await controller.close();
        }
      },
    );

    test(
      'same auth URL recreates gateway without clearing the persisted session',
      () async {
        final store = SecureSessionStore(storage: InMemorySecureStorage());
        final factory = SupabaseAuthGatewayFactory(
          sessionStore: store,
          socialSignIn: _MockSocialSignIn(),
          clientBuilder: (config, _) {
            final client = _MockSupabaseClient();
            final auth = _MockGoTrueClient();
            when(() => client.auth).thenReturn(auth);
            when(client.dispose).thenAnswer((_) async {});
            when(() => auth.onAuthStateChange)
                .thenAnswer((_) => const Stream<AuthState>.empty());
            when(() => auth.currentSession).thenReturn(null);
            return client;
          },
        );

        await store.persistSession('keep-session');
        final first = await factory.create(_config());
        await store.persistSession('keep-session');
        final second = await factory.create(_config());

        expect(first, isNot(same(second)));
        expect(await store.accessToken(), 'keep-session');
        await factory.dispose();
      },
    );
  });
}
