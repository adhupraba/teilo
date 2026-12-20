import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('en')];

  /// Application name shown in the OS task switcher and on the boot surface.
  ///
  /// In en, this message translates to:
  /// **'Teilo'**
  String get appTitle;

  /// Progress label on the boot screen while local data opens.
  ///
  /// In en, this message translates to:
  /// **'Opening ledger'**
  String get bootOpening;

  /// Generic confirm/dismiss label for sheets and keypads.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get done;

  /// Generic acknowledgement button on a notice toast.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get ok;

  /// Semantic label for the scrim button that dismisses a modal sheet.
  ///
  /// In en, this message translates to:
  /// **'Dismiss'**
  String get dismiss;

  /// Semantic label for the clear button inside a search bar.
  ///
  /// In en, this message translates to:
  /// **'Clear search'**
  String get clearSearch;

  /// Amount keypad header hint for currencies with minor units.
  ///
  /// In en, this message translates to:
  /// **'Typed in cents · always exact'**
  String get keypadCentsHint;

  /// Amount keypad header hint for zero-decimal currencies.
  ///
  /// In en, this message translates to:
  /// **'Typed in yen · no decimals'**
  String get keypadWholeHint;

  /// Semantic label for the amount keypad delete key.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get keypadDelete;

  /// Default semantic label for the decrement button on a stepper.
  ///
  /// In en, this message translates to:
  /// **'Decrease'**
  String get stepperDecrease;

  /// Default semantic label for the increment button on a stepper.
  ///
  /// In en, this message translates to:
  /// **'Increase'**
  String get stepperIncrease;

  /// Navigation tab label and root screen title for the Groups tab.
  ///
  /// In en, this message translates to:
  /// **'Groups'**
  String get tabGroups;

  /// Navigation tab label and root screen title for the Friends tab.
  ///
  /// In en, this message translates to:
  /// **'Friends'**
  String get tabFriends;

  /// Navigation tab label and root screen title for the Activity tab.
  ///
  /// In en, this message translates to:
  /// **'Activity'**
  String get tabActivity;

  /// Navigation tab label and root screen title for the Account tab.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get tabAccount;

  /// Supporting lede on the Welcome screen.
  ///
  /// In en, this message translates to:
  /// **'Split expenses with friends, offline-first, in each group’s own currency.'**
  String get welcomeTagline;

  /// Mono kicker on the Sign in screen.
  ///
  /// In en, this message translates to:
  /// **'Welcome back'**
  String get welcomeBack;

  /// Primary sign-in action and Sign in screen title.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get signIn;

  /// Secondary action on Welcome and Sign in leading to Sign up.
  ///
  /// In en, this message translates to:
  /// **'Create an account'**
  String get createAccount;

  /// Heading on the Sign up screen.
  ///
  /// In en, this message translates to:
  /// **'Create account'**
  String get signUpTitle;

  /// Heading on the Check email screen.
  ///
  /// In en, this message translates to:
  /// **'Check your email'**
  String get checkEmailTitle;

  /// Heading on the Forgot password screen.
  ///
  /// In en, this message translates to:
  /// **'Forgot password'**
  String get forgotPasswordTitle;

  /// Heading on the Reset password screen.
  ///
  /// In en, this message translates to:
  /// **'Reset password'**
  String get resetPasswordTitle;

  /// Heading on the Server address screen.
  ///
  /// In en, this message translates to:
  /// **'Server address'**
  String get serverAddressTitle;

  /// Error strip title shown on Welcome when boot cannot reach the server.
  ///
  /// In en, this message translates to:
  /// **'Can\'t reach the server'**
  String get serverUnreachable;

  /// Supporting copy under the server unreachable error strip.
  ///
  /// In en, this message translates to:
  /// **'Check your connection or enter the server address again.'**
  String get serverUnreachableBody;

  /// Retry button label for failed network or boot operations.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// Temporary placeholder body copy for routes implemented in a later phase.
  ///
  /// In en, this message translates to:
  /// **'Coming soon'**
  String get placeholderComingSoon;

  /// Placeholder title for the Group detail route.
  ///
  /// In en, this message translates to:
  /// **'Group detail'**
  String get groupDetailTitle;

  /// Placeholder title for the Expense detail route.
  ///
  /// In en, this message translates to:
  /// **'Expense detail'**
  String get expenseDetailTitle;

  /// Placeholder title for the Settle up route.
  ///
  /// In en, this message translates to:
  /// **'Settle up'**
  String get settleUpTitle;

  /// Placeholder title for the Group stats route.
  ///
  /// In en, this message translates to:
  /// **'Group stats'**
  String get groupStatsTitle;

  /// Placeholder title for the Group settings route.
  ///
  /// In en, this message translates to:
  /// **'Group settings'**
  String get groupSettingsTitle;

  /// Placeholder title for the Members and invites route.
  ///
  /// In en, this message translates to:
  /// **'Members & invites'**
  String get membersInvitesTitle;

  /// Placeholder title for the Friend detail route.
  ///
  /// In en, this message translates to:
  /// **'Friend detail'**
  String get friendDetailTitle;

  /// Placeholder title for the Profile route.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get profileTitle;

  /// Placeholder title for the Notification settings route.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get notificationsTitle;

  /// Placeholder title for the Left groups route.
  ///
  /// In en, this message translates to:
  /// **'Left groups'**
  String get leftGroupsTitle;

  /// Placeholder title for the About route.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get aboutTitle;

  /// Placeholder title for the Join group preview route.
  ///
  /// In en, this message translates to:
  /// **'You\'re invited'**
  String get joinInvitedTitle;

  /// Generic heading on the invite error route.
  ///
  /// In en, this message translates to:
  /// **'This invite has expired'**
  String get inviteExpiredTitle;

  /// Placeholder title for the auth callback route.
  ///
  /// In en, this message translates to:
  /// **'Confirming your email'**
  String get authCallbackTitle;

  /// Fallback heading shown when a route cannot be resolved.
  ///
  /// In en, this message translates to:
  /// **'Page not found'**
  String get pageNotFoundTitle;

  /// Fallback supporting copy for an unresolved route.
  ///
  /// In en, this message translates to:
  /// **'That link doesn\'t lead anywhere in Teilo.'**
  String get pageNotFoundBody;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
