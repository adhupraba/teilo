import 'dart:math' as math;

import 'package:teilo/core/api/failures.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/features/common/presentation/notice_copy.dart';
import 'package:teilo/features/groups/data/invites_repository.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Reason a Leave group action is blocked or available.
enum LeaveBlockReason {
  /// Action is available.
  none,

  /// Caller is no longer an active member (read-only group).
  unavailable,

  /// Caller is the only active member.
  onlyMember,

  /// Caller has a non-zero pairwise balance with another member.
  nonZeroBalance,
}

/// Reason a Delete group action is blocked or available.
enum DeleteBlockReason {
  /// Action is available.
  none,

  /// Caller is no longer an active member (read-only group).
  unavailable,

  /// Caller is not the group owner.
  notOwner,

  /// Group has expense or settlement rows (soft-deleted included).
  hasRows,
}

/// Returns why leaving [activeMemberCount] member group is blocked.
LeaveBlockReason leaveBlockReason({
  required bool left,
  required int activeMemberCount,
  required bool pairwiseZero,
}) {
  if (left) {
    return LeaveBlockReason.unavailable;
  }
  if (activeMemberCount <= 1) {
    return LeaveBlockReason.onlyMember;
  }
  if (!pairwiseZero) {
    return LeaveBlockReason.nonZeroBalance;
  }
  return LeaveBlockReason.none;
}

/// Returns why deleting the group is blocked.
DeleteBlockReason deleteBlockReason({
  required bool left,
  required bool isOwner,
  required bool hasAnyRows,
}) {
  if (left) {
    return DeleteBlockReason.unavailable;
  }
  if (!isOwner) {
    return DeleteBlockReason.notOwner;
  }
  if (hasAnyRows) {
    return DeleteBlockReason.hasRows;
  }
  return DeleteBlockReason.none;
}

/// Whether the caller may remove [memberUserId] from the group.
bool canRemoveGroupMember({
  required bool isOwner,
  required bool left,
  required String actorUserId,
  required String memberUserId,
  required bool memberIsActive,
  required bool pairwiseZero,
  required bool hasHistory,
}) {
  return isOwner &&
      !left &&
      actorUserId != memberUserId &&
      memberIsActive &&
      pairwiseZero &&
      !hasHistory;
}

/// Extracts a stable server problem code from a typed API failure.
String? failureProblemCode(Object error) {
  return switch (error) {
    ValidationFailure(:final problem) => problem.code,
    ConflictFailure(:final problem) => problem.code,
    _ => null,
  };
}

/// Maps an action failure to localized notice copy.
String failureNoticeMessage(AppLocalizations l10n, Object error) {
  return problemNoticeCopy(l10n, failureProblemCode(error)) ??
      l10n.errorUnknown;
}

/// Rounds an active invite's remaining lifetime up to whole days.
///
/// Positive lifetimes shorter than an hour round up to 1 day rather than 0;
/// already-expired links return 0 (expired links are pruned before display).
int inviteRemainingDays(DateTime expiresAt, DateTime nowUtc) {
  final difference = expiresAt.toUtc().difference(nowUtc.toUtc());
  if (difference.inMicroseconds <= 0) {
    return 0;
  }
  return math.max(1, (difference.inHours + 23) ~/ 24);
}

/// Formats the share metadata line for an active [link] at [nowUtc].
String inviteExpiryMetaText(
  AppLocalizations l10n,
  InviteLink link,
  DateTime nowUtc,
) {
  final days = inviteRemainingDays(link.expiresAt, nowUtc);
  return l10n.inviteExpiryMeta(days, link.uses, link.maxUses);
}

/// Resolves a display name for a member row, preferring the cached profile.
String memberDisplayName({
  required String userId,
  required String currentUserId,
  required Map<String, Profile> profiles,
  required AppLocalizations l10n,
}) {
  final profile = profiles[userId];
  if (profile != null && profile.displayName.isNotEmpty) {
    return profile.displayName;
  }
  return userId == currentUserId
      ? l10n.groupsYouName
      : l10n.groupsUnknownMember;
}

/// Resolves the owner line shown above settings and members headers.
String ownerLineText({
  required String ownerUserId,
  required String currentUserId,
  required Map<String, Profile> profiles,
  required AppLocalizations l10n,
}) {
  if (ownerUserId == currentUserId) {
    return l10n.settingsOwnerYou;
  }
  return l10n.settingsOwnerName(
    memberDisplayName(
      userId: ownerUserId,
      currentUserId: currentUserId,
      profiles: profiles,
      l10n: l10n,
    ),
  );
}
