/// Typed notice events and conflict-resolution vocabulary.
///
/// Core sync code never produces user-facing English copy; it emits these
/// typed values and the UI formats them through ARB.
library;

import 'package:flutter/foundation.dart' show immutable;

/// Typed notice event rendered by the UI.
///
/// Events carry only identifiers and machine metadata. Actor display names are
/// resolved locally by the UI from the profiles table when needed.
sealed class NoticeEvent {
  /// Base constructor for typed notice events.
  const new();

  /// A local edit was rejected by a server version conflict (409).
  const factory conflict({
    required String entityType,
    String? actorUserId,
    int? currentVersion,
    bool? currentDeleted,
    String? groupId,
    String? entityId,
    String? problemCode,
  }) = ConflictNotice;

  /// A local edit failed server validation (400/413/422).
  const factory validationRejected({
    required String entityType,
    String? groupId,
    String? entityId,
    String? problemCode,
  }) = ValidationRejectedNotice;

  /// The caller lacks permission for a local edit (403).
  const factory forbidden({
    required String entityType,
    String? groupId,
    String? entityId,
  }) = ForbiddenNotice;

  /// A local create collided with an existing server entity (409).
  const factory alreadyExists({
    required String entityType,
    String? groupId,
    String? entityId,
  }) = AlreadyExistsNotice;

  /// A non-membership not-found rejection (404 not_found).
  const factory notFound({
    required String entityType,
    String? groupId,
    String? entityId,
    String? code,
  }) = NotFoundNotice;

  /// The caller is no longer an active member of [groupId].
  const factory leftGroup({
    required String groupId,
    String? entityType,
    String? entityId,
  }) = LeftGroupNotice;

  /// The caller left [groupName] locally and should see a confirmation notice.
  const factory groupLeft({
    required String groupId,
    required String groupName,
  }) = GroupLeftNotice;

  /// The caller deleted [groupName] locally and should see a confirmation.
  const factory groupDeleted({
    required String groupId,
    required String groupName,
  }) = GroupDeletedNotice;

  /// Local state was replaced from the server after a cursor reset.
  const factory refreshFromServer() = RefreshFromServerNotice;

  /// The server address was saved while signed out.
  const factory serverSaved() = ServerSavedNotice;

  /// The server was changed from a signed-in account and local data wiped.
  const factory serverChanged() = ServerChangedNotice;

  /// A sign-up confirmation email was resent to [email].
  const factory confirmationEmailResent({required String email}) =
      ConfirmationEmailResentNotice;

  /// The caller's profile was saved locally and queued for sync.
  const factory profileSaved() = ProfileSavedNotice;

  /// The caller's account was deleted and local data was wiped.
  const factory accountDeleted() = AccountDeletedNotice;

  /// Deleting the caller's account failed; local session and data remain.
  const factory accountDeleteFailed({bool offline}) = AccountDeleteFailedNotice;

  /// A manual sync failed; local changes remain safe on the device.
  const factory syncFailed() = SyncFailedNotice;

  /// Signing out failed; the session and local data remain intact.
  const factory signOutFailed() = SignOutFailedNotice;

  /// The caller signed out and explicitly discarded unsynced changes.
  const factory signedOutDiscarded() = SignedOutDiscardedNotice;

  /// A notification target is unknown, expired or no longer accessible.
  const factory notificationTargetUnavailable() =
      NotificationTargetUnavailableNotice;
}

/// Version-conflict notice carrying actor and version metadata only.
@immutable
final class ConflictNotice extends NoticeEvent {
  /// Creates a conflict notice.
  const new({
    required this.entityType,
    this.actorUserId,
    this.currentVersion,
    this.currentDeleted,
    this.groupId,
    this.entityId,
    this.problemCode,
  });

  /// Entity type affected by the rejected edit.
  final String entityType;

  /// Pseudonymous actor id from the conflict problem, when provided.
  final String? actorUserId;

  /// Current server version from the conflict, when provided.
  final int? currentVersion;

  /// Whether the entity is currently soft deleted, when provided.
  final bool? currentDeleted;

  /// Owning group id, when the entity is group scoped.
  final String? groupId;

  /// Affected entity id.
  final String? entityId;

  /// Stable server problem code, when provided (for example
  /// `group_not_empty` or `balance_not_zero`).
  final String? problemCode;

  @override
  bool operator ==(Object other) {
    return other is ConflictNotice &&
        other.entityType == entityType &&
        other.actorUserId == actorUserId &&
        other.currentVersion == currentVersion &&
        other.currentDeleted == currentDeleted &&
        other.groupId == groupId &&
        other.entityId == entityId &&
        other.problemCode == problemCode;
  }

  @override
  int get hashCode => Object.hash(
    runtimeType,
    entityType,
    actorUserId,
    currentVersion,
    currentDeleted,
    groupId,
    entityId,
    problemCode,
  );
}

/// Server validation rejection notice.
@immutable
final class ValidationRejectedNotice extends NoticeEvent {
  /// Creates a validation-rejected notice.
  const new({
    required this.entityType,
    this.groupId,
    this.entityId,
    this.problemCode,
  });

  /// Entity type affected by the rejected edit.
  final String entityType;

  /// Owning group id, when the entity is group scoped.
  final String? groupId;

  /// Affected entity id.
  final String? entityId;

  /// Stable server problem code, when provided (for example
  /// `group_currency_locked` or `validation_error`).
  final String? problemCode;

  @override
  bool operator ==(Object other) {
    return other is ValidationRejectedNotice &&
        other.entityType == entityType &&
        other.groupId == groupId &&
        other.entityId == entityId &&
        other.problemCode == problemCode;
  }

  @override
  int get hashCode =>
      Object.hash(runtimeType, entityType, groupId, entityId, problemCode);
}

/// Permission-denied notice.
@immutable
final class ForbiddenNotice extends NoticeEvent {
  /// Creates a forbidden notice.
  const new({required this.entityType, this.groupId, this.entityId});

  /// Entity type of the rejected edit.
  final String entityType;

  /// Owning group id, when the entity is group scoped.
  final String? groupId;

  /// Affected entity id.
  final String? entityId;

  @override
  bool operator ==(Object other) {
    return other is ForbiddenNotice &&
        other.entityType == entityType &&
        other.groupId == groupId &&
        other.entityId == entityId;
  }

  @override
  int get hashCode => Object.hash(runtimeType, entityType, groupId, entityId);
}

/// Already-exists notice.
@immutable
final class AlreadyExistsNotice extends NoticeEvent {
  /// Creates an already-exists notice.
  const new({required this.entityType, this.groupId, this.entityId});

  /// Entity type of the rejected create.
  final String entityType;

  /// Owning group id, when the entity is group scoped.
  final String? groupId;

  /// Affected entity id.
  final String? entityId;

  @override
  bool operator ==(Object other) {
    return other is AlreadyExistsNotice &&
        other.entityType == entityType &&
        other.groupId == groupId &&
        other.entityId == entityId;
  }

  @override
  int get hashCode => Object.hash(runtimeType, entityType, groupId, entityId);
}

/// Non-membership not-found rejection notice.
@immutable
final class NotFoundNotice extends NoticeEvent {
  /// Creates a non-membership not-found notice.
  const new({required this.entityType, this.groupId, this.entityId, this.code});

  /// Entity type of the rejected edit.
  final String entityType;

  /// Owning group id, when the entity is group scoped.
  final String? groupId;

  /// Affected entity id.
  final String? entityId;

  /// Stable server problem code, when provided.
  final String? code;

  @override
  bool operator ==(Object other) {
    return other is NotFoundNotice &&
        other.entityType == entityType &&
        other.groupId == groupId &&
        other.entityId == entityId &&
        other.code == code;
  }

  @override
  int get hashCode =>
      Object.hash(runtimeType, entityType, groupId, entityId, code);
}

/// Membership rejection notice for a group the caller has left.
@immutable
final class LeftGroupNotice extends NoticeEvent {
  /// Creates a left-group notice.
  const new({required this.groupId, this.entityType, this.entityId});

  /// Group the caller is no longer an active member of.
  final String groupId;

  /// Entity type of the rejected edit, when one caused the notice.
  final String? entityType;

  /// Entity id of the rejected edit, when one caused the notice.
  final String? entityId;

  @override
  bool operator ==(Object other) {
    return other is LeftGroupNotice &&
        other.groupId == groupId &&
        other.entityType == entityType &&
        other.entityId == entityId;
  }

  @override
  int get hashCode => Object.hash(runtimeType, groupId, entityType, entityId);
}

/// The caller left [groupName] locally.
@immutable
final class GroupLeftNotice extends NoticeEvent {
  /// Creates a local group-left notice.
  const new({required this.groupId, required this.groupName});

  /// Group identifier.
  final String groupId;

  /// Group display name for the confirmation notice.
  final String groupName;

  @override
  bool operator ==(Object other) {
    return other is GroupLeftNotice &&
        other.groupId == groupId &&
        other.groupName == groupName;
  }

  @override
  int get hashCode => Object.hash(runtimeType, groupId, groupName);
}

/// The caller deleted [groupName] locally.
@immutable
final class GroupDeletedNotice extends NoticeEvent {
  /// Creates a local group-deleted notice.
  const new({required this.groupId, required this.groupName});

  /// Group identifier.
  final String groupId;

  /// Group display name for the confirmation notice.
  final String groupName;

  @override
  bool operator ==(Object other) {
    return other is GroupDeletedNotice &&
        other.groupId == groupId &&
        other.groupName == groupName;
  }

  @override
  int get hashCode => Object.hash(runtimeType, groupId, groupName);
}

/// State was refreshed from the server after a cursor reset.
@immutable
final class RefreshFromServerNotice extends NoticeEvent {
  /// Creates a refresh-from-server notice.
  const new();

  @override
  bool operator ==(Object other) => other is RefreshFromServerNotice;

  @override
  int get hashCode => runtimeType.hashCode;
}

/// The configured server address was saved while signed out.
@immutable
final class ServerSavedNotice extends NoticeEvent {
  /// Creates a server-saved notice.
  const new();

  @override
  bool operator ==(Object other) => other is ServerSavedNotice;

  @override
  int get hashCode => runtimeType.hashCode;
}

/// The server was changed from a signed-in account.
@immutable
final class ServerChangedNotice extends NoticeEvent {
  /// Creates a server-changed notice.
  const new();

  @override
  bool operator ==(Object other) => other is ServerChangedNotice;

  @override
  int get hashCode => runtimeType.hashCode;
}

/// A sign-up confirmation email was sent again.
///
/// The recipient address is kept only for rendering the localised notice and
/// is redacted from [toString].
@immutable
final class ConfirmationEmailResentNotice extends NoticeEvent {
  /// Creates a confirmation-email-resent notice for [email].
  const new({required this.email});

  /// Recipient email address.
  final String email;

  @override
  bool operator ==(Object other) {
    return other is ConfirmationEmailResentNotice && other.email == email;
  }

  @override
  int get hashCode => Object.hash(runtimeType, email);

  @override
  String toString() => 'ConfirmationEmailResentNotice(email: <redacted>)';
}

/// The caller's profile was saved locally.
@immutable
final class ProfileSavedNotice extends NoticeEvent {
  /// Creates a profile-saved notice.
  const new();

  @override
  bool operator ==(Object other) => other is ProfileSavedNotice;

  @override
  int get hashCode => runtimeType.hashCode;
}

/// The caller's account was deleted and local data wiped.
@immutable
final class AccountDeletedNotice extends NoticeEvent {
  /// Creates an account-deleted notice.
  const new();

  @override
  bool operator ==(Object other) => other is AccountDeletedNotice;

  @override
  int get hashCode => runtimeType.hashCode;
}

/// Deleting the caller's account failed.
@immutable
final class AccountDeleteFailedNotice extends NoticeEvent {
  /// Creates an account-delete-failed notice.
  const new({this.offline = false});

  /// Whether the failure was caused by an offline or timed-out transport.
  final bool offline;

  @override
  bool operator ==(Object other) {
    return other is AccountDeleteFailedNotice && other.offline == offline;
  }

  @override
  int get hashCode => Object.hash(runtimeType, offline);
}

/// A manual sync attempt failed while local changes stay safe on the device.
@immutable
final class SyncFailedNotice extends NoticeEvent {
  /// Creates a sync-failed notice.
  const new();

  @override
  bool operator ==(Object other) => other is SyncFailedNotice;

  @override
  int get hashCode => runtimeType.hashCode;
}

/// Sign-out or local wipe failed while the session and data remain intact.
@immutable
final class SignOutFailedNotice extends NoticeEvent {
  /// Creates a sign-out-failed notice.
  const new();

  @override
  bool operator ==(Object other) => other is SignOutFailedNotice;

  @override
  int get hashCode => runtimeType.hashCode;
}

/// A notification deep-link target could not be resolved locally.
@immutable
final class NotificationTargetUnavailableNotice extends NoticeEvent {
  /// Creates a notification-target-unavailable notice.
  const new();

  @override
  bool operator ==(Object other) =>
      other is NotificationTargetUnavailableNotice;

  @override
  int get hashCode => runtimeType.hashCode;
}

/// The caller signed out and discarded unsynced changes.
@immutable
final class SignedOutDiscardedNotice extends NoticeEvent {
  /// Creates a signed-out-discarded notice.
  const new();

  @override
  bool operator ==(Object other) => other is SignedOutDiscardedNotice;

  @override
  int get hashCode => runtimeType.hashCode;
}

/// Queued typed notices with at most one visible [current] event.
class NoticeState {
  /// Creates a notice state.
  const new({this.current, this.queue = const <NoticeEvent>[]});

  /// Currently displayed notice, if any.
  final NoticeEvent? current;

  /// Notices waiting behind [current], oldest first.
  final List<NoticeEvent> queue;

  /// Whether there is no current or queued notice.
  bool get isEmpty => current == null && queue.isEmpty;

  /// Adds [event] as current when empty, otherwise appends it to the queue.
  NoticeState enqueue(NoticeEvent event) {
    final active = current;
    if (active == null) {
      return NoticeState(current: event, queue: queue);
    }
    return NoticeState(current: active, queue: <NoticeEvent>[...queue, event]);
  }

  /// Dismisses [current] and promotes the next queued notice, if any.
  NoticeState dismiss() {
    if (queue.isEmpty) {
      return const NoticeState();
    }
    return NoticeState(current: queue.first, queue: queue.sublist(1));
  }
}

/// High-level kind of a rejected outbox mutation.
enum RejectionKind {
  /// Version conflict (409 conflict_version).
  conflict,

  /// Semantic validation rejection (400/413/422).
  validationRejected,

  /// Permission denied (403).
  forbidden,

  /// Create collision (409 already_exists).
  alreadyExists,

  /// Non-membership not-found rejection (404 not_found).
  notFound,

  /// Membership no longer valid (404 not_member).
  membership,
}

/// How the engine must restore server state after dropping rejected rows.
enum RestoreTarget {
  /// No server-state restore is required.
  none,

  /// Refresh the affected group snapshot.
  groupSnapshot,

  /// Refresh the caller's profile via getMe.
  profile,

  /// Mark the caller left in the group locally.
  markGroupLeft,
}

/// Pure rejection decision returned by `onRejection`.
class RejectionDecision {
  /// Creates a rejection decision.
  const new({
    required this.kind,
    required this.notice,
    required this.restore,
    required this.dropGroupRows,
  });

  /// Rejection classification.
  final RejectionKind kind;

  /// Typed notice to emit.
  final NoticeEvent notice;

  /// Server-state restoration strategy.
  final RestoreTarget restore;

  /// Whether every pending outbox row for the row's group must be dropped.
  final bool dropGroupRows;
}
