// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Teilo';

  @override
  String get bootOpening => 'Opening ledger';

  @override
  String get done => 'Done';

  @override
  String get ok => 'OK';

  @override
  String get dismiss => 'Dismiss';

  @override
  String get clearSearch => 'Clear search';

  @override
  String get keypadCentsHint => 'Typed in cents · always exact';

  @override
  String get keypadWholeHint => 'Typed in yen · no decimals';

  @override
  String get keypadDelete => 'Delete';

  @override
  String get stepperDecrease => 'Decrease';

  @override
  String get stepperIncrease => 'Increase';

  @override
  String get tabGroups => 'Groups';

  @override
  String get tabFriends => 'Friends';

  @override
  String get tabActivity => 'Activity';

  @override
  String get tabAccount => 'Account';

  @override
  String get welcomeTagline =>
      'Split expenses with friends, offline-first, in each group’s own currency.';

  @override
  String get welcomeBack => 'Welcome back';

  @override
  String get signIn => 'Sign in';

  @override
  String get createAccount => 'Create an account';

  @override
  String get signUpTitle => 'Create account';

  @override
  String get checkEmailTitle => 'Check your email';

  @override
  String get forgotPasswordTitle => 'Forgot password';

  @override
  String get resetPasswordTitle => 'Reset password';

  @override
  String get serverAddressTitle => 'Server address';

  @override
  String get serverUnreachable => 'Can\'t reach the server';

  @override
  String get serverUnreachableBody =>
      'Check your connection or enter the server address again.';

  @override
  String get retry => 'Retry';

  @override
  String get placeholderComingSoon => 'Coming soon';

  @override
  String get groupDetailTitle => 'Group detail';

  @override
  String get expenseDetailTitle => 'Expense detail';

  @override
  String get settleUpTitle => 'Settle up';

  @override
  String get groupStatsTitle => 'Group stats';

  @override
  String get groupSettingsTitle => 'Group settings';

  @override
  String get membersInvitesTitle => 'Members & invites';

  @override
  String get friendDetailTitle => 'Friend detail';

  @override
  String get profileTitle => 'Profile';

  @override
  String get notificationsTitle => 'Notifications';

  @override
  String get leftGroupsTitle => 'Left groups';

  @override
  String get aboutTitle => 'About';

  @override
  String get joinInvitedTitle => 'You\'re invited';

  @override
  String get inviteExpiredTitle => 'This invite has expired';

  @override
  String get authCallbackTitle => 'Confirming your email';

  @override
  String get pageNotFoundTitle => 'Page not found';

  @override
  String get pageNotFoundBody => 'That link doesn\'t lead anywhere in Teilo.';
}
