import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:teilo/core/api/models/accounts.dart';
import 'package:teilo/core/api/models/activity.dart';
import 'package:teilo/core/api/models/expenses.dart';
import 'package:teilo/core/api/models/groups.dart';

part 'sync.freezed.dart';
part 'sync.g.dart';

/// Coalesced visible change-log row returned by cursor sync.
@freezed
abstract class SyncChange with _$SyncChange {
  /// Creates a sync change.
  const factory({
    required int seq,
    required String type,
    required String id,
    @JsonKey(name: 'group_id') required String groupId,
    required String op,
    required int version,
    Map<String, dynamic>? data,
  }) = _SyncChange;

  /// Parses a sync change from JSON.
  factory fromJson(Map<String, dynamic> json) => _$SyncChangeFromJson(json);
}

/// Response batch from pulling changes since a cursor.
@freezed
abstract class SyncPullResponse with _$SyncPullResponse {
  /// Creates a sync pull response.
  const factory({
    required int cursor,
    @JsonKey(name: 'has_more') required bool hasMore,
    required List<SyncChange> changes,
  }) = _SyncPullResponse;

  /// Parses a sync pull response from JSON.
  factory fromJson(Map<String, dynamic> json) =>
      _$SyncPullResponseFromJson(json);
}

/// Consistent full snapshot of the caller's groups and synced entities.
@freezed
abstract class BootstrapResponse with _$BootstrapResponse {
  /// Creates a bootstrap response.
  const factory({
    required int cursor,
    required Profile me,
    required List<GroupWithMemberships> groups,
    required List<PublicProfile> profiles,
    required List<Expense> expenses,
    required List<Settlement> settlements,
    required List<Comment> comments,
    required List<Activity> activity,
  }) = _BootstrapResponse;

  /// Parses a bootstrap response from JSON.
  factory fromJson(Map<String, dynamic> json) =>
      _$BootstrapResponseFromJson(json);
}

/// Consistent snapshot limited to one group.
@freezed
abstract class SnapshotResponse with _$SnapshotResponse {
  /// Creates a group snapshot response.
  const factory({
    required int cursor,
    required GroupWithMemberships group,
    required List<PublicProfile> profiles,
    required List<Expense> expenses,
    required List<Settlement> settlements,
    required List<Comment> comments,
    required List<Activity> activity,
  }) = _SnapshotResponse;

  /// Parses a group snapshot response from JSON.
  factory fromJson(Map<String, dynamic> json) =>
      _$SnapshotResponseFromJson(json);
}
