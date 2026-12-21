import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:teilo/core/api/api.dart';
import 'package:teilo/core/database/app_database.dart'
    show AppDatabase, GroupMembersCompanion;
import 'package:teilo/core/database/providers.dart';
import 'package:teilo/core/push/push_permission_gate.dart';
import 'package:teilo/core/sync/sync_controller.dart';

/// Base failure for invite preview and accept flows.
///
/// Subclasses carry no token, group name, inviter or member data so expired
/// and invalid links can render generic error screens without leaking data.
sealed class InviteFlowException implements Exception {
  /// Creates an invite flow failure.
  const new();
}

/// The invite has expired, was revoked or reached its maximum uses.
final class InviteExpiredException extends InviteFlowException {
  /// Creates a generic expired invite failure.
  const new();

  @override
  String toString() => 'InviteExpiredException()';
}

/// The invite token is unknown, malformed or no longer available.
final class InviteInvalidException extends InviteFlowException {
  /// Creates a generic invalid invite failure.
  const new();

  @override
  String toString() => 'InviteInvalidException()';
}

/// The invite request failed offline, timed out or on the server.
final class InviteNetworkException extends InviteFlowException {
  /// Creates a retryable invite network failure.
  const new({this.offline = false});

  /// Whether the failure was an offline or timeout transport failure.
  final bool offline;

  @override
  String toString() => 'InviteNetworkException(offline: $offline)';
}

/// The group has reached its member limit and cannot accept the invite.
final class InviteMemberLimitException extends InviteFlowException {
  /// Creates a member-limit failure.
  const new();

  @override
  String toString() => 'InviteMemberLimitException()';
}

const Set<String> _expiredInviteCodes = <String>{
  'invite_expired',
  'invite_exhausted',
  'invite_revoked',
  'revoked',
};

/// Maps a typed API failure from preview/accept to an invite flow failure.
///
/// Expired, exhausted and revoked variants (410 and 404 problem codes) map to
/// the generic expired failure with no data; `not_found` and other client-side
/// rejections map to the generic invalid failure; transient transport/server
/// failures remain retryable network failures; `member_limit_reached` on
/// accept keeps the preview open with a typed notice.
InviteFlowException mapInviteFailure(ApiFailure failure) {
  String? code;
  if (failure is NotFoundFailure) {
    code = failure.code;
  } else if (failure is ConflictFailure) {
    code = failure.problem.code;
  } else if (failure is ValidationFailure) {
    code = failure.problem.code;
  }
  if (code != null && _expiredInviteCodes.contains(code)) {
    return const InviteExpiredException();
  }
  if (code == 'member_limit_reached') {
    return const InviteMemberLimitException();
  }
  if (failure is NotFoundFailure ||
      failure is ForbiddenFailure ||
      failure is ValidationFailure ||
      failure is AlreadyExistsFailure) {
    return const InviteInvalidException();
  }
  if (failure is NetworkFailure || failure is TimeoutFailure) {
    return const InviteNetworkException(offline: true);
  }
  return const InviteNetworkException();
}

/// Invite preview and accept operations for deep-link joining.
///
/// This is the only repository that calls `previewInvite`/`acceptInvite`.
/// Accepting an invite caches the returned membership row but never creates a
/// `local_invites` row or an outbox mutation: only links created on this
/// device belong in `local_invites`, and invite acceptance is a direct server
/// command followed by a snapshot refresh for unknown groups.
class InviteFlowRepository {
  /// Creates a repository over the typed API client and local database.
  new({required this._api, required this._db, this._permissionGate});

  final ApiClient _api;
  final AppDatabase _db;
  final PushPermissionGate? _permissionGate;
  String? _acceptKey;
  String? _acceptToken;

  /// Fetches the authenticated preview for [token].
  ///
  /// Throws [InviteExpiredException] for expired/revoked/exhausted invites,
  /// [InviteInvalidException] for unknown links, and
  /// [InviteNetworkException] for transient failures.
  Future<InvitePreview> preview(String token) async {
    try {
      return await _api.previewInvite(token);
    } on ApiFailure catch (failure) {
      throw mapInviteFailure(failure);
    }
  }

  /// Accepts the invite [token] and caches the returned membership locally.
  ///
  /// Retries for the same token reuse the attempt's idempotency key so a
  /// timeout after server commit can safely be retried; a different token or a
  /// completed/terminal attempt starts a fresh key.
  Future<InviteAcceptResponse> accept(String token) async {
    final key = _idempotencyKeyFor(token);
    try {
      final accepted = await _api.acceptInvite(
        token,
        context: MutationContext(idempotencyKey: key),
      );
      await _persistMembership(accepted.membership);
      _clearAcceptKey();
      unawaited(_permissionGate?.maybeRequestAfterFirstGroup());
      return accepted;
    } on ApiFailure catch (failure) {
      final mapped = mapInviteFailure(failure);
      if (mapped is! InviteNetworkException) {
        _clearAcceptKey();
      }
      throw mapped;
    }
  }

  String _idempotencyKeyFor(String token) {
    final existing = _acceptKey;
    if (existing == null || _acceptToken != token) {
      _acceptToken = token;
      final key = generateIdempotencyKey();
      _acceptKey = key;
      return key;
    }
    return existing;
  }

  void _clearAcceptKey() {
    _acceptKey = null;
    _acceptToken = null;
  }

  Future<void> _persistMembership(GroupMember membership) {
    return _db.groupMembersDao.upsertMember(
      GroupMembersCompanion.insert(
        groupId: membership.groupId,
        userId: membership.userId,
        role: membership.role,
        muted: Value(membership.muted),
        joinedAt: membership.joinedAt,
        leftAt: Value(membership.leftAt),
        serverVersion: membership.version,
        updatedAt: membership.updatedAt,
      ),
    );
  }
}

/// Provides the invite flow repository for the signed-in session.
final Provider<InviteFlowRepository> inviteFlowRepositoryProvider =
    Provider.autoDispose<InviteFlowRepository>((ref) {
      return InviteFlowRepository(
        api: ref.watch(syncApiClientProvider),
        db: ref.watch(appDatabaseProvider),
        permissionGate: ref.watch(pushPermissionGateProvider),
      );
    });
