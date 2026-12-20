// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'activity.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_Activity _$ActivityFromJson(Map<String, dynamic> json) => _Activity(
  id: json['id'] as String,
  groupId: json['group_id'] as String,
  type: json['type'] as String,
  actorId: json['actor_id'] as String,
  expenseId: json['expense_id'] as String?,
  settlementId: json['settlement_id'] as String?,
  commentId: json['comment_id'] as String?,
  payload: json['payload'] as Map<String, dynamic>,
  createdAt: DateTime.parse(json['created_at'] as String),
);

Map<String, dynamic> _$ActivityToJson(_Activity instance) => <String, dynamic>{
  'id': instance.id,
  'group_id': instance.groupId,
  'type': instance.type,
  'actor_id': instance.actorId,
  'expense_id': instance.expenseId,
  'settlement_id': instance.settlementId,
  'comment_id': instance.commentId,
  'payload': instance.payload,
  'created_at': instance.createdAt.toIso8601String(),
};

_ActivityListResponse _$ActivityListResponseFromJson(
  Map<String, dynamic> json,
) => _ActivityListResponse(
  items: (json['items'] as List<dynamic>)
      .map((e) => Activity.fromJson(e as Map<String, dynamic>))
      .toList(),
  nextBefore: json['next_before'] as String?,
);

Map<String, dynamic> _$ActivityListResponseToJson(
  _ActivityListResponse instance,
) => <String, dynamic>{
  'items': instance.items.map((e) => e.toJson()).toList(),
  'next_before': instance.nextBefore,
};
