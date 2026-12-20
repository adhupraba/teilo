import 'package:teilo/core/api/api.dart';

import 'fake_sse_connection.dart';

/// One recorded high-level call against [FakeApi].
class FakeApiCall {
  /// Creates a recorded call.
  const new({
    required this.operation,
    required this.method,
    required this.path,
    this.query,
    this.body,
    this.idempotencyKey,
    this.context,
  });

  /// Method name on [ApiClient], e.g. `createExpense`.
  final String operation;

  /// HTTP method the real client would use.
  final String method;

  /// Route path the real client would use.
  final String path;

  /// Query parameters, when applicable.
  final Map<String, dynamic>? query;

  /// Request payload (DTO or inline body map), when applicable.
  final Object? body;

  /// Resolved idempotency key for mutations, when applicable.
  final IdempotencyKey? idempotencyKey;

  /// Mutation context supplied by the caller, when applicable.
  final MutationContext? context;
}

class _FakeOutcome {
  const new({this.result, this.failure});

  final Object? result;
  final ApiFailure? failure;
}

/// Scriptable [ApiClient] test double recording every call.
///
/// Enqueue a response or failure per operation with [enqueue],
/// [enqueueError] or [enqueueResult]. Calls run in order; each call consumes
/// the next queued outcome for its operation. Task 14 may extend this fake
/// with more helpers while keeping the recorded [calls] list.
class FakeApi implements ApiClient {
  /// Creates a fake API with an optional [sseConnection].
  new({FakeSseConnection? sseConnection})
    : sseConnection = sseConnection ?? FakeSseConnection();

  /// Recorded calls in invocation order.
  final List<FakeApiCall> calls = <FakeApiCall>[];

  final Map<String, List<_FakeOutcome>> _outcomes =
      <String, List<_FakeOutcome>>{};

  /// Connection returned by [watchSync].
  FakeSseConnection sseConnection;

  /// Queues a [result] or [failure] for [operation].
  void enqueue(String operation, {Object? result, ApiFailure? failure}) {
    _outcomes
        .putIfAbsent(operation, () => <_FakeOutcome>[])
        .add(_FakeOutcome(result: result, failure: failure));
  }

  /// Queues a successful [result] for [operation].
  void enqueueResult(String operation, Object? result) {
    enqueue(operation, result: result);
  }

  /// Queues a [failure] for [operation].
  void enqueueError(String operation, ApiFailure failure) {
    enqueue(operation, failure: failure);
  }

  /// Clears recorded calls and queued outcomes.
  void reset() {
    calls.clear();
    _outcomes.clear();
  }

  _FakeOutcome? _take(String operation) {
    final queue = _outcomes[operation];
    if (queue == null || queue.isEmpty) {
      return null;
    }
    return queue.removeAt(0);
  }

  Future<T> _complete<T>(FakeApiCall call) async {
    calls.add(call);
    final outcome = _take(call.operation);
    if (outcome == null) {
      throw StateError('No scripted FakeApi response for ${call.operation}');
    }
    final failure = outcome.failure;
    if (failure != null) {
      throw failure;
    }
    return outcome.result as T;
  }

  Future<void> _completeVoid(FakeApiCall call) async {
    calls.add(call);
    final outcome = _take(call.operation);
    if (outcome == null) {
      throw StateError('No scripted FakeApi response for ${call.operation}');
    }
    final failure = outcome.failure;
    if (failure != null) {
      throw failure;
    }
  }

  void _record(FakeApiCall call) {
    calls.add(call);
  }

  IdempotencyKey _key(
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  ) {
    return resolveIdempotencyKey(
      idempotencyKey: idempotencyKey,
      context: context,
    );
  }

  @override
  Future<Profile> getMe() {
    return _complete<Profile>(
      const FakeApiCall(operation: 'getMe', method: 'GET', path: '/v1/me'),
    );
  }

  @override
  Future<Profile> updateMe(
    UpdateMeRequest request, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  }) {
    return _complete<Profile>(
      FakeApiCall(
        operation: 'updateMe',
        method: 'PATCH',
        path: '/v1/me',
        body: request,
        idempotencyKey: _key(idempotencyKey, context),
        context: context,
      ),
    );
  }

  @override
  Future<void> deleteMe({
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  }) {
    return _completeVoid(
      FakeApiCall(
        operation: 'deleteMe',
        method: 'DELETE',
        path: '/v1/me',
        idempotencyKey: _key(idempotencyKey, context),
        context: context,
      ),
    );
  }

  @override
  Future<Device> putDevice(
    String installationId,
    RegisterDeviceRequest request, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  }) {
    return _complete<Device>(
      FakeApiCall(
        operation: 'putDevice',
        method: 'PUT',
        path: '/v1/devices/$installationId',
        body: request,
        idempotencyKey: _key(idempotencyKey, context),
        context: context,
      ),
    );
  }

  @override
  Future<void> deleteDevice(
    String installationId, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  }) {
    return _completeVoid(
      FakeApiCall(
        operation: 'deleteDevice',
        method: 'DELETE',
        path: '/v1/devices/$installationId',
        idempotencyKey: _key(idempotencyKey, context),
        context: context,
      ),
    );
  }

  @override
  Future<Group> createGroup(
    CreateGroupRequest request, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  }) {
    return _complete<Group>(
      FakeApiCall(
        operation: 'createGroup',
        method: 'POST',
        path: '/v1/groups',
        body: request,
        idempotencyKey: _key(idempotencyKey, context),
        context: context,
      ),
    );
  }

  @override
  Future<Group> updateGroup(
    String groupId,
    UpdateGroupRequest request, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  }) {
    return _complete<Group>(
      FakeApiCall(
        operation: 'updateGroup',
        method: 'PATCH',
        path: '/v1/groups/$groupId',
        body: request,
        idempotencyKey: _key(idempotencyKey, context),
        context: context,
      ),
    );
  }

  @override
  Future<DeletedEntity> deleteGroup(
    String groupId,
    int baseVersion, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  }) {
    return _complete<DeletedEntity>(
      FakeApiCall(
        operation: 'deleteGroup',
        method: 'DELETE',
        path: '/v1/groups/$groupId',
        query: <String, dynamic>{'base_version': baseVersion},
        idempotencyKey: _key(idempotencyKey, context),
        context: context,
      ),
    );
  }

  @override
  Future<GroupMember> addGroupMember(
    String groupId,
    String userId, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  }) {
    return _complete<GroupMember>(
      FakeApiCall(
        operation: 'addGroupMember',
        method: 'POST',
        path: '/v1/groups/$groupId/members',
        body: <String, dynamic>{'user_id': userId},
        idempotencyKey: _key(idempotencyKey, context),
        context: context,
      ),
    );
  }

  @override
  Future<DeletedEntity> removeGroupMember(
    String groupId,
    String userId, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  }) {
    return _complete<DeletedEntity>(
      FakeApiCall(
        operation: 'removeGroupMember',
        method: 'DELETE',
        path: '/v1/groups/$groupId/members/$userId',
        idempotencyKey: _key(idempotencyKey, context),
        context: context,
      ),
    );
  }

  @override
  Future<GroupMember> setMyMuted(
    String groupId,
    bool muted, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  }) {
    return _complete<GroupMember>(
      FakeApiCall(
        operation: 'setMyMuted',
        method: 'PATCH',
        path: '/v1/groups/$groupId/members/me',
        body: <String, dynamic>{'muted': muted},
        idempotencyKey: _key(idempotencyKey, context),
        context: context,
      ),
    );
  }

  @override
  Future<InviteCreateResponse> createInvite(
    String groupId, {
    int? expiresInDays,
    int? maxUses,
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  }) {
    return _complete<InviteCreateResponse>(
      FakeApiCall(
        operation: 'createInvite',
        method: 'POST',
        path: '/v1/groups/$groupId/invites',
        body: InviteCreateRequest(
          expiresInDays: expiresInDays,
          maxUses: maxUses,
        ),
        idempotencyKey: _key(idempotencyKey, context),
        context: context,
      ),
    );
  }

  @override
  Future<InviteListResponse> listInvites(String groupId) {
    return _complete<InviteListResponse>(
      FakeApiCall(
        operation: 'listInvites',
        method: 'GET',
        path: '/v1/groups/$groupId/invites',
      ),
    );
  }

  @override
  Future<void> revokeInvite(
    String groupId,
    String inviteId, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  }) {
    return _completeVoid(
      FakeApiCall(
        operation: 'revokeInvite',
        method: 'DELETE',
        path: '/v1/groups/$groupId/invites/$inviteId',
        idempotencyKey: _key(idempotencyKey, context),
        context: context,
      ),
    );
  }

  @override
  Future<InvitePreview> previewInvite(String token) {
    return _complete<InvitePreview>(
      FakeApiCall(
        operation: 'previewInvite',
        method: 'GET',
        path: '/v1/invites/$token',
      ),
    );
  }

  @override
  Future<InviteAcceptResponse> acceptInvite(
    String token, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  }) {
    return _complete<InviteAcceptResponse>(
      FakeApiCall(
        operation: 'acceptInvite',
        method: 'POST',
        path: '/v1/invites/$token/accept',
        idempotencyKey: _key(idempotencyKey, context),
        context: context,
      ),
    );
  }

  @override
  Future<Expense> createExpense(
    CreateExpenseRequest request, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  }) {
    return _complete<Expense>(
      FakeApiCall(
        operation: 'createExpense',
        method: 'POST',
        path: '/v1/expenses',
        body: request,
        idempotencyKey: _key(idempotencyKey, context),
        context: context,
      ),
    );
  }

  @override
  Future<Expense> updateExpense(
    String expenseId,
    UpdateExpenseRequest request, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  }) {
    return _complete<Expense>(
      FakeApiCall(
        operation: 'updateExpense',
        method: 'PATCH',
        path: '/v1/expenses/$expenseId',
        body: request,
        idempotencyKey: _key(idempotencyKey, context),
        context: context,
      ),
    );
  }

  @override
  Future<DeletedEntity> deleteExpense(
    String expenseId,
    int baseVersion, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  }) {
    return _complete<DeletedEntity>(
      FakeApiCall(
        operation: 'deleteExpense',
        method: 'DELETE',
        path: '/v1/expenses/$expenseId',
        query: <String, dynamic>{'base_version': baseVersion},
        idempotencyKey: _key(idempotencyKey, context),
        context: context,
      ),
    );
  }

  @override
  Future<Settlement> createSettlement(
    CreateSettlementRequest request, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  }) {
    return _complete<Settlement>(
      FakeApiCall(
        operation: 'createSettlement',
        method: 'POST',
        path: '/v1/settlements',
        body: request,
        idempotencyKey: _key(idempotencyKey, context),
        context: context,
      ),
    );
  }

  @override
  Future<Settlement> updateSettlement(
    String settlementId,
    UpdateSettlementRequest request, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  }) {
    return _complete<Settlement>(
      FakeApiCall(
        operation: 'updateSettlement',
        method: 'PATCH',
        path: '/v1/settlements/$settlementId',
        body: request,
        idempotencyKey: _key(idempotencyKey, context),
        context: context,
      ),
    );
  }

  @override
  Future<DeletedEntity> deleteSettlement(
    String settlementId,
    int baseVersion, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  }) {
    return _complete<DeletedEntity>(
      FakeApiCall(
        operation: 'deleteSettlement',
        method: 'DELETE',
        path: '/v1/settlements/$settlementId',
        query: <String, dynamic>{'base_version': baseVersion},
        idempotencyKey: _key(idempotencyKey, context),
        context: context,
      ),
    );
  }

  @override
  Future<Comment> createComment(
    String expenseId,
    CreateCommentRequest request, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  }) {
    return _complete<Comment>(
      FakeApiCall(
        operation: 'createComment',
        method: 'POST',
        path: '/v1/expenses/$expenseId/comments',
        body: request,
        idempotencyKey: _key(idempotencyKey, context),
        context: context,
      ),
    );
  }

  @override
  Future<Comment> updateComment(
    String commentId,
    UpdateCommentRequest request, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  }) {
    return _complete<Comment>(
      FakeApiCall(
        operation: 'updateComment',
        method: 'PATCH',
        path: '/v1/comments/$commentId',
        body: request,
        idempotencyKey: _key(idempotencyKey, context),
        context: context,
      ),
    );
  }

  @override
  Future<DeletedEntity> deleteComment(
    String commentId,
    int baseVersion, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  }) {
    return _complete<DeletedEntity>(
      FakeApiCall(
        operation: 'deleteComment',
        method: 'DELETE',
        path: '/v1/comments/$commentId',
        query: <String, dynamic>{'base_version': baseVersion},
        idempotencyKey: _key(idempotencyKey, context),
        context: context,
      ),
    );
  }

  @override
  Future<SyncPullResponse> pullSync([int cursor = 0, int limit = 500]) {
    return _complete<SyncPullResponse>(
      FakeApiCall(
        operation: 'pullSync',
        method: 'GET',
        path: '/v1/sync',
        query: <String, dynamic>{'cursor': cursor, 'limit': limit},
      ),
    );
  }

  @override
  Future<BootstrapResponse> bootstrap() {
    return _complete<BootstrapResponse>(
      const FakeApiCall(
        operation: 'bootstrap',
        method: 'GET',
        path: '/v1/sync/bootstrap',
      ),
    );
  }

  @override
  Future<SnapshotResponse> groupSnapshot(String groupId) {
    return _complete<SnapshotResponse>(
      FakeApiCall(
        operation: 'groupSnapshot',
        method: 'GET',
        path: '/v1/groups/$groupId/snapshot',
      ),
    );
  }

  @override
  Future<ActivityListResponse> activity({
    String? groupId,
    String? expenseId,
    String? before,
    int? limit,
  }) {
    return _complete<ActivityListResponse>(
      FakeApiCall(
        operation: 'activity',
        method: 'GET',
        path: '/v1/activity',
        query: <String, dynamic>{
          'group_id': ?groupId,
          'expense_id': ?expenseId,
          'before': ?before,
          'limit': ?limit,
        },
      ),
    );
  }

  @override
  SseConnection watchSync() {
    _record(
      const FakeApiCall(
        operation: 'watchSync',
        method: 'GET',
        path: '/v1/sync/watch',
      ),
    );
    return sseConnection;
  }
}
