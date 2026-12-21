import 'package:flutter/foundation.dart' show immutable;
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/sync/conflict.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Returns the stable server problem code carried by [event], if any.
///
/// The shared notice formatter (and Task 12's overlay) uses this to show the
/// specific `ui-spec.md` §5.35 copy for rejected mutations, while falling back
/// to generic conflict/validation copy for other codes.
String? noticeProblemCode(NoticeEvent event) {
  return switch (event) {
    ConflictNotice(:final problemCode) => problemCode,
    ValidationRejectedNotice(:final problemCode) => problemCode,
    _ => null,
  };
}

/// Maps a server problem code to its dedicated localised notice copy.
///
/// Returns `null` when the code has no dedicated copy and the caller should
/// use generic conflict or validation copy.
String? problemNoticeCopy(AppLocalizations l10n, String? problemCode) {
  return switch (problemCode) {
    'member_limit_reached' => l10n.membersErrorMemberLimit,
    'balance_not_zero' => l10n.membersErrorBalanceNotZero,
    'group_not_empty' => l10n.settingsErrorGroupNotEmpty,
    'group_currency_locked' => l10n.settingsErrorCurrencyLocked,
    _ => null,
  };
}

/// Returns the dedicated §5.35 notice copy for [event], when its problem code
/// has one, otherwise `null`.
String? problemNoticeCopyForEvent(AppLocalizations l10n, NoticeEvent event) {
  return problemNoticeCopy(l10n, noticeProblemCode(event));
}

/// Localised success copy for local group lifecycle notices.
String? groupLifecycleNoticeCopy(AppLocalizations l10n, NoticeEvent event) {
  return switch (event) {
    GroupLeftNotice(:final groupName) => l10n.groupLeftNotice(groupName),
    GroupDeletedNotice(:final groupName) => l10n.groupDeletedNotice(groupName),
    _ => null,
  };
}

/// Localised copy for account lifecycle notices.
String? accountNoticeCopy(AppLocalizations l10n, NoticeEvent event) {
  return switch (event) {
    ProfileSavedNotice() => l10n.profileSavedNotice,
    AccountDeletedNotice() => l10n.accountDeletedNotice,
    AccountDeleteFailedNotice(:final offline) =>
      offline ? l10n.accountDeleteError : l10n.accountDeleteServerError,
    _ => null,
  };
}

/// Locally resolved display names referenced by a typed [NoticeEvent].
@immutable
class NoticeNames {
  /// Creates resolved notice names.
  const new({this.actorName, this.itemName});

  /// Display name of the actor that changed an item, when known.
  final String? actorName;

  /// Display label of the item affected by a conflict, when known.
  final String? itemName;
}

Future<String> _profileName(
  AppDatabase db,
  String userId,
  AppLocalizations l10n,
) async {
  final row = await (db.select(
    db.profiles,
  )..where((profile) => profile.id.equals(userId))).getSingleOrNull();
  final name = row?.displayName.trim() ?? '';
  return name.isEmpty ? l10n.groupsUnknownMember : name;
}

Future<String?> _expenseDescription(AppDatabase db, String? id) async {
  if (id == null || id.isEmpty) {
    return null;
  }
  final row = await (db.select(
    db.expenses,
  )..where((expense) => expense.id.equals(id))).getSingleOrNull();
  final description = row?.description.trim() ?? '';
  return description.isEmpty ? null : description;
}

Future<String?> _settlementLabel(
  AppDatabase db,
  String? id,
  AppLocalizations l10n,
) async {
  if (id == null || id.isEmpty) {
    return null;
  }
  final row = await (db.select(
    db.settlements,
  )..where((settlement) => settlement.id.equals(id))).getSingleOrNull();
  if (row == null) {
    return null;
  }
  final from = await _profileName(db, row.fromUserId, l10n);
  final to = await _profileName(db, row.toUserId, l10n);
  return l10n.syncOutboxSettlementItem(from, to);
}

Future<String?> _commentItemLabel(
  AppDatabase db,
  String? id,
  AppLocalizations l10n,
) async {
  if (id == null || id.isEmpty) {
    return null;
  }
  final row = await (db.select(
    db.comments,
  )..where((comment) => comment.id.equals(id))).getSingleOrNull();
  if (row == null) {
    return null;
  }
  final description = await _expenseDescription(db, row.expenseId);
  if (description != null) {
    return description;
  }
  final body = row.body.trim();
  return body.isEmpty ? null : body;
}

Future<String?> _groupName(AppDatabase db, String? id) async {
  if (id == null || id.isEmpty) {
    return null;
  }
  final row = await (db.select(
    db.groups,
  )..where((group) => group.id.equals(id))).getSingleOrNull();
  final name = row?.name.trim() ?? '';
  return name.isEmpty ? null : name;
}

/// Resolves local actor and item display names needed to format [event].
Future<NoticeNames> resolveNoticeNames({
  required AppDatabase db,
  required NoticeEvent event,
  required AppLocalizations l10n,
}) async {
  if (event is! ConflictNotice) {
    return const NoticeNames();
  }
  String? actorName;
  final actorId = event.actorUserId;
  if (actorId != null && actorId.isNotEmpty) {
    final row = await (db.select(
      db.profiles,
    )..where((profile) => profile.id.equals(actorId))).getSingleOrNull();
    final name = row?.displayName.trim() ?? '';
    if (name.isNotEmpty) {
      actorName = name;
    }
  }
  String? itemName;
  final entityId = event.entityId;
  switch (event.entityType) {
    case 'expense':
      itemName = await _expenseDescription(db, entityId);
    case 'settlement':
      itemName = await _settlementLabel(db, entityId, l10n);
    case 'group':
      itemName = await _groupName(db, entityId ?? event.groupId);
    case 'profile':
      if (entityId != null && entityId.isNotEmpty) {
        final row = await (db.select(
          db.profiles,
        )..where((profile) => profile.id.equals(entityId))).getSingleOrNull();
        final name = row?.displayName.trim() ?? '';
        if (name.isNotEmpty) {
          itemName = name;
        }
      }
    case 'comment':
      itemName = await _commentItemLabel(db, entityId, l10n);
    case 'group_member':
      if (entityId != null && entityId.isNotEmpty) {
        itemName = await _profileName(db, entityId, l10n);
      }
  }
  return NoticeNames(actorName: actorName, itemName: itemName);
}

/// Formats any typed [NoticeEvent] into localised copy for the notice toast.
String noticeCopyForEvent(
  AppLocalizations l10n,
  NoticeEvent event, {
  NoticeNames names = const NoticeNames(),
}) {
  final problem = problemNoticeCopyForEvent(l10n, event);
  if (problem != null) {
    return problem;
  }
  final groupLifecycle = groupLifecycleNoticeCopy(l10n, event);
  if (groupLifecycle != null) {
    return groupLifecycle;
  }
  final account = accountNoticeCopy(l10n, event);
  if (account != null) {
    return account;
  }
  return switch (event) {
    ConflictNotice() => l10n.noticeConflict(
      names.itemName ?? l10n.noticeFallbackItem,
      names.actorName ?? l10n.groupsUnknownMember,
    ),
    ValidationRejectedNotice() => l10n.errorUnknown,
    ForbiddenNotice() => l10n.errorUnknown,
    AlreadyExistsNotice() => l10n.errorUnknown,
    NotFoundNotice() => l10n.errorUnknown,
    LeftGroupNotice(:final entityType, :final entityId) =>
      entityType != null || entityId != null
          ? l10n.noticeLeftGroupRejected
          : l10n.noticeLeftGroup,
    GroupLeftNotice(:final groupName) => l10n.groupLeftNotice(groupName),
    GroupDeletedNotice(:final groupName) => l10n.groupDeletedNotice(groupName),
    RefreshFromServerNotice() => l10n.noticeRefreshedFromServer,
    ServerSavedNotice() => l10n.serverSavedNotice,
    ServerChangedNotice() => l10n.serverChangedNotice,
    ConfirmationEmailResentNotice(:final email) =>
      l10n.confirmationResentNotice(email),
    ProfileSavedNotice() => l10n.profileSavedNotice,
    AccountDeletedNotice() => l10n.accountDeletedNotice,
    AccountDeleteFailedNotice(:final offline) =>
      offline ? l10n.accountDeleteError : l10n.accountDeleteServerError,
    SyncFailedNotice() => l10n.syncFailedNotice,
    SignOutFailedNotice() => l10n.signOutFailedNotice,
    SignedOutDiscardedNotice() => l10n.signedOutDiscardedNotice,
    NotificationTargetUnavailableNotice() =>
      l10n.noticeNotificationTargetUnavailable,
  };
}
