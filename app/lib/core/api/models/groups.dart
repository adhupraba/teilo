import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:teilo/core/api/models/accounts.dart';

part 'groups.freezed.dart';
part 'groups.g.dart';

/// Synced expense group.
@freezed
abstract class Group with _$Group {
  /// Creates a group.
  const factory({
    required String id,
    required String name,
    required String currency,
    required String icon,
    required int color,
    @JsonKey(name: 'simplify_debts') required bool simplifyDebts,
    @JsonKey(name: 'created_by') required String createdBy,
    required int version,
    @JsonKey(name: 'created_at') required DateTime createdAt,
    @JsonKey(name: 'updated_at') required DateTime updatedAt,
  }) = _Group;

  /// Parses a group from JSON.
  factory fromJson(Map<String, dynamic> json) => _$GroupFromJson(json);
}

/// Group membership row, including left members for history.
@freezed
abstract class GroupMember with _$GroupMember {
  /// Creates a group membership.
  const factory({
    @JsonKey(name: 'group_id') required String groupId,
    @JsonKey(name: 'user_id') required String userId,
    required String role,
    required bool muted,
    @JsonKey(name: 'joined_at') required DateTime joinedAt,
    @JsonKey(name: 'left_at') required DateTime? leftAt,
    required int version,
    @JsonKey(name: 'updated_at') required DateTime updatedAt,
  }) = _GroupMember;

  /// Parses a group membership from JSON.
  factory fromJson(Map<String, dynamic> json) => _$GroupMemberFromJson(json);
}

/// A group together with all of its membership rows.
@freezed
abstract class GroupWithMemberships with _$GroupWithMemberships {
  /// Creates a group with memberships.
  const factory({
    required String id,
    required String name,
    required String currency,
    required String icon,
    required int color,
    @JsonKey(name: 'simplify_debts') required bool simplifyDebts,
    @JsonKey(name: 'created_by') required String createdBy,
    required int version,
    @JsonKey(name: 'created_at') required DateTime createdAt,
    @JsonKey(name: 'updated_at') required DateTime updatedAt,
    required List<GroupMember> memberships,
  }) = _GroupWithMemberships;

  /// Parses a group with memberships from JSON.
  factory fromJson(Map<String, dynamic> json) =>
      _$GroupWithMembershipsFromJson(json);
}

/// Public invite preview data.
@freezed
abstract class InvitePreview with _$InvitePreview {
  /// Creates an invite preview.
  const factory({
    @JsonKey(name: 'group_id') required String groupId,
    @JsonKey(name: 'group_name') required String groupName,
    required PublicProfile inviter,
    required List<PublicProfile> members,
    @JsonKey(name: 'member_count') required int memberCount,
    required String currency,
  }) = _InvitePreview;

  /// Parses an invite preview from JSON.
  factory fromJson(Map<String, dynamic> json) => _$InvitePreviewFromJson(json);
}

/// Request body for creating an invite link.
@freezed
abstract class InviteCreateRequest with _$InviteCreateRequest {
  /// Creates an invite creation request.
  const factory({
    @JsonKey(name: 'expires_in_days', includeIfNull: false) int? expiresInDays,
    @JsonKey(name: 'max_uses', includeIfNull: false) int? maxUses,
  }) = _InviteCreateRequest;

  /// Parses an invite creation request from JSON.
  factory fromJson(Map<String, dynamic> json) =>
      _$InviteCreateRequestFromJson(json);
}

/// Invite metadata without tokens, hashes or URLs.
@freezed
abstract class InviteListItem with _$InviteListItem {
  /// Creates invite metadata.
  const factory({
    required String id,
    @JsonKey(name: 'expires_at') required DateTime expiresAt,
    @JsonKey(name: 'max_uses') required int maxUses,
    required int uses,
    @JsonKey(name: 'created_at') required DateTime createdAt,
  }) = _InviteListItem;

  /// Parses invite metadata from JSON.
  factory fromJson(Map<String, dynamic> json) => _$InviteListItemFromJson(json);
}

/// Response body for listing group invite metadata.
@freezed
abstract class InviteListResponse with _$InviteListResponse {
  /// Creates an invite list response.
  const factory({required List<InviteListItem> invites}) = _InviteListResponse;

  /// Parses an invite list response from JSON.
  factory fromJson(Map<String, dynamic> json) =>
      _$InviteListResponseFromJson(json);
}

/// Response returned once when an invite is created.
@freezed
abstract class InviteCreateResponse with _$InviteCreateResponse {
  /// Creates an invite creation response.
  const factory({
    required String id,
    required String token,
    required String url,
    @JsonKey(name: 'expires_at') required DateTime expiresAt,
    @JsonKey(name: 'max_uses') required int maxUses,
    required int uses,
  }) = _InviteCreateResponse;

  /// Parses an invite creation response from JSON.
  factory fromJson(Map<String, dynamic> json) =>
      _$InviteCreateResponseFromJson(json);
}

/// Response returned when accepting an invite.
@freezed
abstract class InviteAcceptResponse with _$InviteAcceptResponse {
  /// Creates an invite accept response.
  const factory({
    @JsonKey(name: 'group_id') required String groupId,
    required GroupMember membership,
  }) = _InviteAcceptResponse;

  /// Parses an invite accept response from JSON.
  factory fromJson(Map<String, dynamic> json) =>
      _$InviteAcceptResponseFromJson(json);
}

/// Request body for creating a group.
@freezed
abstract class CreateGroupRequest with _$CreateGroupRequest {
  /// Creates a create-group request.
  const factory({
    required String id,
    required String name,
    required String currency,
    required String icon,
    required int color,
    @JsonKey(name: 'simplify_debts') required bool simplifyDebts,
  }) = _CreateGroupRequest;

  /// Parses a create-group request from JSON.
  factory fromJson(Map<String, dynamic> json) =>
      _$CreateGroupRequestFromJson(json);
}

/// Request body for updating group settings.
@freezed
abstract class UpdateGroupRequest with _$UpdateGroupRequest {
  /// Creates an update-group request.
  const factory({
    required String name,
    required String currency,
    required String icon,
    required int color,
    @JsonKey(name: 'simplify_debts') required bool simplifyDebts,
    @JsonKey(name: 'base_version') required int baseVersion,
  }) = _UpdateGroupRequest;

  /// Parses an update-group request from JSON.
  factory fromJson(Map<String, dynamic> json) =>
      _$UpdateGroupRequestFromJson(json);
}

/// Request body for adding a known connection to a group.
@freezed
abstract class AddGroupMemberRequest with _$AddGroupMemberRequest {
  /// Creates an add-group-member request.
  const factory({@JsonKey(name: 'user_id') required String userId}) =
      _AddGroupMemberRequest;

  /// Parses an add-group-member request from JSON.
  factory fromJson(Map<String, dynamic> json) =>
      _$AddGroupMemberRequestFromJson(json);
}

/// Request body for updating the caller's group mute flag.
@freezed
abstract class UpdateMyMembershipRequest with _$UpdateMyMembershipRequest {
  /// Creates an update-membership request.
  const factory({required bool muted}) = _UpdateMyMembershipRequest;

  /// Parses an update-membership request from JSON.
  factory fromJson(Map<String, dynamic> json) =>
      _$UpdateMyMembershipRequestFromJson(json);
}
