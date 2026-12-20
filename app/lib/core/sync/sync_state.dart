import 'package:flutter/foundation.dart';

/// High-level sync status surfaced by the status pill and sheet.
sealed class SyncStatus {
  /// Creates a sync status.
  const new();

  /// Idle with no active run or retry state.
  const factory idle() = SyncIdle;

  /// A push/pull run is currently executing.
  const factory syncing() = SyncSyncing;

  /// Connectivity or network transport is unavailable.
  const factory offline() = SyncOffline;

  /// A retryable server error occurred; [reason] is a stable message key.
  const factory retrying(String reason) = SyncRetrying;
}

/// Idle sync status.
@immutable
final class SyncIdle extends SyncStatus {
  /// Creates an idle status.
  const new();

  @override
  bool operator ==(Object other) => other is SyncIdle;

  @override
  int get hashCode => runtimeType.hashCode;

  @override
  String toString() => 'SyncStatus.idle()';
}

/// Active sync status.
@immutable
final class SyncSyncing extends SyncStatus {
  /// Creates a syncing status.
  const new();

  @override
  bool operator ==(Object other) => other is SyncSyncing;

  @override
  int get hashCode => runtimeType.hashCode;

  @override
  String toString() => 'SyncStatus.syncing()';
}

/// Offline sync status.
@immutable
final class SyncOffline extends SyncStatus {
  /// Creates an offline status.
  const new();

  @override
  bool operator ==(Object other) => other is SyncOffline;

  @override
  int get hashCode => runtimeType.hashCode;

  @override
  String toString() => 'SyncStatus.offline()';
}

/// Retrying sync status carrying a stable machine reason key.
@immutable
final class SyncRetrying extends SyncStatus {
  /// Creates a retrying status for [reason].
  const new(this.reason);

  /// Stable machine reason key, never user-facing copy.
  final String reason;

  @override
  bool operator ==(Object other) {
    return other is SyncRetrying && other.reason == reason;
  }

  @override
  int get hashCode => Object.hash(runtimeType, reason);

  @override
  String toString() => 'SyncStatus.retrying($reason)';
}

/// Immutable sync controller state.
@immutable
class SyncState {
  /// Creates a sync state.
  const new({
    this.status = const SyncStatus.idle(),
    this.pendingCount = 0,
    this.lastSyncedAt,
    this.bootstrapped = false,
  });

  /// Current high-level status.
  final SyncStatus status;

  /// Number of pending outbox rows.
  final int pendingCount;

  /// Timestamp of the last successful push-then-pull run, if any.
  final DateTime? lastSyncedAt;

  /// Whether initial bootstrap completed for the signed-in user.
  final bool bootstrapped;

  /// Returns a copy replacing the supplied fields.
  SyncState copyWith({
    SyncStatus? status,
    int? pendingCount,
    DateTime? lastSyncedAt,
    bool? bootstrapped,
  }) {
    return SyncState(
      status: status ?? this.status,
      pendingCount: pendingCount ?? this.pendingCount,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      bootstrapped: bootstrapped ?? this.bootstrapped,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is SyncState &&
        other.status == status &&
        other.pendingCount == pendingCount &&
        other.lastSyncedAt == lastSyncedAt &&
        other.bootstrapped == bootstrapped;
  }

  @override
  int get hashCode {
    return Object.hash(status, pendingCount, lastSyncedAt, bootstrapped);
  }
}
