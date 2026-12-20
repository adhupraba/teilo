import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:teilo/app/app_links_service.dart';
import 'package:teilo/core/sync/triggers.dart';

/// Provides the owned [AppLinksService] and disposes it with the container.
final appLinksServiceProvider = Provider<AppLinksService>((ref) {
  final service = AppLinksService();
  ref.onDispose(() {
    unawaited(service.dispose());
  });
  return service;
});

/// Provides the platform app-link listener used by the router.
///
/// Defaults to the owned [AppLinksService] for auth callbacks and password
/// reset links. Tests override this provider with an [AppLinkListener].
final appLinkListenerProvider = Provider<AppLinkListener?>(
  (ref) => ref.watch(appLinksServiceProvider),
);

/// Tab selected by a group detail deep link.
enum GroupLinkTab {
  /// The group balances tab.
  balances,

  /// The group payments tab.
  payments,
}

/// Parsed target for an incoming app link or notification deep link.
sealed class AppLinkTarget {
  /// Creates a link target.
  const new();

  /// In-app route location for this target.
  String get location;

  /// Whether this target is an unsupported or unknown link fallback.
  bool get isUnknown => false;
}

/// Root/home link target.
@immutable
final class HomeAppLinkTarget extends AppLinkTarget {
  /// Creates the home target.
  const new();

  @override
  String get location => '/';

  @override
  bool operator ==(Object other) => other is HomeAppLinkTarget;

  @override
  int get hashCode => runtimeType.hashCode;

  @override
  String toString() => 'HomeAppLinkTarget()';
}

/// Invite link carrying the invite [token].
@immutable
final class InviteAppLinkTarget extends AppLinkTarget {
  /// Creates an invite target for [token].
  const new(this.token);

  /// Invite token from the path; never logged.
  final String token;

  @override
  String get location => '/invite/${Uri.encodeComponent(token)}';

  @override
  bool operator ==(Object other) {
    return other is InviteAppLinkTarget && other.token == token;
  }

  @override
  int get hashCode => Object.hash(runtimeType, token);

  @override
  String toString() => 'InviteAppLinkTarget(<redacted>)';
}

/// Web join link carrying the invite [token].
@immutable
final class JoinAppLinkTarget extends AppLinkTarget {
  /// Creates a join target for [token].
  const new(this.token);

  /// Invite token from the path; never logged.
  final String token;

  @override
  String get location => '/join/${Uri.encodeComponent(token)}';

  @override
  bool operator ==(Object other) {
    return other is JoinAppLinkTarget && other.token == token;
  }

  @override
  int get hashCode => Object.hash(runtimeType, token);

  @override
  String toString() => 'JoinAppLinkTarget(<redacted>)';
}

/// Supabase auth callback preserving the original query parameters.
@immutable
final class AuthCallbackAppLinkTarget extends AppLinkTarget {
  /// Creates an auth callback target from the original query.
  const new({required this.query});

  /// Original query string, including the auth code when present.
  final String query;

  @override
  String get location =>
      query.isEmpty ? '/auth/callback' : '/auth/callback?$query';

  @override
  bool operator ==(Object other) {
    return other is AuthCallbackAppLinkTarget && other.query == query;
  }

  @override
  int get hashCode => Object.hash(runtimeType, query);

  @override
  String toString() => 'AuthCallbackAppLinkTarget(<redacted>)';
}

/// Password recovery link preserving the recovery query parameters.
@immutable
final class ResetPasswordAppLinkTarget extends AppLinkTarget {
  /// Creates a reset password target from [query].
  const new({required this.query});

  /// Original query string from the recovery link.
  final String query;

  @override
  String get location =>
      query.isEmpty ? '/reset-password' : '/reset-password?$query';

  @override
  bool operator ==(Object other) {
    return other is ResetPasswordAppLinkTarget && other.query == query;
  }

  @override
  int get hashCode => Object.hash(runtimeType, query);

  @override
  String toString() => 'ResetPasswordAppLinkTarget(<redacted>)';
}

/// Group detail link with optional initial [tab].
@immutable
final class GroupDetailAppLinkTarget extends AppLinkTarget {
  /// Creates a group detail target for [groupId].
  const new(this.groupId, {this.tab});

  /// Group identifier.
  final String groupId;

  /// Optional initial tab from the `tab` query parameter.
  final GroupLinkTab? tab;

  @override
  String get location {
    final base = '/groups/${Uri.encodeComponent(groupId)}';
    final selected = tab;
    return selected == null ? base : '$base?tab=${selected.name}';
  }

  @override
  bool operator ==(Object other) {
    return other is GroupDetailAppLinkTarget &&
        other.groupId == groupId &&
        other.tab == tab;
  }

  @override
  int get hashCode => Object.hash(runtimeType, groupId, tab);

  @override
  String toString() => 'GroupDetailAppLinkTarget($groupId, tab: $tab)';
}

/// Group payments alias link with optional explicit [tab] query.
@immutable
final class GroupPaymentsAppLinkTarget extends AppLinkTarget {
  /// Creates a group payments target for [groupId].
  const new(this.groupId, {this.tab});

  /// Group identifier.
  final String groupId;

  /// Explicit `tab` query parameter when supplied.
  final GroupLinkTab? tab;

  @override
  String get location {
    final base = '/groups/${Uri.encodeComponent(groupId)}/payments';
    final selected = tab;
    return selected == null ? base : '$base?tab=${selected.name}';
  }

  @override
  bool operator ==(Object other) {
    return other is GroupPaymentsAppLinkTarget &&
        other.groupId == groupId &&
        other.tab == tab;
  }

  @override
  int get hashCode => Object.hash(runtimeType, groupId, tab);

  @override
  String toString() => 'GroupPaymentsAppLinkTarget($groupId, tab: $tab)';
}

/// Expense detail link for [groupId] and [expenseId].
@immutable
final class ExpenseDetailAppLinkTarget extends AppLinkTarget {
  /// Creates an expense detail target.
  const new(this.groupId, this.expenseId);

  /// Group identifier.
  final String groupId;

  /// Expense identifier.
  final String expenseId;

  @override
  String get location =>
      '/groups/${Uri.encodeComponent(groupId)}/expenses/'
      '${Uri.encodeComponent(expenseId)}';

  @override
  bool operator ==(Object other) {
    return other is ExpenseDetailAppLinkTarget &&
        other.groupId == groupId &&
        other.expenseId == expenseId;
  }

  @override
  int get hashCode => Object.hash(runtimeType, groupId, expenseId);

  @override
  String toString() => 'ExpenseDetailAppLinkTarget($groupId, $expenseId)';
}

/// Group settings link for [groupId].
@immutable
final class GroupSettingsAppLinkTarget extends AppLinkTarget {
  /// Creates a group settings target.
  const new(this.groupId);

  /// Group identifier.
  final String groupId;

  @override
  String get location => '/groups/${Uri.encodeComponent(groupId)}/settings';

  @override
  bool operator ==(Object other) {
    return other is GroupSettingsAppLinkTarget && other.groupId == groupId;
  }

  @override
  int get hashCode => Object.hash(runtimeType, groupId);

  @override
  String toString() => 'GroupSettingsAppLinkTarget($groupId)';
}

/// Group stats link for [groupId].
@immutable
final class GroupStatsAppLinkTarget extends AppLinkTarget {
  /// Creates a group stats target.
  const new(this.groupId);

  /// Group identifier.
  final String groupId;

  @override
  String get location => '/groups/${Uri.encodeComponent(groupId)}/stats';

  @override
  bool operator ==(Object other) {
    return other is GroupStatsAppLinkTarget && other.groupId == groupId;
  }

  @override
  int get hashCode => Object.hash(runtimeType, groupId);

  @override
  String toString() => 'GroupStatsAppLinkTarget($groupId)';
}

/// Friend detail link for [userId].
@immutable
final class FriendDetailAppLinkTarget extends AppLinkTarget {
  /// Creates a friend detail target.
  const new(this.userId);

  /// Friend user identifier.
  final String userId;

  @override
  String get location => '/friends/${Uri.encodeComponent(userId)}';

  @override
  bool operator ==(Object other) {
    return other is FriendDetailAppLinkTarget && other.userId == userId;
  }

  @override
  int get hashCode => Object.hash(runtimeType, userId);

  @override
  String toString() => 'FriendDetailAppLinkTarget($userId)';
}

/// Fallback target for unsupported or unknown links.
@immutable
final class UnknownAppLinkTarget extends AppLinkTarget {
  /// Creates an unknown target for [uri].
  const new(this.uri);

  /// Original unsupported URI; never logged.
  final Uri uri;

  @override
  String get location => '/';

  @override
  bool get isUnknown => true;

  @override
  bool operator ==(Object other) {
    return other is UnknownAppLinkTarget && other.uri == uri;
  }

  @override
  int get hashCode => Object.hash(runtimeType, uri);

  @override
  String toString() => 'UnknownAppLinkTarget(<redacted>)';
}

/// Parses an incoming `teilo://` or universal link into a typed target.
AppLinkTarget parseAppLink(Uri uri) {
  final List<String> segments;
  if (uri.scheme == 'teilo') {
    segments = <String>[
      if (uri.host.isNotEmpty) uri.host,
      ...uri.pathSegments.where((segment) => segment.isNotEmpty),
    ];
  } else if (uri.scheme.isEmpty ||
      uri.scheme == 'https' ||
      uri.scheme == 'http') {
    segments = uri.pathSegments
        .where((segment) => segment.isNotEmpty)
        .toList(growable: false);
  } else {
    return UnknownAppLinkTarget(uri);
  }

  if (segments.isEmpty) {
    return const HomeAppLinkTarget();
  }

  switch (segments) {
    case <String>['invite', final token] when token.isNotEmpty:
      return InviteAppLinkTarget(token);
    case <String>['join', final token] when token.isNotEmpty:
      return JoinAppLinkTarget(token);
    case <String>['auth', 'callback']:
      return AuthCallbackAppLinkTarget(query: uri.query);
    case <String>['reset-password']:
      return ResetPasswordAppLinkTarget(query: uri.query);
    case <String>['groups', final groupId] when groupId.isNotEmpty:
      return GroupDetailAppLinkTarget(
        groupId,
        tab: _parseGroupTab(uri.queryParameters['tab']),
      );
    case <String>['groups', final groupId, 'payments'] when groupId.isNotEmpty:
      return GroupPaymentsAppLinkTarget(
        groupId,
        tab: _parseGroupTab(uri.queryParameters['tab']),
      );
    case <String>['groups', final groupId, 'expenses', final expenseId]
        when groupId.isNotEmpty && expenseId.isNotEmpty:
      return ExpenseDetailAppLinkTarget(groupId, expenseId);
    case <String>['groups', final groupId, 'settings'] when groupId.isNotEmpty:
      return GroupSettingsAppLinkTarget(groupId);
    case <String>['groups', final groupId, 'stats'] when groupId.isNotEmpty:
      return GroupStatsAppLinkTarget(groupId);
    case <String>['friends', final userId] when userId.isNotEmpty:
      return FriendDetailAppLinkTarget(userId);
    default:
      return UnknownAppLinkTarget(uri);
  }
}

GroupLinkTab? _parseGroupTab(String? raw) {
  return switch (raw) {
    'balances' => GroupLinkTab.balances,
    'payments' => GroupLinkTab.payments,
    _ => null,
  };
}

/// Builds the in-app deep link for an FCM data message payload.
String deepLinkForNotification(Map<String, String> data) {
  final type = data['type'];
  final groupId = data['group_id'];
  if (groupId == null || groupId.isEmpty) {
    return '/groups';
  }
  final groupSegment = Uri.encodeComponent(groupId);
  final expenseId = data['expense_id'];

  switch (type) {
    case 'settlement_recorded':
      return '/groups/$groupSegment/payments';
    case 'expense_added':
    case 'expense_updated':
    case 'expense_deleted':
    case 'comment_added':
      if (expenseId != null && expenseId.isNotEmpty) {
        return '/groups/$groupSegment/expenses/'
            '${Uri.encodeComponent(expenseId)}';
      }
      return '/groups/$groupSegment';
    case 'member_joined':
      return '/groups/$groupSegment';
    default:
      return '/groups';
  }
}
