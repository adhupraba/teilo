import 'package:flutter_test/flutter_test.dart';
import 'package:teilo/core/api/api.dart';

import 'test_fixtures.dart';
import 'test_helpers.dart';

final RegExp _uuidV7 = RegExp(
  '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-7[0-9a-fA-F]{3}-'
  '[89abAB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}'
  '${String.fromCharCode(0x24)}',
);

/// Builds a client wired to [adapter] with a scripted token.
({
  DioClient client,
  DioApiClient api,
  ScriptedTokenProvider tokens,
  TestApiAdapter adapter,
  List<int> signOuts,
})
_buildClient({
  TestApiAdapter? adapter,
  String? token = 'access-token-secret',
  bool debugLogging = false,
  void Function(String)? logSink,
  bool refreshResult = true,
}) {
  final testAdapter = adapter ?? TestApiAdapter();
  final tokens = ScriptedTokenProvider(
    token: token,
    refreshResult: refreshResult,
  );
  final signOuts = <int>[];
  final client = DioClient(
    baseUrl: 'https://api.example.com',
    tokenProvider: tokens,
    onSignOut: () async {
      signOuts.add(1);
    },
    adapter: testAdapter,
    debugLogging: debugLogging,
    logSink: logSink,
  );
  return (
    client: client,
    api: DioApiClient(client),
    tokens: tokens,
    adapter: testAdapter,
    signOuts: signOuts,
  );
}

class _MutationCase {
  const new({
    required this.name,
    required this.method,
    required this.path,
    required this.statusCode,
    required this.responseJson,
    required this.invoke,
    this.query,
    this.body,
  });

  final String name;
  final String method;
  final String path;
  final Map<String, dynamic>? query;
  final Map<String, dynamic>? body;
  final int statusCode;
  final Map<String, dynamic>? responseJson;
  final Future<Object?> Function(
    DioApiClient api,
    IdempotencyKey? key,
    MutationContext? context,
  )
  invoke;
}

void main() {
  group('read endpoints', () {
    test(
      'getMe sends GET /v1/me with bearer token and no idempotency key',
      () async {
        final env = _buildClient(adapter: TestApiAdapter());
        env.adapter.enqueueJson(profileJson);

        final profile = await env.api.getMe();

        expect(profile.email, fixtureEmail);
        expect(env.adapter.requests, hasLength(1));
        final request = env.adapter.requests.single;
        expect(request.method, 'GET');
        expect(request.path, '/v1/me');
        expect(request.header('Authorization'), 'Bearer access-token-secret');
        expect(request.header('Idempotency-Key'), isNull);
      },
    );

    test('listInvites sends GET /v1/groups/{id}/invites', () async {
      final env = _buildClient();
      env.adapter.enqueueJson(inviteListResponseJson);

      final result = await env.api.listInvites('group-1');

      expect(result.invites.single.id, inviteListItemJson['id']);
      final request = env.adapter.requests.single;
      expect(request.method, 'GET');
      expect(request.path, '/v1/groups/group-1/invites');
    });

    test('previewInvite sends GET /v1/invites/{token}', () async {
      final env = _buildClient();
      env.adapter.enqueueJson(invitePreviewJson);

      final preview = await env.api.previewInvite(fixtureToken);

      expect(preview.groupName, 'Lisbon Trip');
      final request = env.adapter.requests.single;
      expect(request.method, 'GET');
      expect(request.path, '/v1/invites/$fixtureToken');
    });

    test('pullSync sends cursor and limit query parameters', () async {
      final env = _buildClient();
      env.adapter
        ..enqueueJson(syncPullResponseJson)
        ..enqueueJson(syncPullResponseJson);

      final result = await env.api.pullSync(12, 250);
      expect(result.cursor, 42);
      final first = env.adapter.requests.first;
      expect(first.method, 'GET');
      expect(first.path, '/v1/sync');
      expect(first.queryParameters, {'cursor': 12, 'limit': 250});

      await env.api.pullSync();
      final second = env.adapter.requests.last;
      expect(second.queryParameters, {'cursor': 0, 'limit': 500});
    });

    test('bootstrap and groupSnapshot use sync endpoints', () async {
      final env = _buildClient();
      env.adapter
        ..enqueueJson(bootstrapResponseJson)
        ..enqueueJson(snapshotResponseJson);

      final bootstrap = await env.api.bootstrap();
      expect(bootstrap.me.email, fixtureEmail);
      expect(env.adapter.requests.first.path, '/v1/sync/bootstrap');

      final snapshot = await env.api.groupSnapshot('group-1');
      expect(snapshot.group.name, 'Lisbon Trip');
      final second = env.adapter.requests.last;
      expect(second.method, 'GET');
      expect(second.path, '/v1/groups/group-1/snapshot');
    });

    test('activity forwards snake_case filters only when supplied', () async {
      final env = _buildClient();
      env.adapter
        ..enqueueJson(activityListResponseJson)
        ..enqueueJson(activityListResponseJson);

      final result = await env.api.activity(
        groupId: 'group-1',
        expenseId: 'expense-1',
        before: 'activity-1',
        limit: 25,
      );
      expect(result.items, hasLength(1));
      final first = env.adapter.requests.first;
      expect(first.method, 'GET');
      expect(first.path, '/v1/activity');
      expect(first.queryParameters, {
        'group_id': 'group-1',
        'expense_id': 'expense-1',
        'before': 'activity-1',
        'limit': 25,
      });

      await env.api.activity();
      expect(env.adapter.requests.last.queryParameters, isEmpty);
    });

    test(
      'watchSync returns an SseConnection without issuing a request',
      () async {
        final env = _buildClient();
        final connection = env.api.watchSync();
        expect(connection, isA<SseConnection>());
        expect(env.adapter.requests, isEmpty);
        await connection.dispose();
      },
    );
  });

  group('mutations', () {
    final updateMe = UpdateMeRequest.fromJson(updateMeRequestJson);
    final createGroup = CreateGroupRequest.fromJson(createGroupRequestJson);
    final updateGroup = UpdateGroupRequest.fromJson(updateGroupRequestJson);
    final registerDevice = RegisterDeviceRequest.fromJson(
      registerDeviceRequestJson,
    );
    final createExpense = CreateExpenseRequest.fromJson(
      createExpenseRequestJson,
    );
    final updateExpense = UpdateExpenseRequest.fromJson(
      updateExpenseRequestJson,
    );
    final createSettlement = CreateSettlementRequest.fromJson(
      createSettlementRequestJson,
    );
    final updateSettlement = UpdateSettlementRequest.fromJson(
      updateSettlementRequestJson,
    );
    final createComment = CreateCommentRequest.fromJson(
      createCommentRequestJson,
    );
    final updateComment = UpdateCommentRequest.fromJson(
      updateCommentRequestJson,
    );

    final cases = <_MutationCase>[
      _MutationCase(
        name: 'updateMe',
        method: 'PATCH',
        path: '/v1/me',
        body: updateMeRequestJson,
        statusCode: 200,
        responseJson: profileJson,
        invoke: (api, key, context) =>
            api.updateMe(updateMe, idempotencyKey: key, context: context),
      ),
      _MutationCase(
        name: 'deleteMe',
        method: 'DELETE',
        path: '/v1/me',
        statusCode: 204,
        responseJson: null,
        invoke: (api, key, context) =>
            api.deleteMe(idempotencyKey: key, context: context),
      ),
      _MutationCase(
        name: 'putDevice',
        method: 'PUT',
        path: '/v1/devices/device-1',
        body: registerDeviceRequestJson,
        statusCode: 200,
        responseJson: deviceJson,
        invoke: (api, key, context) => api.putDevice(
          'device-1',
          registerDevice,
          idempotencyKey: key,
          context: context,
        ),
      ),
      _MutationCase(
        name: 'deleteDevice',
        method: 'DELETE',
        path: '/v1/devices/device-1',
        statusCode: 204,
        responseJson: null,
        invoke: (api, key, context) =>
            api.deleteDevice('device-1', idempotencyKey: key, context: context),
      ),
      _MutationCase(
        name: 'createGroup',
        method: 'POST',
        path: '/v1/groups',
        body: createGroupRequestJson,
        statusCode: 201,
        responseJson: groupJson,
        invoke: (api, key, context) =>
            api.createGroup(createGroup, idempotencyKey: key, context: context),
      ),
      _MutationCase(
        name: 'updateGroup',
        method: 'PATCH',
        path: '/v1/groups/group-1',
        body: updateGroupRequestJson,
        statusCode: 200,
        responseJson: groupJson,
        invoke: (api, key, context) => api.updateGroup(
          'group-1',
          updateGroup,
          idempotencyKey: key,
          context: context,
        ),
      ),
      _MutationCase(
        name: 'deleteGroup',
        method: 'DELETE',
        path: '/v1/groups/group-1',
        query: {'base_version': 2},
        statusCode: 200,
        responseJson: deletedEntityJson,
        invoke: (api, key, context) => api.deleteGroup(
          'group-1',
          2,
          idempotencyKey: key,
          context: context,
        ),
      ),
      _MutationCase(
        name: 'addGroupMember',
        method: 'POST',
        path: '/v1/groups/group-1/members',
        body: {'user_id': 'user-2'},
        statusCode: 201,
        responseJson: groupMemberJson,
        invoke: (api, key, context) => api.addGroupMember(
          'group-1',
          'user-2',
          idempotencyKey: key,
          context: context,
        ),
      ),
      _MutationCase(
        name: 'removeGroupMember',
        method: 'DELETE',
        path: '/v1/groups/group-1/members/user-2',
        statusCode: 200,
        responseJson: deletedEntityJson,
        invoke: (api, key, context) => api.removeGroupMember(
          'group-1',
          'user-2',
          idempotencyKey: key,
          context: context,
        ),
      ),
      _MutationCase(
        name: 'setMyMuted',
        method: 'PATCH',
        path: '/v1/groups/group-1/members/me',
        body: {'muted': true},
        statusCode: 200,
        responseJson: groupMemberJson,
        invoke: (api, key, context) => api.setMyMuted(
          'group-1',
          true,
          idempotencyKey: key,
          context: context,
        ),
      ),
      _MutationCase(
        name: 'createInvite',
        method: 'POST',
        path: '/v1/groups/group-1/invites',
        body: inviteCreateRequestJson,
        statusCode: 201,
        responseJson: inviteCreateResponseJson,
        invoke: (api, key, context) => api.createInvite(
          'group-1',
          expiresInDays: 7,
          maxUses: 5,
          idempotencyKey: key,
          context: context,
        ),
      ),
      _MutationCase(
        name: 'revokeInvite',
        method: 'DELETE',
        path: '/v1/groups/group-1/invites/invite-1',
        statusCode: 204,
        responseJson: null,
        invoke: (api, key, context) => api.revokeInvite(
          'group-1',
          'invite-1',
          idempotencyKey: key,
          context: context,
        ),
      ),
      _MutationCase(
        name: 'acceptInvite',
        method: 'POST',
        path: '/v1/invites/$fixtureToken/accept',
        statusCode: 200,
        responseJson: inviteAcceptResponseJson,
        invoke: (api, key, context) => api.acceptInvite(
          fixtureToken,
          idempotencyKey: key,
          context: context,
        ),
      ),
      _MutationCase(
        name: 'createExpense',
        method: 'POST',
        path: '/v1/expenses',
        body: createExpenseRequestJson,
        statusCode: 201,
        responseJson: expenseJson,
        invoke: (api, key, context) => api.createExpense(
          createExpense,
          idempotencyKey: key,
          context: context,
        ),
      ),
      _MutationCase(
        name: 'updateExpense',
        method: 'PATCH',
        path: '/v1/expenses/expense-1',
        body: updateExpenseRequestJson,
        statusCode: 200,
        responseJson: expenseJson,
        invoke: (api, key, context) => api.updateExpense(
          'expense-1',
          updateExpense,
          idempotencyKey: key,
          context: context,
        ),
      ),
      _MutationCase(
        name: 'deleteExpense',
        method: 'DELETE',
        path: '/v1/expenses/expense-1',
        query: {'base_version': 3},
        statusCode: 200,
        responseJson: deletedEntityJson,
        invoke: (api, key, context) => api.deleteExpense(
          'expense-1',
          3,
          idempotencyKey: key,
          context: context,
        ),
      ),
      _MutationCase(
        name: 'createSettlement',
        method: 'POST',
        path: '/v1/settlements',
        body: createSettlementRequestJson,
        statusCode: 201,
        responseJson: settlementJson,
        invoke: (api, key, context) => api.createSettlement(
          createSettlement,
          idempotencyKey: key,
          context: context,
        ),
      ),
      _MutationCase(
        name: 'updateSettlement',
        method: 'PATCH',
        path: '/v1/settlements/settlement-1',
        body: updateSettlementRequestJson,
        statusCode: 200,
        responseJson: settlementJson,
        invoke: (api, key, context) => api.updateSettlement(
          'settlement-1',
          updateSettlement,
          idempotencyKey: key,
          context: context,
        ),
      ),
      _MutationCase(
        name: 'deleteSettlement',
        method: 'DELETE',
        path: '/v1/settlements/settlement-1',
        query: {'base_version': 4},
        statusCode: 200,
        responseJson: deletedEntityJson,
        invoke: (api, key, context) => api.deleteSettlement(
          'settlement-1',
          4,
          idempotencyKey: key,
          context: context,
        ),
      ),
      _MutationCase(
        name: 'createComment',
        method: 'POST',
        path: '/v1/expenses/expense-1/comments',
        body: createCommentRequestJson,
        statusCode: 201,
        responseJson: commentJson,
        invoke: (api, key, context) => api.createComment(
          'expense-1',
          createComment,
          idempotencyKey: key,
          context: context,
        ),
      ),
      _MutationCase(
        name: 'updateComment',
        method: 'PATCH',
        path: '/v1/comments/comment-1',
        body: updateCommentRequestJson,
        statusCode: 200,
        responseJson: commentJson,
        invoke: (api, key, context) => api.updateComment(
          'comment-1',
          updateComment,
          idempotencyKey: key,
          context: context,
        ),
      ),
      _MutationCase(
        name: 'deleteComment',
        method: 'DELETE',
        path: '/v1/comments/comment-1',
        query: {'base_version': 5},
        statusCode: 200,
        responseJson: deletedEntityJson,
        invoke: (api, key, context) => api.deleteComment(
          'comment-1',
          5,
          idempotencyKey: key,
          context: context,
        ),
      ),
    ];

    for (final testCase in cases) {
      test(
        '${testCase.name} sends exact request and idempotency key',
        () async {
          final env = _buildClient();
          void enqueueResponse() => testCase.responseJson == null
              ? env.adapter.enqueueEmpty(statusCode: testCase.statusCode)
              : env.adapter.enqueueJson(
                  testCase.responseJson,
                  statusCode: testCase.statusCode,
                );

          enqueueResponse();
          await testCase.invoke(env.api, null, null);
          final generatedRequest = env.adapter.requests.last;
          _expectRequest(generatedRequest, testCase, expectBody: testCase.body);
          final generatedKey = generatedRequest.header('Idempotency-Key');
          expect(generatedKey, isNotNull);
          expect(generatedKey, matches(_uuidV7));

          enqueueResponse();
          await testCase.invoke(env.api, fixtureIdempotencyKey, null);
          final suppliedRequest = env.adapter.requests.last;
          _expectRequest(suppliedRequest, testCase, expectBody: testCase.body);
          expect(
            suppliedRequest.header('Idempotency-Key'),
            fixtureIdempotencyKey,
          );
        },
      );
    }

    test('MutationContext supplies the idempotency key', () async {
      final env = _buildClient();
      env.adapter.enqueueJson(groupJson, statusCode: 201);

      await env.api.createGroup(
        createGroup,
        context: const MutationContext(idempotencyKey: fixtureIdempotencyKey),
      );

      expect(
        env.adapter.requests.single.header('Idempotency-Key'),
        fixtureIdempotencyKey,
      );
    });

    test('generated idempotency keys are unique UUIDv7 values', () async {
      final env = _buildClient();
      env.adapter
        ..enqueueJson(groupJson, statusCode: 201)
        ..enqueueJson(groupJson, statusCode: 201);

      await env.api.createGroup(createGroup);
      await env.api.createGroup(createGroup);

      final keys = env.adapter.requests
          .map((request) => request.header('Idempotency-Key')!)
          .toList();
      expect(keys.first, matches(_uuidV7));
      expect(keys.last, matches(_uuidV7));
      expect(keys.first, isNot(keys.last));
    });
  });
}

void _expectRequest(
  RecordedRequest request,
  _MutationCase testCase, {
  required Map<String, dynamic>? expectBody,
}) {
  expect(request.method, testCase.method, reason: testCase.name);
  expect(request.path, testCase.path, reason: testCase.name);
  expect(
    request.queryParameters,
    testCase.query ?? const <String, dynamic>{},
    reason: testCase.name,
  );
  expect(request.decodedBody, expectBody, reason: testCase.name);
}
