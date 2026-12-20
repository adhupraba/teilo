// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'problem.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_ErrorField _$ErrorFieldFromJson(Map<String, dynamic> json) => _ErrorField(
  field: json['field'] as String,
  message: json['message'] as String,
);

Map<String, dynamic> _$ErrorFieldToJson(_ErrorField instance) =>
    <String, dynamic>{'field': instance.field, 'message': instance.message};

_Problem _$ProblemFromJson(Map<String, dynamic> json) => _Problem(
  type: json['type'] as String,
  title: json['title'] as String,
  status: (json['status'] as num).toInt(),
  code: json['code'] as String,
  detail: json['detail'] as String?,
  errors: (json['errors'] as List<dynamic>?)
      ?.map((e) => ErrorField.fromJson(e as Map<String, dynamic>))
      .toList(),
  actorId: json['actor_id'] as String?,
  currentVersion: (json['current_version'] as num?)?.toInt(),
  currentDeleted: json['current_deleted'] as bool?,
);

Map<String, dynamic> _$ProblemToJson(_Problem instance) => <String, dynamic>{
  'type': instance.type,
  'title': instance.title,
  'status': instance.status,
  'code': instance.code,
  'detail': instance.detail,
  'errors': instance.errors?.map((e) => e.toJson()).toList(),
  'actor_id': instance.actorId,
  'current_version': instance.currentVersion,
  'current_deleted': instance.currentDeleted,
};
