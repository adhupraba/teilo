import 'package:freezed_annotation/freezed_annotation.dart';

part 'activity.freezed.dart';
part 'activity.g.dart';

/// Activity feed entry shown locally and in history pages.
@freezed
abstract class Activity with _$Activity {
  /// Creates an activity entry.
  const factory({
    required String id,
    @JsonKey(name: 'group_id') required String groupId,
    required String type,
    @JsonKey(name: 'actor_id') required String actorId,
    @JsonKey(name: 'expense_id') required String? expenseId,
    @JsonKey(name: 'settlement_id') required String? settlementId,
    @JsonKey(name: 'comment_id') required String? commentId,
    required Map<String, dynamic> payload,
    @JsonKey(name: 'created_at') required DateTime createdAt,
  }) = _Activity;

  /// Parses an activity entry from JSON.
  factory fromJson(Map<String, dynamic> json) => _$ActivityFromJson(json);
}

/// Paginated activity history response.
@freezed
abstract class ActivityListResponse with _$ActivityListResponse {
  /// Creates an activity list response.
  const factory({
    required List<Activity> items,
    @JsonKey(name: 'next_before') required String? nextBefore,
  }) = _ActivityListResponse;

  /// Parses an activity list response from JSON.
  factory fromJson(Map<String, dynamic> json) =>
      _$ActivityListResponseFromJson(json);
}
