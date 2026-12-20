import 'package:flutter_test/flutter_test.dart';
import 'package:teilo/core/api/api.dart';

import 'test_fixtures.dart';
import 'test_helpers.dart';

({
  DioClient client,
  DioApiClient api,
  ScriptedTokenProvider tokens,
  TestApiAdapter adapter,
  List<int> signOuts,
})
_buildClient({
  String? token = 'old-token',
  bool refreshResult = true,
  String refreshedToken = 'new-token',
}) {
  final adapter = TestApiAdapter();
  final tokens = ScriptedTokenProvider(
    token: token,
    refreshResult: refreshResult,
    refreshedToken: refreshedToken,
  );
  final signOuts = <int>[];
  final client = DioClient(
    baseUrl: 'https://api.example.com',
    tokenProvider: tokens,
    onSignOut: () async {
      signOuts.add(1);
    },
    adapter: adapter,
    debugLogging: false,
  );
  return (
    client: client,
    api: DioApiClient(client),
    tokens: tokens,
    adapter: adapter,
    signOuts: signOuts,
  );
}

void main() {
  test('401 refreshes once and retries with new bearer token', () async {
    final env = _buildClient();
    env.adapter
      ..enqueueProblem({
        'type': 'https://teilo.app/problems/unauthorized',
        'title': 'Unauthorized',
        'status': 401,
        'code': 'unauthorized',
      })
      ..enqueueJson(profileJson);

    final profile = await env.api.getMe();

    expect(profile.email, fixtureEmail);
    expect(env.adapter.requests, hasLength(2));
    expect(
      env.adapter.requests.first.header('Authorization'),
      'Bearer old-token',
    );
    expect(
      env.adapter.requests.last.header('Authorization'),
      'Bearer new-token',
    );
    expect(env.tokens.refreshCalls, 1);
    expect(env.signOuts, isEmpty);
  });

  test('401 retry preserves mutation body and idempotency key', () async {
    final env = _buildClient();
    env.adapter
      ..enqueueProblem({
        'type': 'https://teilo.app/problems/unauthorized',
        'title': 'Unauthorized',
        'status': 401,
        'code': 'unauthorized',
      })
      ..enqueueJson(profileJson);
    final request = UpdateMeRequest.fromJson(updateMeRequestJson);

    final profile = await env.api.updateMe(
      request,
      idempotencyKey: fixtureIdempotencyKey,
    );

    expect(profile.id, profileJson['id']);
    expect(env.adapter.requests, hasLength(2));
    expect(env.adapter.requests.first.decodedBody, updateMeRequestJson);
    expect(env.adapter.requests.last.decodedBody, updateMeRequestJson);
    expect(
      env.adapter.requests.first.header('Idempotency-Key'),
      fixtureIdempotencyKey,
    );
    expect(
      env.adapter.requests.last.header('Idempotency-Key'),
      fixtureIdempotencyKey,
    );
    expect(env.tokens.refreshCalls, 1);
  });

  test(
    'second 401 after refresh signs out once and throws AuthFailure',
    () async {
      final env = _buildClient();
      final unauthorized = {
        'type': 'https://teilo.app/problems/unauthorized',
        'title': 'Unauthorized',
        'status': 401,
        'code': 'unauthorized',
      };
      env.adapter
        ..enqueueProblem(unauthorized)
        ..enqueueProblem(unauthorized);

      await expectLater(env.api.getMe(), throwsA(isA<AuthFailure>()));

      expect(env.adapter.requests, hasLength(2));
      expect(env.tokens.refreshCalls, 1);
      expect(env.signOuts, hasLength(1));
    },
  );

  test('failed refresh signs out once without retrying', () async {
    final env = _buildClient(refreshResult: false);
    env.adapter.enqueueProblem({
      'type': 'https://teilo.app/problems/unauthorized',
      'title': 'Unauthorized',
      'status': 401,
      'code': 'unauthorized',
    });

    await expectLater(env.api.getMe(), throwsA(isA<AuthFailure>()));

    expect(env.adapter.requests, hasLength(1));
    expect(env.tokens.refreshCalls, 1);
    expect(env.signOuts, hasLength(1));
  });

  test('non-401 errors do not refresh or sign out', () async {
    final env = _buildClient();
    env.adapter.enqueueProblem(problemJson);

    await expectLater(env.api.getMe(), throwsA(isA<ConflictFailure>()));

    expect(env.tokens.refreshCalls, 0);
    expect(env.signOuts, isEmpty);
  });

  test('requests omit Authorization when there is no access token', () async {
    final env = _buildClient(token: null);
    env.adapter.enqueueJson(profileJson);

    await env.api.getMe();

    expect(env.adapter.requests.single.header('Authorization'), isNull);
  });
}
