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
