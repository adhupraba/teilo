import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teilo/core/api/api.dart';

import 'test_fixtures.dart';
import 'test_helpers.dart';

({
  DioClient client,
  DioApiClient api,
  TestApiAdapter adapter,
  List<String> logs,
})
_buildClient({bool debugLogging = true}) {
  final adapter = TestApiAdapter();
  final logs = <String>[];
  final client = DioClient(
    baseUrl: 'https://api.example.com',
    tokenProvider: ScriptedTokenProvider(token: 'super-secret-jwt'),
    onSignOut: () async {},
    adapter: adapter,
    debugLogging: debugLogging,
    logSink: logs.add,
  );
  return (
    client: client,
    api: DioApiClient(client),
    adapter: adapter,
    logs: logs,
  );
}

void main() {
  test('debug logger records only method, route template and status', () async {
    final env = _buildClient();
    env.adapter
      ..enqueueJson(profileJson)
      ..enqueueJson(invitePreviewJson)
      ..enqueueJson(groupJson, statusCode: 201)
      ..enqueueText('<html>open app</html>')
      ..enqueueJson(activityListResponseJson);

    await env.api.getMe();
    await env.api.previewInvite(fixtureToken);
    await env.api.createGroup(
      CreateGroupRequest.fromJson(createGroupRequestJson),
    );
    await env.client.dio.get<String>(
      '/join/$fixtureToken',
      options: Options(responseType: ResponseType.plain),
    );
    await env.api.activity(groupId: fixtureGroupName);

    final idempotencyKey = env.adapter.requests
        .firstWhere((request) => request.method == 'POST')
        .header('Idempotency-Key')!;
    expect(idempotencyKey, isNotEmpty);

    expect(env.logs, contains('HTTP GET /v1/me 200'));
    expect(env.logs, contains('HTTP GET /v1/invites/{token} 200'));
    expect(env.logs, contains('HTTP POST /v1/groups 201'));
    expect(env.logs, contains('HTTP GET /join/{token} 200'));
    expect(env.logs, contains('HTTP GET /v1/activity 200'));

    final combined = env.logs.join('\n');
    expect(combined, isNot(contains(fixtureToken)));
    expect(combined, isNot(contains(fixtureEmail)));
    expect(combined, isNot(contains(fixtureGroupName)));
    expect(combined, isNot(contains('super-secret-jwt')));
    expect(combined, isNot(contains(idempotencyKey)));
    expect(combined, isNot(contains('Lisbon Trip')));
    expect(combined, isNot(contains('group_id')));
    expect(combined, isNot(contains('base_version')));
    expect(combined, isNot(contains('Authorization')));
    expect(combined, isNot(contains('Bearer')));
  });

  test('error logging records status only and never problem detail', () async {
    final env = _buildClient();
    env.adapter.enqueueProblem({
      ...problemJson,
      'detail': 'Private detail with $fixtureEmail',
    });

    await expectLater(
      env.api.updateMe(
        UpdateMeRequest.fromJson(updateMeRequestJson),
        idempotencyKey: fixtureIdempotencyKey,
      ),
      throwsA(isA<ConflictFailure>()),
    );

    expect(env.logs, ['HTTP PATCH /v1/me 409']);
    final combined = env.logs.join('\n');
    expect(combined, isNot(contains(fixtureEmail)));
    expect(combined, isNot(contains('Private detail')));
    expect(combined, isNot(contains(fixtureIdempotencyKey)));
    expect(combined, isNot(contains('updateMe')));
  });

  test(
    'logger maps all known route templates without raw identifiers',
    () async {
      final env = _buildClient();
      final paths = <String, String>{
        '/v1/groups/secret-group/members/me': 'GET /v1/groups/{id}/members/me',
        '/v1/groups/secret-group/members/secret-user':
            'GET /v1/groups/{id}/members/{userId}',
        '/v1/groups/secret-group/invites/secret-invite':
            'GET /v1/groups/{id}/invites/{inviteId}',
        '/v1/groups/secret-group/invites': 'GET /v1/groups/{id}/invites',
        '/v1/groups/secret-group/snapshot': 'GET /v1/groups/{id}/snapshot',
        '/v1/groups/secret-group': 'GET /v1/groups/{id}',
        '/v1/devices/secret-device': 'GET /v1/devices/{installationId}',
        '/v1/expenses/secret-expense/comments':
            'GET /v1/expenses/{id}/comments',
        '/v1/expenses/secret-expense': 'GET /v1/expenses/{id}',
        '/v1/settlements/secret-settlement': 'GET /v1/settlements/{id}',
        '/v1/comments/secret-comment': 'GET /v1/comments/{id}',
        '/v1/invites/secret-token/accept': 'GET /v1/invites/{token}/accept',
        '/v1/sync': 'GET /v1/sync',
        '/v1/sync/bootstrap': 'GET /v1/sync/bootstrap',
        '/v1/sync/watch': 'GET /v1/sync/watch',
        '/v1/unknown/secret-token': 'GET <unknown>',
      };
      for (final _ in paths.entries) {
        env.adapter.enqueueText('');
      }

      for (final path in paths.keys) {
        await env.client.dio.get<String>(
          path,
          options: Options(responseType: ResponseType.plain),
        );
      }

      expect(
        env.logs,
        paths.values.map((expected) => 'HTTP $expected 200').toList(),
      );
      final combined = env.logs.join('\n');
      expect(combined, isNot(contains('secret-')));
    },
  );

  test('release logging stays silent when disabled', () async {
    final env = _buildClient(debugLogging: false);
    env.adapter.enqueueJson(profileJson);

    await env.api.getMe();

    expect(env.logs, isEmpty);
  });
}
