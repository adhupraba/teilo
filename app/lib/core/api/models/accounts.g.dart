// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'accounts.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_NotificationPrefs _$NotificationPrefsFromJson(Map<String, dynamic> json) =>
    _NotificationPrefs(
      expenseAdded: json['expense_added'] as bool,
      expenseUpdated: json['expense_updated'] as bool,
      expenseDeleted: json['expense_deleted'] as bool,
      settlementRecorded: json['settlement_recorded'] as bool,
      commentAdded: json['comment_added'] as bool,
      memberJoined: json['member_joined'] as bool,
    );

Map<String, dynamic> _$NotificationPrefsToJson(_NotificationPrefs instance) =>
    <String, dynamic>{
      'expense_added': instance.expenseAdded,
      'expense_updated': instance.expenseUpdated,
      'expense_deleted': instance.expenseDeleted,
      'settlement_recorded': instance.settlementRecorded,
      'comment_added': instance.commentAdded,
      'member_joined': instance.memberJoined,
    };

_Profile _$ProfileFromJson(Map<String, dynamic> json) => _Profile(
  id: json['id'] as String,
  email: json['email'] as String,
  displayName: json['display_name'] as String,
  avatarColor: (json['avatar_color'] as num).toInt(),
  locale: json['locale'] as String,
  notificationPrefs: NotificationPrefs.fromJson(
    json['notification_prefs'] as Map<String, dynamic>,
  ),
  version: (json['version'] as num).toInt(),
  createdAt: DateTime.parse(json['created_at'] as String),
  updatedAt: DateTime.parse(json['updated_at'] as String),
);

Map<String, dynamic> _$ProfileToJson(_Profile instance) => <String, dynamic>{
  'id': instance.id,
  'email': instance.email,
  'display_name': instance.displayName,
  'avatar_color': instance.avatarColor,
  'locale': instance.locale,
  'notification_prefs': instance.notificationPrefs.toJson(),
  'version': instance.version,
  'created_at': instance.createdAt.toIso8601String(),
  'updated_at': instance.updatedAt.toIso8601String(),
};

_PublicProfile _$PublicProfileFromJson(Map<String, dynamic> json) =>
    _PublicProfile(
      id: json['id'] as String,
      displayName: json['display_name'] as String,
      avatarColor: (json['avatar_color'] as num).toInt(),
      locale: json['locale'] as String,
      version: (json['version'] as num).toInt(),
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
    );

Map<String, dynamic> _$PublicProfileToJson(_PublicProfile instance) =>
    <String, dynamic>{
      'id': instance.id,
      'display_name': instance.displayName,
      'avatar_color': instance.avatarColor,
      'locale': instance.locale,
      'version': instance.version,
      'created_at': instance.createdAt.toIso8601String(),
      'updated_at': instance.updatedAt.toIso8601String(),
    };

_Device _$DeviceFromJson(Map<String, dynamic> json) => _Device(
  id: json['id'] as String,
  userId: json['user_id'] as String,
  platform: json['platform'] as String,
  pushToken: json['push_token'] as String,
  createdAt: DateTime.parse(json['created_at'] as String),
  updatedAt: DateTime.parse(json['updated_at'] as String),
);

Map<String, dynamic> _$DeviceToJson(_Device instance) => <String, dynamic>{
  'id': instance.id,
  'user_id': instance.userId,
  'platform': instance.platform,
  'push_token': instance.pushToken,
  'created_at': instance.createdAt.toIso8601String(),
  'updated_at': instance.updatedAt.toIso8601String(),
};

_RegisterDeviceRequest _$RegisterDeviceRequestFromJson(
  Map<String, dynamic> json,
) => _RegisterDeviceRequest(
  platform: json['platform'] as String,
  pushToken: json['push_token'] as String,
);

Map<String, dynamic> _$RegisterDeviceRequestToJson(
  _RegisterDeviceRequest instance,
) => <String, dynamic>{
  'platform': instance.platform,
  'push_token': instance.pushToken,
};

_UpdateMeRequest _$UpdateMeRequestFromJson(Map<String, dynamic> json) =>
    _UpdateMeRequest(
      displayName: json['display_name'] as String,
      avatarColor: (json['avatar_color'] as num).toInt(),
      locale: json['locale'] as String,
      notificationPrefs: NotificationPrefs.fromJson(
        json['notification_prefs'] as Map<String, dynamic>,
      ),
      baseVersion: (json['base_version'] as num).toInt(),
    );

Map<String, dynamic> _$UpdateMeRequestToJson(_UpdateMeRequest instance) =>
    <String, dynamic>{
      'display_name': instance.displayName,
      'avatar_color': instance.avatarColor,
      'locale': instance.locale,
      'notification_prefs': instance.notificationPrefs.toJson(),
      'base_version': instance.baseVersion,
    };
