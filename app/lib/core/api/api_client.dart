import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:teilo/core/api/dio_client.dart';
import 'package:teilo/core/api/failures.dart';
import 'package:teilo/core/api/idempotency_key.dart';
import 'package:teilo/core/api/models/models.dart';
import 'package:teilo/core/api/sse_connection.dart';

export 'failures.dart';
export 'idempotency_key.dart';
export 'models/models.dart';
export 'problem.dart';
export 'sse_connection.dart';
export 'token_provider.dart';

/// Typed client for every Teilo `/v1` endpoint.
abstract interface class ApiClient {
  /// Returns the caller's profile.
  Future<Profile> getMe();

  /// Replaces editable profile fields with a version check.
  Future<Profile> updateMe(
    UpdateMeRequest request, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  });

  /// Anonymises the caller's account and schedules identity deletion.
  Future<void> deleteMe({
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  });

  /// Registers or reassigns a device installation for push notifications.
  Future<Device> putDevice(
    String installationId,
    RegisterDeviceRequest request, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  });

  /// Unregisters a device installation owned by the caller.
  Future<void> deleteDevice(
    String installationId, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  });

  /// Creates a group with the caller as owner.
  Future<Group> createGroup(
    CreateGroupRequest request, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  });

  /// Replaces group settings with a version check.
  Future<Group> updateGroup(
    String groupId,
    UpdateGroupRequest request, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  });

  /// Soft deletes an empty group with a version check.
  Future<DeletedEntity> deleteGroup(
    String groupId,
    int baseVersion, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  });

  /// Adds a known connection to a group.
  Future<GroupMember> addGroupMember(
    String groupId,
    String userId, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  });

  /// Removes a member or leaves a group.
  Future<DeletedEntity> removeGroupMember(
    String groupId,
    String userId, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  });

  /// Sets whether the caller mutes notifications for a group.
  Future<GroupMember> setMyMuted(
    String groupId,
    bool muted, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  });

  /// Creates a multi-use invite link and returns its one-time token.
  Future<InviteCreateResponse> createInvite(
    String groupId, {
    int? expiresInDays,
    int? maxUses,
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  });

  /// Lists group invite metadata without tokens or hashes.
  Future<InviteListResponse> listInvites(String groupId);

  /// Revokes an invite link owned by the group.
  Future<void> revokeInvite(
    String groupId,
    String inviteId, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  });

  /// Previews an invite by token.
  Future<InvitePreview> previewInvite(String token);

  /// Accepts an invite by token.
  Future<InviteAcceptResponse> acceptInvite(
    String token, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  });

  /// Creates an expense with payers and splits.
  Future<Expense> createExpense(
    CreateExpenseRequest request, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  });

  /// Replaces an expense with a version check.
  Future<Expense> updateExpense(
    String expenseId,
    UpdateExpenseRequest request, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  });

  /// Soft deletes an expense with a version check.
  Future<DeletedEntity> deleteExpense(
    String expenseId,
    int baseVersion, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  });

  /// Records a settlement between two active group members.
  Future<Settlement> createSettlement(
    CreateSettlementRequest request, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  });

  /// Replaces a settlement with a version check.
  Future<Settlement> updateSettlement(
    String settlementId,
    UpdateSettlementRequest request, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  });

  /// Soft deletes a settlement with a version check.
  Future<DeletedEntity> deleteSettlement(
    String settlementId,
    int baseVersion, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  });

  /// Adds a plain-text comment to an expense.
  Future<Comment> createComment(
    String expenseId,
    CreateCommentRequest request, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  });

  /// Replaces an own comment body with a version check.
  Future<Comment> updateComment(
    String commentId,
    UpdateCommentRequest request, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  });

  /// Soft deletes an own comment with a version check.
  Future<DeletedEntity> deleteComment(
    String commentId,
    int baseVersion, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  });

  /// Pulls coalesced visible changes after [cursor].
  Future<SyncPullResponse> pullSync([int cursor = 0, int limit = 500]);

  /// Fetches the full consistent bootstrap snapshot.
  Future<BootstrapResponse> bootstrap();

  /// Fetches a consistent snapshot limited to one group.
  Future<SnapshotResponse> groupSnapshot(String groupId);

  /// Lists older activity history, optionally filtered.
  Future<ActivityListResponse> activity({
    String? groupId,
    String? expenseId,
    String? before,
    int? limit,
  });

  /// Returns the SSE cursor stream connection (not yet started).
  SseConnection watchSync();
}

/// Dio-backed [ApiClient] implementation.
class DioApiClient implements ApiClient {
  /// Creates an API client over [client].
  new(DioClient client, {SseConnection Function()? watchSyncFactory})
    : _client = client,
      _watchSyncFactory =
          watchSyncFactory ??
          (() => DioSseConnection(
            dio: client.dio,
            clock: client.clock,
            timers: client.timers,
          ));

  final DioClient _client;
  final SseConnection Function() _watchSyncFactory;

  Dio get _dio => _client.dio;

  @override
  Future<Profile> getMe() async {
    final response = await _request('GET', '/v1/me');
    return Profile.fromJson(_asMap(response.data));
  }

  @override
  Future<Profile> updateMe(
    UpdateMeRequest request, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  }) async {
    final response = await _request(
      'PATCH',
      '/v1/me',
      data: request.toJson(),
      headers: _mutationHeaders(idempotencyKey, context),
    );
    return Profile.fromJson(_asMap(response.data));
  }

  @override
  Future<void> deleteMe({
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  }) async {
    await _request(
      'DELETE',
      '/v1/me',
      headers: _mutationHeaders(idempotencyKey, context),
    );
  }

  @override
  Future<Device> putDevice(
    String installationId,
    RegisterDeviceRequest request, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  }) async {
    final response = await _request(
      'PUT',
      '/v1/devices/${_segment(installationId)}',
      data: request.toJson(),
      headers: _mutationHeaders(idempotencyKey, context),
    );
    return Device.fromJson(_asMap(response.data));
  }

  @override
  Future<void> deleteDevice(
    String installationId, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  }) async {
    await _request(
      'DELETE',
      '/v1/devices/${_segment(installationId)}',
      headers: _mutationHeaders(idempotencyKey, context),
    );
  }

  @override
  Future<Group> createGroup(
    CreateGroupRequest request, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  }) async {
    final response = await _request(
      'POST',
      '/v1/groups',
      data: request.toJson(),
      headers: _mutationHeaders(idempotencyKey, context),
    );
    return Group.fromJson(_asMap(response.data));
  }

  @override
  Future<Group> updateGroup(
    String groupId,
    UpdateGroupRequest request, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  }) async {
    final response = await _request(
      'PATCH',
      '/v1/groups/${_segment(groupId)}',
      data: request.toJson(),
      headers: _mutationHeaders(idempotencyKey, context),
    );
    return Group.fromJson(_asMap(response.data));
  }

  @override
  Future<DeletedEntity> deleteGroup(
    String groupId,
    int baseVersion, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  }) async {
    final response = await _request(
      'DELETE',
      '/v1/groups/${_segment(groupId)}',
      queryParameters: <String, dynamic>{'base_version': baseVersion},
      headers: _mutationHeaders(idempotencyKey, context),
    );
    return DeletedEntity.fromJson(_asMap(response.data));
  }

  @override
  Future<GroupMember> addGroupMember(
    String groupId,
    String userId, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  }) async {
    final response = await _request(
      'POST',
      '/v1/groups/${_segment(groupId)}/members',
      data: AddGroupMemberRequest(userId: userId).toJson(),
      headers: _mutationHeaders(idempotencyKey, context),
    );
    return GroupMember.fromJson(_asMap(response.data));
  }

  @override
  Future<DeletedEntity> removeGroupMember(
    String groupId,
    String userId, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  }) async {
    final response = await _request(
      'DELETE',
      '/v1/groups/${_segment(groupId)}/members/${_segment(userId)}',
      headers: _mutationHeaders(idempotencyKey, context),
    );
    return DeletedEntity.fromJson(_asMap(response.data));
  }

  @override
  Future<GroupMember> setMyMuted(
    String groupId,
    bool muted, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  }) async {
    final response = await _request(
      'PATCH',
      '/v1/groups/${_segment(groupId)}/members/me',
      data: UpdateMyMembershipRequest(muted: muted).toJson(),
      headers: _mutationHeaders(idempotencyKey, context),
    );
    return GroupMember.fromJson(_asMap(response.data));
  }

  @override
  Future<InviteCreateResponse> createInvite(
    String groupId, {
    int? expiresInDays,
    int? maxUses,
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  }) async {
    final response = await _request(
      'POST',
      '/v1/groups/${_segment(groupId)}/invites',
      data: InviteCreateRequest(
        expiresInDays: expiresInDays,
        maxUses: maxUses,
      ).toJson(),
      headers: _mutationHeaders(idempotencyKey, context),
    );
    return InviteCreateResponse.fromJson(_asMap(response.data));
  }

  @override
  Future<InviteListResponse> listInvites(String groupId) async {
    final response = await _request(
      'GET',
      '/v1/groups/${_segment(groupId)}/invites',
    );
    return InviteListResponse.fromJson(_asMap(response.data));
  }

  @override
  Future<void> revokeInvite(
    String groupId,
    String inviteId, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  }) async {
    await _request(
      'DELETE',
      '/v1/groups/${_segment(groupId)}/invites/${_segment(inviteId)}',
      headers: _mutationHeaders(idempotencyKey, context),
    );
  }

  @override
  Future<InvitePreview> previewInvite(String token) async {
    final response = await _request('GET', '/v1/invites/${_segment(token)}');
    return InvitePreview.fromJson(_asMap(response.data));
  }

  @override
  Future<InviteAcceptResponse> acceptInvite(
    String token, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  }) async {
    final response = await _request(
      'POST',
      '/v1/invites/${_segment(token)}/accept',
      headers: _mutationHeaders(idempotencyKey, context),
    );
    return InviteAcceptResponse.fromJson(_asMap(response.data));
  }

  @override
  Future<Expense> createExpense(
    CreateExpenseRequest request, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  }) async {
    final response = await _request(
      'POST',
      '/v1/expenses',
      data: request.toJson(),
      headers: _mutationHeaders(idempotencyKey, context),
    );
    return Expense.fromJson(_asMap(response.data));
  }

  @override
  Future<Expense> updateExpense(
    String expenseId,
    UpdateExpenseRequest request, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  }) async {
    final response = await _request(
      'PATCH',
      '/v1/expenses/${_segment(expenseId)}',
      data: request.toJson(),
      headers: _mutationHeaders(idempotencyKey, context),
    );
    return Expense.fromJson(_asMap(response.data));
  }

  @override
  Future<DeletedEntity> deleteExpense(
    String expenseId,
    int baseVersion, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  }) async {
    final response = await _request(
      'DELETE',
      '/v1/expenses/${_segment(expenseId)}',
      queryParameters: <String, dynamic>{'base_version': baseVersion},
      headers: _mutationHeaders(idempotencyKey, context),
    );
    return DeletedEntity.fromJson(_asMap(response.data));
  }

  @override
  Future<Settlement> createSettlement(
    CreateSettlementRequest request, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  }) async {
    final response = await _request(
      'POST',
      '/v1/settlements',
      data: request.toJson(),
      headers: _mutationHeaders(idempotencyKey, context),
    );
    return Settlement.fromJson(_asMap(response.data));
  }

  @override
  Future<Settlement> updateSettlement(
    String settlementId,
    UpdateSettlementRequest request, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  }) async {
    final response = await _request(
      'PATCH',
      '/v1/settlements/${_segment(settlementId)}',
      data: request.toJson(),
      headers: _mutationHeaders(idempotencyKey, context),
    );
    return Settlement.fromJson(_asMap(response.data));
  }

  @override
  Future<DeletedEntity> deleteSettlement(
    String settlementId,
    int baseVersion, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  }) async {
    final response = await _request(
      'DELETE',
      '/v1/settlements/${_segment(settlementId)}',
      queryParameters: <String, dynamic>{'base_version': baseVersion},
      headers: _mutationHeaders(idempotencyKey, context),
    );
    return DeletedEntity.fromJson(_asMap(response.data));
  }

  @override
  Future<Comment> createComment(
    String expenseId,
    CreateCommentRequest request, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  }) async {
    final response = await _request(
      'POST',
      '/v1/expenses/${_segment(expenseId)}/comments',
      data: request.toJson(),
      headers: _mutationHeaders(idempotencyKey, context),
    );
    return Comment.fromJson(_asMap(response.data));
  }

  @override
  Future<Comment> updateComment(
    String commentId,
    UpdateCommentRequest request, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  }) async {
    final response = await _request(
      'PATCH',
      '/v1/comments/${_segment(commentId)}',
      data: request.toJson(),
      headers: _mutationHeaders(idempotencyKey, context),
    );
    return Comment.fromJson(_asMap(response.data));
  }

  @override
  Future<DeletedEntity> deleteComment(
    String commentId,
    int baseVersion, {
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  }) async {
    final response = await _request(
      'DELETE',
      '/v1/comments/${_segment(commentId)}',
      queryParameters: <String, dynamic>{'base_version': baseVersion},
      headers: _mutationHeaders(idempotencyKey, context),
    );
    return DeletedEntity.fromJson(_asMap(response.data));
  }

  @override
  Future<SyncPullResponse> pullSync([int cursor = 0, int limit = 500]) async {
    final response = await _request(
      'GET',
      '/v1/sync',
      queryParameters: <String, dynamic>{'cursor': cursor, 'limit': limit},
    );
    return SyncPullResponse.fromJson(_asMap(response.data));
  }

  @override
  Future<BootstrapResponse> bootstrap() async {
    final response = await _request('GET', '/v1/sync/bootstrap');
    return BootstrapResponse.fromJson(_asMap(response.data));
  }

  @override
  Future<SnapshotResponse> groupSnapshot(String groupId) async {
    final response = await _request(
      'GET',
      '/v1/groups/${_segment(groupId)}/snapshot',
    );
    return SnapshotResponse.fromJson(_asMap(response.data));
  }

  @override
  Future<ActivityListResponse> activity({
    String? groupId,
    String? expenseId,
    String? before,
    int? limit,
  }) async {
    final query = <String, dynamic>{
      'group_id': ?groupId,
      'expense_id': ?expenseId,
      'before': ?before,
      'limit': ?limit,
    };
    final response = await _request(
      'GET',
      '/v1/activity',
      queryParameters: query.isEmpty ? null : query,
    );
    return ActivityListResponse.fromJson(_asMap(response.data));
  }

  @override
  SseConnection watchSync() => _watchSyncFactory();

  Future<Response<dynamic>> _request(
    String method,
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Map<String, dynamic>? headers,
  }) async {
    try {
      return await _dio.request<dynamic>(
        path,
        data: data,
        queryParameters: queryParameters,
        options: Options(
          method: method,
          headers: headers,
          contentType: data == null ? null : Headers.jsonContentType,
        ),
      );
    } on DioException catch (error) {
      throw mapDioException(error);
    }
  }

  Map<String, dynamic> _mutationHeaders(
    IdempotencyKey? idempotencyKey,
    MutationContext? context,
  ) {
    return <String, dynamic>{
      'Idempotency-Key': resolveIdempotencyKey(
        idempotencyKey: idempotencyKey,
        context: context,
      ),
    };
  }

  String _segment(String value) => Uri.encodeComponent(value);

  Map<String, dynamic> _asMap(Object? data) {
    if (data is Map<String, dynamic>) {
      return data;
    }
    if (data is Map) {
      return Map<String, dynamic>.from(data);
    }
    if (data is String && data.isNotEmpty) {
      final decoded = jsonDecode(data);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
    }
    throw const UnknownFailure();
  }
}
