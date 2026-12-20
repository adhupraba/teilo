/// Server configuration model, validation and cache helpers.
library;

import 'package:flutter/foundation.dart';

/// Server-enforced limits shared with the client for validation.
@immutable
class ServerLimits {
  /// Creates server limits.
  const new({
    required this.maxGroupMembers,
    required this.maxNameLength,
    required this.maxDescriptionLength,
    required this.maxNotesLength,
    required this.maxCommentLength,
    required this.maxSettlementNoteLength,
    required this.maxExpenseAmountMinor,
    required this.inviteDefaultExpiryDays,
    required this.inviteMaxUses,
  });

  /// Parses and validates limits from `/v1/config` JSON.
  factory fromJson(Map<String, dynamic> json) {
    return ServerLimits(
      maxGroupMembers: _positiveInt(json, 'max_group_members'),
      maxNameLength: _positiveInt(json, 'max_name_length'),
      maxDescriptionLength: _positiveInt(json, 'max_description_length'),
      maxNotesLength: _positiveInt(json, 'max_notes_length'),
      maxCommentLength: _positiveInt(json, 'max_comment_length'),
      maxSettlementNoteLength: _positiveInt(json, 'max_settlement_note_length'),
      maxExpenseAmountMinor: _positiveInt(json, 'max_expense_amount_minor'),
      inviteDefaultExpiryDays: _positiveInt(json, 'invite_default_expiry_days'),
      inviteMaxUses: _positiveInt(json, 'invite_max_uses'),
    );
  }

  /// Maximum active members per group.
  final int maxGroupMembers;

  /// Maximum display name length.
  final int maxNameLength;

  /// Maximum expense description length.
  final int maxDescriptionLength;

  /// Maximum expense notes length.
  final int maxNotesLength;

  /// Maximum comment length.
  final int maxCommentLength;

  /// Maximum settlement note length.
  final int maxSettlementNoteLength;

  /// Maximum expense or settlement total in minor units.
  final int maxExpenseAmountMinor;

  /// Default invite expiry in days.
  final int inviteDefaultExpiryDays;

  /// Maximum uses per invite.
  final int inviteMaxUses;

  @override
  bool operator ==(Object other) {
    return other is ServerLimits &&
        other.maxGroupMembers == maxGroupMembers &&
        other.maxNameLength == maxNameLength &&
        other.maxDescriptionLength == maxDescriptionLength &&
        other.maxNotesLength == maxNotesLength &&
        other.maxCommentLength == maxCommentLength &&
        other.maxSettlementNoteLength == maxSettlementNoteLength &&
        other.maxExpenseAmountMinor == maxExpenseAmountMinor &&
        other.inviteDefaultExpiryDays == inviteDefaultExpiryDays &&
        other.inviteMaxUses == inviteMaxUses;
  }

  @override
  int get hashCode => Object.hash(
    maxGroupMembers,
    maxNameLength,
    maxDescriptionLength,
    maxNotesLength,
    maxCommentLength,
    maxSettlementNoteLength,
    maxExpenseAmountMinor,
    inviteDefaultExpiryDays,
    inviteMaxUses,
  );
}

/// Validated public client configuration returned by `GET /v1/config`.
@immutable
class ServerConfig {
  /// Creates a server configuration.
  const new({
    required this.apiVersion,
    required this.authUrl,
    required this.publishableKey,
    required this.limits,
    this.stale = false,
  });

  /// Parses and validates a `/v1/config` response body.
  ///
  /// Throws [InvalidConfigException] when the version, auth provider, auth URL,
  /// publishable key or limits are invalid.
  factory fromJson(Map<String, dynamic> json, {bool stale = false}) {
    if (json['api_version'] != 'v1') {
      throw const InvalidConfigException();
    }
    final auth = json['auth'];
    if (auth is! Map) {
      throw const InvalidConfigException();
    }
    final authMap = Map<String, dynamic>.from(auth);
    if (authMap['provider'] != 'supabase') {
      throw const InvalidConfigException();
    }
    final rawUrl = authMap['url'];
    if (rawUrl is! String || rawUrl.trim().isEmpty) {
      throw const InvalidConfigException();
    }
    final parsedUrl = Uri.tryParse(rawUrl.trim());
    if (parsedUrl == null) {
      throw const InvalidConfigException();
    }
    final Uri authUrl;
    try {
      authUrl = Uri.parse(normalizeServerUrl(parsedUrl));
    } on FormatException {
      throw const InvalidConfigException();
    }
    final rawKey = authMap['publishable_key'];
    if (rawKey is! String || rawKey.trim().isEmpty) {
      throw const InvalidConfigException();
    }
    final limitsJson = json['limits'];
    if (limitsJson is! Map) {
      throw const InvalidConfigException();
    }
    final limits = ServerLimits.fromJson(Map<String, dynamic>.from(limitsJson));
    return ServerConfig(
      apiVersion: 'v1',
      authUrl: authUrl,
      publishableKey: rawKey.trim(),
      limits: limits,
      stale: stale,
    );
  }

  /// Public config API version; always `v1`.
  final String apiVersion;

  /// Supabase auth URL to construct the auth client against.
  final Uri authUrl;

  /// Client-safe Supabase publishable key.
  final String publishableKey;

  /// Server-enforced validation limits.
  final ServerLimits limits;

  /// Whether this configuration came from the on-device cache after a
  /// network failure.
  final bool stale;

  /// Returns a copy with the requested fields replaced.
  ServerConfig copyWith({
    String? apiVersion,
    Uri? authUrl,
    String? publishableKey,
    ServerLimits? limits,
    bool? stale,
  }) {
    return ServerConfig(
      apiVersion: apiVersion ?? this.apiVersion,
      authUrl: authUrl ?? this.authUrl,
      publishableKey: publishableKey ?? this.publishableKey,
      limits: limits ?? this.limits,
      stale: stale ?? this.stale,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is ServerConfig &&
        other.apiVersion == apiVersion &&
        other.authUrl == authUrl &&
        other.publishableKey == publishableKey &&
        other.limits == limits &&
        other.stale == stale;
  }

  @override
  int get hashCode =>
      Object.hash(apiVersion, authUrl, publishableKey, limits, stale);

  @override
  String toString() {
    return 'ServerConfig(apiVersion: $apiVersion, authUrl: $authUrl, '
        'publishableKey: <redacted>, limits: $limits, stale: $stale)';
  }
}

/// Error thrown when a `/v1/config` response does not match the contract.
class InvalidConfigException implements Exception {
  /// Creates an invalid configuration error with a safe generic message.
  const new([this.message = 'Server configuration is invalid.']);

  /// Safe generic error message without server URLs or keys.
  final String message;

  @override
  String toString() => 'InvalidConfigException: $message';
}

const Set<String> _loopbackHosts = <String>{'localhost', '127.0.0.1', '::1'};

/// Normalizes a server base URL for requests and cache keying.
///
/// Trims trailing slashes, lowercases scheme and host, drops default ports and
/// rejects non-HTTP(S) URLs, credentials, query strings and fragments.
/// Cleartext `http` is accepted only for loopback development hosts.
String normalizeServerUrl(Uri uri) {
  final scheme = uri.scheme.toLowerCase();
  if (scheme != 'https' && scheme != 'http') {
    throw const FormatException('Server URL must use https or http.');
  }
  if (!uri.hasAuthority || uri.host.isEmpty) {
    throw const FormatException('Server URL must include a host.');
  }
  if (uri.userInfo.isNotEmpty || uri.hasQuery || uri.hasFragment) {
    throw const FormatException(
      'Server URL must not include credentials, query or fragment.',
    );
  }
  final host = uri.host.toLowerCase();
  if (scheme == 'http' && !_loopbackHosts.contains(host)) {
    throw const FormatException(
      'Server URL must use https except for localhost.',
    );
  }
  final hostPart = host.contains(':') ? '[$host]' : host;
  final port = uri.hasPort ? uri.port : null;
  final isDefaultPort =
      port == null ||
      (scheme == 'https' && port == 443) ||
      (scheme == 'http' && port == 80);
  final authority = isDefaultPort ? hostPart : '$hostPart:$port';
  var path = uri.path;
  while (path.endsWith('/')) {
    path = path.substring(0, path.length - 1);
  }
  return '$scheme://$authority$path';
}

int _positiveInt(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! int || value <= 0) {
    throw const InvalidConfigException();
  }
  return value;
}
