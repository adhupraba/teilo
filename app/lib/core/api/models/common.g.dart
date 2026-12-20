// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'common.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_DeletedEntity _$DeletedEntityFromJson(Map<String, dynamic> json) =>
    _DeletedEntity(
      id: json['id'] as String,
      deleted: json['deleted'] as bool,
      version: (json['version'] as num).toInt(),
    );

Map<String, dynamic> _$DeletedEntityToJson(_DeletedEntity instance) =>
    <String, dynamic>{
      'id': instance.id,
      'deleted': instance.deleted,
      'version': instance.version,
    };
