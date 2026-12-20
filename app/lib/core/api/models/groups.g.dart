// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'groups.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_Group _$GroupFromJson(Map<String, dynamic> json) => _Group(
  id: json['id'] as String,
  name: json['name'] as String,
  currency: json['currency'] as String,
  icon: json['icon'] as String,
  color: (json['color'] as num).toInt(),
  simplifyDebts: json['simplify_debts'] as bool,
  createdBy: json['created_by'] as String,
  version: (json['version'] as num).toInt(),
  createdAt: DateTime.parse(json['created_at'] as String),
  updatedAt: DateTime.parse(json['updated_at'] as String),
);

Map<String, dynamic> _$GroupToJson(_Group instance) => <String, dynamic>{
  'id': instance.id,
  'name': instance.name,
  'currency': instance.currency,
  'icon': instance.icon,
  'color': instance.color,
  'simplify_debts': instance.simplifyDebts,
  'created_by': instance.createdBy,
  'version': instance.version,
  'created_at': instance.createdAt.toIso8601String(),
  'updated_at': instance.updatedAt.toIso8601String(),
};

_GroupMember _$GroupMemberFromJson(Map<String, dynamic> json) => _GroupMember(
  groupId: json['group_id'] as String,
  userId: json['user_id'] as String,
  role: json['role'] as String,
  muted: json['muted'] as bool,
  joinedAt: DateTime.parse(json['joined_at'] as String),
  leftAt: json['left_at'] == null
      ? null
      : DateTime.parse(json['left_at'] as String),
  version: (json['version'] as num).toInt(),
  updatedAt: DateTime.parse(json['updated_at'] as String),
);

Map<String, dynamic> _$GroupMemberToJson(_GroupMember instance) =>
    <String, dynamic>{
      'group_id': instance.groupId,
      'user_id': instance.userId,
      'role': instance.role,
      'muted': instance.muted,
      'joined_at': instance.joinedAt.toIso8601String(),
      'left_at': instance.leftAt?.toIso8601String(),
      'version': instance.version,
      'updated_at': instance.updatedAt.toIso8601String(),
    };

_GroupWithMemberships _$GroupWithMembershipsFromJson(
  Map<String, dynamic> json,
) => _GroupWithMemberships(
  id: json['id'] as String,
  name: json['name'] as String,
  currency: json['currency'] as String,
  icon: json['icon'] as String,
  color: (json['color'] as num).toInt(),
  simplifyDebts: json['simplify_debts'] as bool,
  createdBy: json['created_by'] as String,
  version: (json['version'] as num).toInt(),
  createdAt: DateTime.parse(json['created_at'] as String),
  updatedAt: DateTime.parse(json['updated_at'] as String),
  memberships: (json['memberships'] as List<dynamic>)
      .map((e) => GroupMember.fromJson(e as Map<String, dynamic>))
      .toList(),
);

Map<String, dynamic> _$GroupWithMembershipsToJson(
  _GroupWithMemberships instance,
) => <String, dynamic>{
  'id': instance.id,
  'name': instance.name,
  'currency': instance.currency,
  'icon': instance.icon,
  'color': instance.color,
  'simplify_debts': instance.simplifyDebts,
  'created_by': instance.createdBy,
  'version': instance.version,
  'created_at': instance.createdAt.toIso8601String(),
  'updated_at': instance.updatedAt.toIso8601String(),
  'memberships': instance.memberships.map((e) => e.toJson()).toList(),
};

_InvitePreview _$InvitePreviewFromJson(Map<String, dynamic> json) =>
    _InvitePreview(
      groupId: json['group_id'] as String,
      groupName: json['group_name'] as String,
      inviter: PublicProfile.fromJson(json['inviter'] as Map<String, dynamic>),
      members: (json['members'] as List<dynamic>)
          .map((e) => PublicProfile.fromJson(e as Map<String, dynamic>))
          .toList(),
      memberCount: (json['member_count'] as num).toInt(),
      currency: json['currency'] as String,
    );

Map<String, dynamic> _$InvitePreviewToJson(_InvitePreview instance) =>
    <String, dynamic>{
      'group_id': instance.groupId,
      'group_name': instance.groupName,
      'inviter': instance.inviter.toJson(),
      'members': instance.members.map((e) => e.toJson()).toList(),
      'member_count': instance.memberCount,
      'currency': instance.currency,
    };

_InviteCreateRequest _$InviteCreateRequestFromJson(Map<String, dynamic> json) =>
    _InviteCreateRequest(
      expiresInDays: (json['expires_in_days'] as num?)?.toInt(),
      maxUses: (json['max_uses'] as num?)?.toInt(),
    );

Map<String, dynamic> _$InviteCreateRequestToJson(
  _InviteCreateRequest instance,
) => <String, dynamic>{
  'expires_in_days': ?instance.expiresInDays,
  'max_uses': ?instance.maxUses,
};

_InviteListItem _$InviteListItemFromJson(Map<String, dynamic> json) =>
    _InviteListItem(
      id: json['id'] as String,
      expiresAt: DateTime.parse(json['expires_at'] as String),
      maxUses: (json['max_uses'] as num).toInt(),
      uses: (json['uses'] as num).toInt(),
      createdAt: DateTime.parse(json['created_at'] as String),
    );

Map<String, dynamic> _$InviteListItemToJson(_InviteListItem instance) =>
    <String, dynamic>{
      'id': instance.id,
      'expires_at': instance.expiresAt.toIso8601String(),
      'max_uses': instance.maxUses,
      'uses': instance.uses,
      'created_at': instance.createdAt.toIso8601String(),
    };

_InviteListResponse _$InviteListResponseFromJson(Map<String, dynamic> json) =>
    _InviteListResponse(
      invites: (json['invites'] as List<dynamic>)
          .map((e) => InviteListItem.fromJson(e as Map<String, dynamic>))
          .toList(),
    );

Map<String, dynamic> _$InviteListResponseToJson(_InviteListResponse instance) =>
    <String, dynamic>{
      'invites': instance.invites.map((e) => e.toJson()).toList(),
    };

_InviteCreateResponse _$InviteCreateResponseFromJson(
  Map<String, dynamic> json,
) => _InviteCreateResponse(
  id: json['id'] as String,
  token: json['token'] as String,
  url: json['url'] as String,
  expiresAt: DateTime.parse(json['expires_at'] as String),
  maxUses: (json['max_uses'] as num).toInt(),
  uses: (json['uses'] as num).toInt(),
);

Map<String, dynamic> _$InviteCreateResponseToJson(
  _InviteCreateResponse instance,
) => <String, dynamic>{
  'id': instance.id,
  'token': instance.token,
  'url': instance.url,
  'expires_at': instance.expiresAt.toIso8601String(),
  'max_uses': instance.maxUses,
  'uses': instance.uses,
};

_InviteAcceptResponse _$InviteAcceptResponseFromJson(
  Map<String, dynamic> json,
) => _InviteAcceptResponse(
  groupId: json['group_id'] as String,
  membership: GroupMember.fromJson(json['membership'] as Map<String, dynamic>),
);

Map<String, dynamic> _$InviteAcceptResponseToJson(
  _InviteAcceptResponse instance,
) => <String, dynamic>{
  'group_id': instance.groupId,
  'membership': instance.membership.toJson(),
};

_CreateGroupRequest _$CreateGroupRequestFromJson(Map<String, dynamic> json) =>
    _CreateGroupRequest(
      id: json['id'] as String,
      name: json['name'] as String,
      currency: json['currency'] as String,
      icon: json['icon'] as String,
      color: (json['color'] as num).toInt(),
      simplifyDebts: json['simplify_debts'] as bool,
    );

Map<String, dynamic> _$CreateGroupRequestToJson(_CreateGroupRequest instance) =>
    <String, dynamic>{
      'id': instance.id,
      'name': instance.name,
      'currency': instance.currency,
      'icon': instance.icon,
      'color': instance.color,
      'simplify_debts': instance.simplifyDebts,
    };

_UpdateGroupRequest _$UpdateGroupRequestFromJson(Map<String, dynamic> json) =>
    _UpdateGroupRequest(
      name: json['name'] as String,
      currency: json['currency'] as String,
      icon: json['icon'] as String,
      color: (json['color'] as num).toInt(),
      simplifyDebts: json['simplify_debts'] as bool,
      baseVersion: (json['base_version'] as num).toInt(),
    );

Map<String, dynamic> _$UpdateGroupRequestToJson(_UpdateGroupRequest instance) =>
    <String, dynamic>{
      'name': instance.name,
      'currency': instance.currency,
      'icon': instance.icon,
      'color': instance.color,
      'simplify_debts': instance.simplifyDebts,
      'base_version': instance.baseVersion,
    };

_AddGroupMemberRequest _$AddGroupMemberRequestFromJson(
  Map<String, dynamic> json,
) => _AddGroupMemberRequest(userId: json['user_id'] as String);

Map<String, dynamic> _$AddGroupMemberRequestToJson(
  _AddGroupMemberRequest instance,
) => <String, dynamic>{'user_id': instance.userId};

_UpdateMyMembershipRequest _$UpdateMyMembershipRequestFromJson(
  Map<String, dynamic> json,
) => _UpdateMyMembershipRequest(muted: json['muted'] as bool);

Map<String, dynamic> _$UpdateMyMembershipRequestToJson(
  _UpdateMyMembershipRequest instance,
) => <String, dynamic>{'muted': instance.muted};
