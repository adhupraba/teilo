// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'sync.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_SyncChange _$SyncChangeFromJson(Map<String, dynamic> json) => _SyncChange(
  seq: (json['seq'] as num).toInt(),
  type: json['type'] as String,
  id: json['id'] as String,
  groupId: json['group_id'] as String,
  op: json['op'] as String,
  version: (json['version'] as num).toInt(),
  data: json['data'] as Map<String, dynamic>?,
);

Map<String, dynamic> _$SyncChangeToJson(_SyncChange instance) =>
    <String, dynamic>{
      'seq': instance.seq,
      'type': instance.type,
      'id': instance.id,
      'group_id': instance.groupId,
      'op': instance.op,
      'version': instance.version,
      'data': instance.data,
    };

_SyncPullResponse _$SyncPullResponseFromJson(Map<String, dynamic> json) =>
    _SyncPullResponse(
      cursor: (json['cursor'] as num).toInt(),
      hasMore: json['has_more'] as bool,
      changes: (json['changes'] as List<dynamic>)
          .map((e) => SyncChange.fromJson(e as Map<String, dynamic>))
          .toList(),
    );

Map<String, dynamic> _$SyncPullResponseToJson(_SyncPullResponse instance) =>
    <String, dynamic>{
      'cursor': instance.cursor,
      'has_more': instance.hasMore,
      'changes': instance.changes.map((e) => e.toJson()).toList(),
    };

_BootstrapResponse _$BootstrapResponseFromJson(Map<String, dynamic> json) =>
    _BootstrapResponse(
      cursor: (json['cursor'] as num).toInt(),
      me: Profile.fromJson(json['me'] as Map<String, dynamic>),
      groups: (json['groups'] as List<dynamic>)
          .map((e) => GroupWithMemberships.fromJson(e as Map<String, dynamic>))
          .toList(),
      profiles: (json['profiles'] as List<dynamic>)
          .map((e) => PublicProfile.fromJson(e as Map<String, dynamic>))
          .toList(),
      expenses: (json['expenses'] as List<dynamic>)
          .map((e) => Expense.fromJson(e as Map<String, dynamic>))
          .toList(),
      settlements: (json['settlements'] as List<dynamic>)
          .map((e) => Settlement.fromJson(e as Map<String, dynamic>))
          .toList(),
      comments: (json['comments'] as List<dynamic>)
          .map((e) => Comment.fromJson(e as Map<String, dynamic>))
          .toList(),
      activity: (json['activity'] as List<dynamic>)
          .map((e) => Activity.fromJson(e as Map<String, dynamic>))
          .toList(),
    );

Map<String, dynamic> _$BootstrapResponseToJson(_BootstrapResponse instance) =>
    <String, dynamic>{
      'cursor': instance.cursor,
      'me': instance.me.toJson(),
      'groups': instance.groups.map((e) => e.toJson()).toList(),
      'profiles': instance.profiles.map((e) => e.toJson()).toList(),
      'expenses': instance.expenses.map((e) => e.toJson()).toList(),
      'settlements': instance.settlements.map((e) => e.toJson()).toList(),
      'comments': instance.comments.map((e) => e.toJson()).toList(),
      'activity': instance.activity.map((e) => e.toJson()).toList(),
    };

_SnapshotResponse _$SnapshotResponseFromJson(Map<String, dynamic> json) =>
    _SnapshotResponse(
      cursor: (json['cursor'] as num).toInt(),
      group: GroupWithMemberships.fromJson(
        json['group'] as Map<String, dynamic>,
      ),
      profiles: (json['profiles'] as List<dynamic>)
          .map((e) => PublicProfile.fromJson(e as Map<String, dynamic>))
          .toList(),
      expenses: (json['expenses'] as List<dynamic>)
          .map((e) => Expense.fromJson(e as Map<String, dynamic>))
          .toList(),
      settlements: (json['settlements'] as List<dynamic>)
          .map((e) => Settlement.fromJson(e as Map<String, dynamic>))
          .toList(),
      comments: (json['comments'] as List<dynamic>)
          .map((e) => Comment.fromJson(e as Map<String, dynamic>))
          .toList(),
      activity: (json['activity'] as List<dynamic>)
          .map((e) => Activity.fromJson(e as Map<String, dynamic>))
          .toList(),
    );

Map<String, dynamic> _$SnapshotResponseToJson(_SnapshotResponse instance) =>
    <String, dynamic>{
      'cursor': instance.cursor,
      'group': instance.group.toJson(),
      'profiles': instance.profiles.map((e) => e.toJson()).toList(),
      'expenses': instance.expenses.map((e) => e.toJson()).toList(),
      'settlements': instance.settlements.map((e) => e.toJson()).toList(),
      'comments': instance.comments.map((e) => e.toJson()).toList(),
      'activity': instance.activity.map((e) => e.toJson()).toList(),
    };
