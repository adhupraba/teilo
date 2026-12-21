import 'package:freezed_annotation/freezed_annotation.dart';

part 'accounts.freezed.dart';
part 'accounts.g.dart';

/// Notification preferences for the signed-in profile.
@freezed
abstract class NotificationPrefs with _$NotificationPrefs {
  /// Creates notification preferences.
  const factory({
    @JsonKey(name: 'expense_added') required bool expenseAdded,
    @JsonKey(name: 'expense_updated') required bool expenseUpdated,
    @JsonKey(name: 'expense_deleted') required bool expenseDeleted,
    @JsonKey(name: 'settlement_recorded') required bool settlementRecorded,
    @JsonKey(name: 'comment_added') required bool commentAdded,
    @JsonKey(name: 'member_joined') required bool memberJoined,
  }) = _NotificationPrefs;

  /// Parses notification preferences from JSON.
  factory fromJson(Map<String, dynamic> json) =>
      _$NotificationPrefsFromJson(json);
}

/// Caller's own profile, including email and notification preferences.
@freezed
abstract class Profile with _$Profile {
  /// Creates a profile.
  const factory({
    required String id,
    required String email,
    @JsonKey(name: 'display_name') required String displayName,
    @JsonKey(name: 'avatar_color') required int avatarColor,
    required String locale,
    @JsonKey(name: 'notification_prefs')
    required NotificationPrefs notificationPrefs,
    required int version,
    @JsonKey(name: 'created_at') required DateTime createdAt,
    @JsonKey(name: 'updated_at') required DateTime updatedAt,
  }) = _Profile;

  /// Parses a profile from JSON.
  factory fromJson(Map<String, dynamic> json) => _$ProfileFromJson(json);
}

/// Co-member profile safe to share; never includes email or preferences.
@freezed
abstract class PublicProfile with _$PublicProfile {
  /// Creates a public profile.
  const factory({
    required String id,
    @JsonKey(name: 'display_name') required String displayName,
    @JsonKey(name: 'avatar_color') required int avatarColor,
    required String locale,
    required int version,
    @JsonKey(name: 'created_at') required DateTime createdAt,
    @JsonKey(name: 'updated_at') required DateTime updatedAt,
  }) = _PublicProfile;

  /// Parses a public profile from JSON.
  factory fromJson(Map<String, dynamic> json) => _$PublicProfileFromJson(json);
}

/// Registered push notification device.
@freezed
abstract class Device with _$Device {
  /// Creates a device.
  const factory({
    required String id,
    @JsonKey(name: 'user_id') required String userId,
    required String platform,
    @JsonKey(name: 'push_token') required String pushToken,
    @JsonKey(name: 'created_at') required DateTime createdAt,
    @JsonKey(name: 'updated_at') required DateTime updatedAt,
  }) = _Device;

  /// Parses a device from JSON.
  factory fromJson(Map<String, dynamic> json) => _$DeviceFromJson(json);

  @override
  String toString() {
    return 'Device(id: $id, userId: $userId, platform: $platform, '
        'pushToken: <redacted>, createdAt: $createdAt, updatedAt: $updatedAt)';
  }
}

/// Request body for registering or reassigning a device installation.
@freezed
abstract class RegisterDeviceRequest with _$RegisterDeviceRequest {
  /// Creates a device registration request.
  const factory({
    required String platform,
    @JsonKey(name: 'push_token') required String pushToken,
  }) = _RegisterDeviceRequest;

  /// Parses a device registration request from JSON.
  factory fromJson(Map<String, dynamic> json) =>
      _$RegisterDeviceRequestFromJson(json);

  @override
  String toString() {
    return 'RegisterDeviceRequest(platform: $platform, pushToken: <redacted>)';
  }
}

/// Request body for replacing the caller's editable profile fields.
@freezed
abstract class UpdateMeRequest with _$UpdateMeRequest {
  /// Creates a profile update request.
  const factory({
    @JsonKey(name: 'display_name') required String displayName,
    @JsonKey(name: 'avatar_color') required int avatarColor,
    required String locale,
    @JsonKey(name: 'notification_prefs')
    required NotificationPrefs notificationPrefs,
    @JsonKey(name: 'base_version') required int baseVersion,
  }) = _UpdateMeRequest;

  /// Parses a profile update request from JSON.
  factory fromJson(Map<String, dynamic> json) =>
      _$UpdateMeRequestFromJson(json);
}
