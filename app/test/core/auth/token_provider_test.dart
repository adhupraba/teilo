import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:teilo/core/api/api.dart';
import 'package:teilo/core/auth/auth_gateway.dart';

import '../../support/fake_auth_gateway.dart';
import '../api/test_fixtures.dart';
import '../api/test_helpers.dart';

const AuthSession _session = AuthSession(
  userId: 'user-1',
  accessToken: 'access-token-1',
  refreshToken: 'refresh-token-1',
  email: 'alice@example.com',
);

const AuthSession _refreshed = AuthSession(
  userId: 'user-1',
  accessToken: 'access-token-2',
  refreshToken: 'refresh-token-2',
  email: 'alice@example.com',
);

const Map<String, dynamic> _unauthorizedProblem = <String, dynamic>{
  'type': 'https://teilo.app/problems/unauthorized',
  'title': 'Unauthorized',
  'status': 401,
  'code': 'unauthorized',
};

void main() {
  group('GatewayTokenProvider', () {
    test(
      'exposes the session token and refreshes once via the gateway',
      () async {
        final gateway = FakeAuthGateway(refreshedSession: _refreshed);
        final tokenProvider = GatewayTokenProvider(
          gateway: gateway,
          currentSession: _session,
        );

        expect(await tokenProvider.accessToken(), 'access-token-1');
        expect(await tokenProvider.refreshSession(), isTrue);
        expect(await tokenProvider.accessToken(), 'access-token-2');
        expect(
          gateway.calls.where((call) => call == 'refreshSession'),
          hasLength(1),
        );

        tokenProvider.currentSession = null;
        expect(await tokenProvider.accessToken(), isNull);
        await gateway.dispose();
      },
    );

    test('failed or throwing refresh returns false', () async {
      final failing = FakeAuthGateway();
      final tokenProvider = GatewayTokenProvider(
        gateway: failing,
        currentSession: _session,
      );
      expect(await tokenProvider.refreshSession(), isFalse);
      expect(await tokenProvider.accessToken(), 'access-token-1');

      final throwing = FakeAuthGateway(
        refreshError: const AuthGatewayException.fromCode(
          AuthErrorCode.network,
        ),
      );
      final throwingProvider = GatewayTokenProvider(
        gateway: throwing,
        currentSession: _session,
      );
      expect(await throwingProvider.refreshSession(), isFalse);
      await failing.dispose();
      await throwing.dispose();
    });

    test('deduplicates concurrent refresh attempts', () async {
      final completer = Completer<AuthSession?>();
      final gateway = _ControlledRefreshGateway(completer.future);
      final tokenProvider = GatewayTokenProvider(
        gateway: gateway,
        currentSession: _session,
      );

      final first = tokenProvider.refreshSession();
      final second = tokenProvider.refreshSession();
      completer.complete(_refreshed);
      final results = await Future.wait([first, second]);

      expect(results, [true, true]);
      expect(gateway.refreshCalls, 1);
      expect(await tokenProvider.accessToken(), 'access-token-2');
    });

    test('in-flight refresh cannot resurrect a token after sign-out', () async {
      final completer = Completer<AuthSession?>();
      final gateway = _ControlledRefreshGateway(completer.future);
      final tokenProvider = GatewayTokenProvider(
        gateway: gateway,
        currentSession: _session,
      );

      final refresh = tokenProvider.refreshSession();
      await tokenProvider.notifySignOut();
      completer.complete(_refreshed);

      expect(await refresh, isFalse);
      expect(await tokenProvider.accessToken(), isNull);
    });

    test('clearSession invalidates an in-flight refresh', () async {
      final completer = Completer<AuthSession?>();
      final gateway = _ControlledRefreshGateway(completer.future);
      final tokenProvider = GatewayTokenProvider(
        gateway: gateway,
        currentSession: _session,
      );

      final refresh = tokenProvider.refreshSession();
      tokenProvider.clearSession();
      completer.complete(_refreshed);

      expect(await refresh, isFalse);
      expect(await tokenProvider.accessToken(), isNull);
    });

    test('detached provider ignores later sign-out callbacks', () async {
      var callbackCalls = 0;
      final gateway = FakeAuthGateway();
      final tokenProvider = GatewayTokenProvider(
        gateway: gateway,
        currentSession: _session,
        onSignOut: () async {
          callbackCalls++;
        },
      );

      final detached = tokenProvider..detach();
      await detached.onSignOut();

      expect(callbackCalls, 0);
      expect(await tokenProvider.accessToken(), isNull);
      expect(await tokenProvider.refreshSession(), isFalse);
      await gateway.dispose();
    });

    test(
      'notifySignOut clears the session and dedupes concurrent callbacks',
      () async {
        final completer = Completer<void>();
        var callbackCalls = 0;
        final gateway = FakeAuthGateway();
        final tokenProvider = GatewayTokenProvider(
          gateway: gateway,
          currentSession: _session,
          onSignOut: () {
            callbackCalls++;
            return completer.future;
          },
        );

        final first = tokenProvider.onSignOut();
        final second = tokenProvider.notifySignOut();
        expect(await tokenProvider.accessToken(), isNull);
        expect(callbackCalls, 1);

        completer.complete();
        await Future.wait([first, second]);

        tokenProvider.currentSession = _session;
        await tokenProvider.notifySignOut();
        expect(callbackCalls, 2);
        await gateway.dispose();
      },
    );
  });

  group('401 refresh integration with DioClient', () {
    ({
      DioClient client,
      DioApiClient api,
      GatewayTokenProvider tokens,
      FakeAuthGateway gateway,
      TestApiAdapter adapter,
      List<int> signOuts,
    })
    build({AuthSession? refreshedSession}) {
      final adapter = TestApiAdapter();
      final gateway = FakeAuthGateway(refreshedSession: refreshedSession);
      final signOuts = <int>[];
      late final GatewayTokenProvider tokens;
      tokens = GatewayTokenProvider(
        gateway: gateway,
        currentSession: _session,
        onSignOut: () async {
          signOuts.add(1);
        },
      );
      final client = DioClient(
        baseUrl: 'https://api.example.com',
        tokenProvider: tokens,
        onSignOut: tokens.onSignOut,
        adapter: adapter,
        debugLogging: false,
      );
      return (
        client: client,
        api: DioApiClient(client),
        tokens: tokens,
        gateway: gateway,
        adapter: adapter,
        signOuts: signOuts,
      );
    }

    test(
      '401 refreshes once through the gateway and retries with new token',
      () async {
        final env = build(refreshedSession: _refreshed);
        env.adapter
          ..enqueueProblem(_unauthorizedProblem)
          ..enqueueJson(profileJson);

        final profile = await env.api.getMe();

        expect(profile.email, fixtureEmail);
        expect(env.adapter.requests, hasLength(2));
        expect(
          env.adapter.requests.first.header('Authorization'),
          'Bearer access-token-1',
        );
        expect(
          env.adapter.requests.last.header('Authorization'),
          'Bearer access-token-2',
        );
        expect(env.signOuts, isEmpty);
        await env.gateway.dispose();
      },
    );

    test(
      'failed refresh invokes onSignOut once and clears the token',
      () async {
        final env = build();
        env.adapter.enqueueProblem(_unauthorizedProblem);

        await expectLater(env.api.getMe(), throwsA(isA<AuthFailure>()));

        expect(env.adapter.requests, hasLength(1));
        expect(env.signOuts, [1]);
        expect(await env.tokens.accessToken(), isNull);
        await env.gateway.dispose();
      },
    );

    test('concurrent 401s dedupe the sign-out callback', () async {
      final adapter = TestApiAdapter();
      final tokens = ScriptedTokenProvider(
        token: 'old-token',
        refreshResult: false,
      );
      final signOutCompleter = Completer<void>();
      var signOutCalls = 0;
      final client = DioClient(
        baseUrl: 'https://api.example.com',
        tokenProvider: tokens,
        onSignOut: () {
          signOutCalls++;
          return signOutCompleter.future;
        },
        adapter: adapter,
        debugLogging: false,
      );
      final api = DioApiClient(client);
      adapter
        ..enqueueProblem(_unauthorizedProblem)
        ..enqueueProblem(_unauthorizedProblem);

      final first = _swallowAuthFailure(api.getMe());
      final second = _swallowAuthFailure(api.getMe());
      await pumpEventQueue();
      expect(signOutCalls, 1);

      signOutCompleter.complete();
      await Future.wait([first, second]);
      expect(signOutCalls, 1);
    });
  });
}

Future<void> _swallowAuthFailure(Future<Object?> future) async {
  try {
    await future;
  } on AuthFailure {
    // expected
  }
}

class _ControlledRefreshGateway implements AuthGateway {
  new(this._result);

  final Future<AuthSession?> _result;
  int refreshCalls = 0;

  @override
  Future<AuthSession?> refreshSession() {
    refreshCalls++;
    return _result;
  }

  @override
  Future<void> clearRecoverySession() async {}

  @override
  Future<void> clearLocalSession() async {}

  @override
  Future<void> dispose() async {}

  @override
  Stream<AuthSession?> authStateChanges() => const Stream<AuthSession?>.empty();

  @override
  Future<AuthSession?> restoreSession() async => null;

  @override
  Future<void> sendPasswordReset(String email, {String? redirectTo}) async {}

  @override
  Future<void> resendVerificationEmail(
    String email, {
    String? redirectTo,
  }) async {}

  @override
  Future<void> signInWithApple() async {}

  @override
  Future<void> signInWithGoogle() async {}

  @override
  Future<void> signInWithPassword(String email, String password) async {}

  @override
  Future<SignUpResult> signUp(
    String email,
    String password,
    String displayName, {
    String? redirectTo,
  }) async {
    return const SignUpResult(requiresEmailConfirmation: false);
  }

  @override
  Future<AuthLinkResult> exchangeAuthCode(String code) async {
    return const AuthLinkSignedIn(
      session: AuthSession(userId: 'user-1', accessToken: 'token'),
    );
  }

  @override
  Future<void> signOut() async {}

  @override
  Future<void> updatePassword(String newPassword) async {}
}
