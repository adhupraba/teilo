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

  /// Full supporting lede on the Welcome screen.
  ///
  /// In en, this message translates to:
  /// **'Split expenses with friends, offline-first, in each group’s own currency. Money that is always right.'**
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

  /// Centered top-bar label while an unknown group snapshot loads.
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

  /// Semantic label for the Group stats key and route.
  ///
  /// In en, this message translates to:
  /// **'Group stats'**
  String get groupStatsTitle;

  /// Group settings screen title and settings key semantic label.
  ///
  /// In en, this message translates to:
  /// **'Group settings'**
  String get groupSettingsTitle;

  /// Members and invites screen title and row label.
  ///
  /// In en, this message translates to:
  /// **'Members & invites'**
  String get membersInvitesTitle;

  /// Centered top-bar label on the Friend detail screen.
  ///
  /// In en, this message translates to:
  /// **'Friend'**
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

  /// Mono brand label on the Join group preview screen.
  ///
  /// In en, this message translates to:
  /// **'You\'re invited'**
  String get joinInvitedTitle;

  /// Inline loading label while the invite preview is fetched.
  ///
  /// In en, this message translates to:
  /// **'Loading invite…'**
  String get joinLoading;

  /// Centered lede under the group name on Join group preview.
  ///
  /// In en, this message translates to:
  /// **'{name} invited you to join this group.'**
  String joinLede(String name);

  /// Left label on the Members row of the Join preview info tile.
  ///
  /// In en, this message translates to:
  /// **'Members'**
  String get joinMembersLabel;

  /// Member count after accepting the invite, shown beside the avatar stack.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 member after you join} other{{count} members after you join}}'**
  String joinMembersAfterJoin(int count);

  /// Left label on the Currency row of the Join preview info tile.
  ///
  /// In en, this message translates to:
  /// **'Currency'**
  String get joinCurrencyLabel;

  /// Currency row value naming the group's single currency.
  ///
  /// In en, this message translates to:
  /// **'{code} · one currency for this group'**
  String joinCurrencyValue(String code);

  /// Left label on the Signed in as row of the Join preview info tile.
  ///
  /// In en, this message translates to:
  /// **'Signed in as'**
  String get joinSignedInAs;

  /// Fallback for the signed-in email when the session has no email available.
  ///
  /// In en, this message translates to:
  /// **'your account'**
  String get joinSignedInFallback;

  /// Primary CTA on Join group preview naming the target group.
  ///
  /// In en, this message translates to:
  /// **'Join {group}'**
  String joinCta(String group);

  /// Busy CTA label while accepting an invite.
  ///
  /// In en, this message translates to:
  /// **'Joining…'**
  String get joinJoining;

  /// Tall secondary key on Join group preview that returns to Groups.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get joinNotNow;

  /// Centered note at the bottom of Join group preview.
  ///
  /// In en, this message translates to:
  /// **'Joining makes you an active member. You’ll see expenses, balances and payments in {currency} only.'**
  String joinNote(String currency);

  /// Inline error card when the invite preview cannot be fetched offline or on the network.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load this invite. Check your connection and try again.'**
  String get joinNetworkError;

  /// Inline error card when accepting the invite fails offline or on the network.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t join the group. Check your connection and try again.'**
  String get joinJoinError;

  /// Generic heading on the expired/revoked/exhausted invite error screen.
  ///
  /// In en, this message translates to:
  /// **'This invite has expired'**
  String get inviteExpiredTitle;

  /// Generic copy on the expired invite error screen, with no inviter or group data.
  ///
  /// In en, this message translates to:
  /// **'The link is expired, revoked or has reached its maximum number of uses. Ask a group member for a new link.'**
  String get inviteExpiredBody;

  /// Centered note under the invite error screen actions.
  ///
  /// In en, this message translates to:
  /// **'Invite links expire after 7 days by default and can be revoked at any time by any member of the group.'**
  String get inviteExpiredNote;

  /// Heading on the invalid invite link error screen.
  ///
  /// In en, this message translates to:
  /// **'This invite link doesn\'t work'**
  String get inviteInvalidTitle;

  /// Generic copy on the invalid invite link error screen, with no group data.
  ///
  /// In en, this message translates to:
  /// **'The link is invalid or no longer available. Ask a group member for a new link.'**
  String get inviteInvalidBody;

  /// Action on the invite error screen returning to the Groups tab.
  ///
  /// In en, this message translates to:
  /// **'Back to Groups'**
  String get inviteBackToGroups;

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

  /// Single letter inside the Welcome brandmark tile.
  ///
  /// In en, this message translates to:
  /// **'T'**
  String get brandMarkLetter;

  /// Mono brand line beside the Welcome brandmark.
  ///
  /// In en, this message translates to:
  /// **'Teilo · expense splitting'**
  String get welcomeBrandKicker;

  /// Signal-coloured full stop after the Welcome wordmark.
  ///
  /// In en, this message translates to:
  /// **'.'**
  String get welcomeWordmarkDot;

  /// Kicker on the Welcome paper bento card.
  ///
  /// In en, this message translates to:
  /// **'One currency per group'**
  String get welcomeBentoKicker;

  /// Hero copy on the Welcome paper bento card.
  ///
  /// In en, this message translates to:
  /// **'Nothing converted, nothing guessed.'**
  String get welcomeBentoTitle;

  /// Kicker on the Welcome offline mini tile.
  ///
  /// In en, this message translates to:
  /// **'Offline first'**
  String get welcomeBentoOfflineKicker;

  /// Value on the Welcome offline mini tile.
  ///
  /// In en, this message translates to:
  /// **'0 ms'**
  String get welcomeBentoOfflineValue;

  /// Caption on the Welcome offline mini tile.
  ///
  /// In en, this message translates to:
  /// **'waits on the network'**
  String get welcomeBentoOfflineCaption;

  /// Kicker on the Welcome signal mini tile.
  ///
  /// In en, this message translates to:
  /// **'Exact'**
  String get welcomeBentoExactKicker;

  /// Currency symbol on the Welcome signal mini tile.
  ///
  /// In en, this message translates to:
  /// **'€'**
  String get welcomeBentoExactSymbol;

  /// Caption on the Welcome signal mini tile.
  ///
  /// In en, this message translates to:
  /// **'integer minor units'**
  String get welcomeBentoExactCaption;

  /// Quiet server entry showing the current server host.
  ///
  /// In en, this message translates to:
  /// **'Server · {host}'**
  String welcomeServerEntry(String host);

  /// Left footer label on Welcome.
  ///
  /// In en, this message translates to:
  /// **'Open source · MIT'**
  String get welcomeFooterOpenSource;

  /// Right footer label on Welcome.
  ///
  /// In en, this message translates to:
  /// **'No telemetry'**
  String get welcomeFooterNoTelemetry;

  /// Semantic label for top-bar back keys.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get back;

  /// Cancel action on compact confirmation sheets.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// Kicker above the Sign in heading.
  ///
  /// In en, this message translates to:
  /// **'Your groups are on this device'**
  String get signInKicker;

  /// Label for email fields.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get emailLabel;

  /// Label for password fields.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get passwordLabel;

  /// Placeholder for email fields.
  ///
  /// In en, this message translates to:
  /// **'you@example.com'**
  String get emailPlaceholder;

  /// Placeholder for password fields.
  ///
  /// In en, this message translates to:
  /// **'••••••••'**
  String get passwordPlaceholder;

  /// Link to the Forgot password screen from Sign in.
  ///
  /// In en, this message translates to:
  /// **'Forgot password?'**
  String get forgotPasswordLink;

  /// Busy label on the Sign in CTA.
  ///
  /// In en, this message translates to:
  /// **'Signing in…'**
  String get signingIn;

  /// Divider label above social sign-in keys.
  ///
  /// In en, this message translates to:
  /// **'or continue with'**
  String get orContinueWith;

  /// Google sign-in key on Sign in and Sign up.
  ///
  /// In en, this message translates to:
  /// **'Continue with Google'**
  String get continueWithGoogle;

  /// Apple sign-in key on Sign in and Sign up.
  ///
  /// In en, this message translates to:
  /// **'Continue with Apple'**
  String get continueWithApple;

  /// Swap-line prompt on Sign in.
  ///
  /// In en, this message translates to:
  /// **'New to Teilo?'**
  String get newToTeilo;

  /// Legal note at the bottom of Sign in.
  ///
  /// In en, this message translates to:
  /// **'By continuing you agree to the MIT-licensed app’s terms. Teilo has no analytics or tracking.'**
  String get signInLegalNote;

  /// Validation error for an empty email field.
  ///
  /// In en, this message translates to:
  /// **'Enter your email.'**
  String get errorEnterEmail;

  /// Validation error for an invalid email address.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid email address.'**
  String get errorInvalidEmail;

  /// Validation error for an empty password field.
  ///
  /// In en, this message translates to:
  /// **'Enter your password.'**
  String get errorEnterPassword;

  /// Inline sign-in error for invalid credentials.
  ///
  /// In en, this message translates to:
  /// **'Email or password is incorrect'**
  String get errorInvalidCredentials;

  /// Inline error when the email is not confirmed yet.
  ///
  /// In en, this message translates to:
  /// **'Confirm your email before signing in.'**
  String get errorEmailNotConfirmed;

  /// Inline sign-up error for a duplicate email.
  ///
  /// In en, this message translates to:
  /// **'An account with this email already exists — sign in instead.'**
  String get errorEmailInUse;

  /// Inline error when the password is too weak.
  ///
  /// In en, this message translates to:
  /// **'Use a password with at least 8 characters.'**
  String get errorWeakPassword;

  /// Inline auth error for rate limiting.
  ///
  /// In en, this message translates to:
  /// **'Too many attempts. Try again in a moment.'**
  String get errorRateLimited;

  /// Inline network error for auth operations.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach the server. Check your connection and try again.'**
  String get errorNetwork;

  /// Fallback inline auth error.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Try again.'**
  String get errorUnknown;

  /// Validation error for an empty display name.
  ///
  /// In en, this message translates to:
  /// **'Enter your name.'**
  String get errorEnterName;

  /// Validation error for a display name longer than 80 characters.
  ///
  /// In en, this message translates to:
  /// **'Use 80 characters or fewer.'**
  String get errorNameTooLong;

  /// Validation error for a password shorter than 8 characters.
  ///
  /// In en, this message translates to:
  /// **'Use at least 8 characters.'**
  String get errorPasswordLength;

  /// Validation error when the two password fields differ.
  ///
  /// In en, this message translates to:
  /// **'Passwords do not match.'**
  String get errorPasswordMismatch;

  /// Mono top-bar label on Sign up.
  ///
  /// In en, this message translates to:
  /// **'Join Teilo'**
  String get signUpJoinKicker;

  /// Kicker above the Create account heading.
  ///
  /// In en, this message translates to:
  /// **'Email + password'**
  String get signUpKicker;

  /// Label for the display name field.
  ///
  /// In en, this message translates to:
  /// **'Display name'**
  String get displayNameLabel;

  /// Placeholder for the display name field.
  ///
  /// In en, this message translates to:
  /// **'Your name'**
  String get displayNamePlaceholder;

  /// Helper under the password field on Sign up.
  ///
  /// In en, this message translates to:
  /// **'At least 8 characters'**
  String get passwordHelper;

  /// Hint about email verification on Sign up.
  ///
  /// In en, this message translates to:
  /// **'We’ll send a confirmation link to your email if the server requires verification.'**
  String get signUpVerificationHint;

  /// Busy label on the Create account CTA.
  ///
  /// In en, this message translates to:
  /// **'Creating account…'**
  String get creatingAccount;

  /// Swap-line prompt on Sign up.
  ///
  /// In en, this message translates to:
  /// **'Already have an account?'**
  String get alreadyHaveAccount;

  /// Mono top-bar label on Check email.
  ///
  /// In en, this message translates to:
  /// **'Step 2 of 2'**
  String get checkEmailKicker;

  /// Body copy on Check email with the recipient email.
  ///
  /// In en, this message translates to:
  /// **'We sent a confirmation link to {email}. Open it on this device to finish signing in.'**
  String checkEmailBody(String email);

  /// Fallback recipient label when no email is available on Check email.
  ///
  /// In en, this message translates to:
  /// **'your email'**
  String get checkEmailGenericEmail;

  /// Resend confirmation email key on Check email.
  ///
  /// In en, this message translates to:
  /// **'Resend email'**
  String get resendEmail;

  /// Busy label while resending the confirmation email.
  ///
  /// In en, this message translates to:
  /// **'Sending email…'**
  String get resendingEmail;

  /// Link back to Sign in from Check email.
  ///
  /// In en, this message translates to:
  /// **'Use a different email'**
  String get useDifferentEmail;

  /// Note at the bottom of Check email.
  ///
  /// In en, this message translates to:
  /// **'The link opens Teilo through a deep link and returns you to your groups. Links expire after 24 hours.'**
  String get checkEmailNote;

  /// Notice after resending a confirmation email.
  ///
  /// In en, this message translates to:
  /// **'Confirmation email sent again to {email}.'**
  String confirmationResentNotice(String email);

  /// Inline error when resending the confirmation email fails.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t resend the email. Check your connection and try again.'**
  String get resendFailedNotice;

  /// Mono top-bar label on Forgot password.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get forgotPasswordTopKicker;

  /// Kicker above the Forgot password heading.
  ///
  /// In en, this message translates to:
  /// **'Account recovery'**
  String get forgotPasswordKicker;

  /// Intro copy on Forgot password.
  ///
  /// In en, this message translates to:
  /// **'Enter the email you use for Teilo. We’ll send a link to choose a new password.'**
  String get forgotPasswordLede;

  /// CTA on Forgot password.
  ///
  /// In en, this message translates to:
  /// **'Send reset link'**
  String get sendResetLink;

  /// Busy label on the Send reset link CTA.
  ///
  /// In en, this message translates to:
  /// **'Sending link…'**
  String get sendingResetLink;

  /// Link back to Sign in from Forgot password.
  ///
  /// In en, this message translates to:
  /// **'Back to sign in'**
  String get backToSignIn;

  /// Heading of the Forgot password sent state.
  ///
  /// In en, this message translates to:
  /// **'Check your inbox'**
  String get checkInboxTitle;

  /// Neutral sent copy on Forgot password.
  ///
  /// In en, this message translates to:
  /// **'If an account exists for {email}, a reset link is on its way. Open it on this device to choose a new password.'**
  String checkInboxBody(String email);

  /// Mono top-bar label on Reset password.
  ///
  /// In en, this message translates to:
  /// **'Reset link'**
  String get resetTopKicker;

  /// Kicker above the Reset password heading.
  ///
  /// In en, this message translates to:
  /// **'Choose a new password'**
  String get resetKicker;

  /// Label for the new password field.
  ///
  /// In en, this message translates to:
  /// **'New password'**
  String get newPasswordLabel;

  /// Label for the confirm password field.
  ///
  /// In en, this message translates to:
  /// **'Confirm password'**
  String get confirmPasswordLabel;

  /// Placeholder for the confirm password field.
  ///
  /// In en, this message translates to:
  /// **'Repeat the password'**
  String get confirmPasswordPlaceholder;

  /// CTA on Reset password.
  ///
  /// In en, this message translates to:
  /// **'Update password'**
  String get updatePassword;

  /// Busy label on the Update password CTA.
  ///
  /// In en, this message translates to:
  /// **'Updating…'**
  String get updatingPassword;

  /// Note at the bottom of Reset password.
  ///
  /// In en, this message translates to:
  /// **'This screen opens from the email deep link. If the link has expired, request a new one from Forgot password.'**
  String get resetNote;

  /// Heading of the Reset password success state.
  ///
  /// In en, this message translates to:
  /// **'Password updated'**
  String get passwordUpdatedTitle;

  /// Body copy of the Reset password success state.
  ///
  /// In en, this message translates to:
  /// **'Your password has been changed. Sign in with your new password on this device.'**
  String get passwordUpdatedBody;

  /// Action on the Reset password expired link card.
  ///
  /// In en, this message translates to:
  /// **'Request a new link'**
  String get requestNewLink;

  /// Mono top-bar label on Server address.
  ///
  /// In en, this message translates to:
  /// **'Connection'**
  String get serverKicker;

  /// Kicker above the Server address heading.
  ///
  /// In en, this message translates to:
  /// **'Self-hosters welcome'**
  String get serverSubKicker;

  /// Intro copy on Server address.
  ///
  /// In en, this message translates to:
  /// **'Point Teilo at any Teilo server. The app reads its public auth config from /v1/config before signing in.'**
  String get serverLede;

  /// Label for the Server URL field.
  ///
  /// In en, this message translates to:
  /// **'Server URL'**
  String get serverUrlLabel;

  /// Default server URL shown in the Server URL field.
  ///
  /// In en, this message translates to:
  /// **'https://api.teilo.app'**
  String get serverDefaultUrl;

  /// Kicker on the signed-in Server address warning card.
  ///
  /// In en, this message translates to:
  /// **'Before you change the server'**
  String get beforeChangeServer;

  /// Body of the signed-in Server address warning card.
  ///
  /// In en, this message translates to:
  /// **'Changing the server signs you out and wipes this device’s local data, including unsynced changes.'**
  String get changeServerWarning;

  /// Hint copy on Server address.
  ///
  /// In en, this message translates to:
  /// **'The hosted instance uses Supabase Auth for identity. To self-host, run one Go binary plus PostgreSQL and point this at it.'**
  String get serverHint;

  /// CTA on the signed-out Server address screen.
  ///
  /// In en, this message translates to:
  /// **'Use this server'**
  String get useThisServer;

  /// CTA on the signed-in Server address screen.
  ///
  /// In en, this message translates to:
  /// **'Change server'**
  String get changeServer;

  /// Note at the bottom of Server address.
  ///
  /// In en, this message translates to:
  /// **'The server address is saved on this device only. Nothing is sent until you continue.'**
  String get serverNote;

  /// Inline error when fetching the candidate server config fails.
  ///
  /// In en, this message translates to:
  /// **'Can\'t reach that server at /v1/config'**
  String get serverReachError;

  /// Inline validation error for an invalid server URL.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid https server address.'**
  String get serverUrlInvalidError;

  /// Busy label while validating a server address.
  ///
  /// In en, this message translates to:
  /// **'Checking server…'**
  String get serverValidating;

  /// Busy label while saving a server address.
  ///
  /// In en, this message translates to:
  /// **'Saving server…'**
  String get serverSaving;

  /// Notice after changing the server from a signed-in account.
  ///
  /// In en, this message translates to:
  /// **'Server changed. Sign in again.'**
  String get serverChangedNotice;

  /// Notice after saving a server while signed out.
  ///
  /// In en, this message translates to:
  /// **'Server saved. Sign in with an account on this server.'**
  String get serverSavedNotice;

  /// Mono kicker on the compact Confirm sheet.
  ///
  /// In en, this message translates to:
  /// **'Please confirm'**
  String get confirmKicker;

  /// Confirm title for leaving a group.
  ///
  /// In en, this message translates to:
  /// **'Leave {group}?'**
  String confirmLeaveTitle(String group);

  /// Confirm body for leaving a group.
  ///
  /// In en, this message translates to:
  /// **'The group will move to Left groups and become read-only on this device. Your history stays.'**
  String get confirmLeaveBody;

  /// Danger CTA for leaving a group.
  ///
  /// In en, this message translates to:
  /// **'Leave group'**
  String get confirmLeaveCta;

  /// Confirm title for deleting a group.
  ///
  /// In en, this message translates to:
  /// **'Delete {group}?'**
  String confirmDeleteGroupTitle(String group);

  /// Confirm body for deleting a group.
  ///
  /// In en, this message translates to:
  /// **'This permanently deletes the group. It is only allowed while the group has no expenses or payments.'**
  String get confirmDeleteGroupBody;

  /// Danger CTA for deleting a group.
  ///
  /// In en, this message translates to:
  /// **'Delete group'**
  String get confirmDeleteGroupCta;

  /// Confirm title for deleting an expense.
  ///
  /// In en, this message translates to:
  /// **'Delete this expense?'**
  String get confirmDeleteExpenseTitle;

  /// Confirm body for deleting an expense.
  ///
  /// In en, this message translates to:
  /// **'The expense disappears from lists and balances for everyone. Its history entry stays as deleted.'**
  String get confirmDeleteExpenseBody;

  /// Danger CTA for deleting an expense.
  ///
  /// In en, this message translates to:
  /// **'Delete expense'**
  String get confirmDeleteExpenseCta;

  /// Confirm title for deleting a payment.
  ///
  /// In en, this message translates to:
  /// **'Delete this payment?'**
  String get confirmDeleteSettlementTitle;

  /// Confirm body for deleting a payment.
  ///
  /// In en, this message translates to:
  /// **'The payment disappears from lists and balances for everyone. Its history entry stays as deleted.'**
  String get confirmDeleteSettlementBody;

  /// Danger CTA for deleting a payment.
  ///
  /// In en, this message translates to:
  /// **'Delete payment'**
  String get confirmDeleteSettlementCta;

  /// Confirm title for deleting the account.
  ///
  /// In en, this message translates to:
  /// **'Delete your account?'**
  String get confirmDeleteAccountTitle;

  /// Confirm body for deleting the account.
  ///
  /// In en, this message translates to:
  /// **'This is permanent. Your profile is anonymised to “Deleted user”, your email and devices are removed, and historical expenses stay correct for other members.'**
  String get confirmDeleteAccountBody;

  /// Danger CTA for deleting the account.
  ///
  /// In en, this message translates to:
  /// **'Delete account'**
  String get confirmDeleteAccountCta;

  /// Confirm title for removing a member.
  ///
  /// In en, this message translates to:
  /// **'Remove {name}?'**
  String confirmRemoveMemberTitle(String name);

  /// Confirm body for removing a member.
  ///
  /// In en, this message translates to:
  /// **'{name} will be removed from this group. Only zero-balance members can be removed.'**
  String confirmRemoveMemberBody(String name);

  /// Danger CTA for removing a member.
  ///
  /// In en, this message translates to:
  /// **'Remove member'**
  String get confirmRemoveMemberCta;

  /// Confirm title for changing the server.
  ///
  /// In en, this message translates to:
  /// **'Change server?'**
  String get confirmChangeServerTitle;

  /// Confirm body for changing the server.
  ///
  /// In en, this message translates to:
  /// **'Changing the server signs you out and wipes this device’s local data, including unsynced changes.'**
  String get confirmChangeServerBody;

  /// Danger CTA for changing the server.
  ///
  /// In en, this message translates to:
  /// **'Change server'**
  String get confirmChangeServerCta;

  /// Boot progress percentage label.
  ///
  /// In en, this message translates to:
  /// **'{percent}%'**
  String bootPercent(int percent);

  /// Inline error card copy on Reset password when the link is invalid or expired.
  ///
  /// In en, this message translates to:
  /// **'This reset link has expired.'**
  String get resetLinkExpired;

  /// Inline error card copy on Check email when the confirmation link failed or expired.
  ///
  /// In en, this message translates to:
  /// **'This confirmation link has expired or is invalid. Resend the email to try again.'**
  String get checkEmailLinkExpiredError;

  /// Sync pill label when all local changes are synced.
  ///
  /// In en, this message translates to:
  /// **'Synced'**
  String get syncSynced;

  /// Sync pill label while a push/pull run is active.
  ///
  /// In en, this message translates to:
  /// **'Syncing'**
  String get syncSyncing;

  /// Sync pill label when the device is offline.
  ///
  /// In en, this message translates to:
  /// **'Offline'**
  String get syncOffline;

  /// Sync pill label after a retryable sync failure.
  ///
  /// In en, this message translates to:
  /// **'Retrying'**
  String get syncRetrying;

  /// Sync pill label when outbox changes are waiting.
  ///
  /// In en, this message translates to:
  /// **'{count} pending'**
  String syncPending(int count);

  /// Full-width offline strip text under the Groups header.
  ///
  /// In en, this message translates to:
  /// **'Offline — changes are saved on this device'**
  String get syncOfflineStrip;

  /// Full-width retrying strip text under the Groups header.
  ///
  /// In en, this message translates to:
  /// **'Could not reach the server — retrying in the background.'**
  String get syncRetryStrip;

  /// Accessibility label for the Groups sync pill tap action.
  ///
  /// In en, this message translates to:
  /// **'Sync now'**
  String get syncActionSemantic;

  /// Hint under the currency-free Groups home counts.
  ///
  /// In en, this message translates to:
  /// **'Each balance stays in its group’s own currency. Nothing is added up across currencies or converted.'**
  String get groupsHint;

  /// Group count tile and positive row balance label.
  ///
  /// In en, this message translates to:
  /// **'Owed to you'**
  String get groupsOwedToYou;

  /// Group count tile and negative row balance label.
  ///
  /// In en, this message translates to:
  /// **'You owe'**
  String get groupsYouOwe;

  /// Group count tile and settled row balance label.
  ///
  /// In en, this message translates to:
  /// **'All square'**
  String get groupsAllSquare;

  /// Unit label under a Groups home count.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{group} other{groups}}'**
  String groupsGroupCount(int count);

  /// Open groups section header with zero-padded count.
  ///
  /// In en, this message translates to:
  /// **'Open · {count}'**
  String groupsOpenHeader(String count);

  /// Open groups section trailing label.
  ///
  /// In en, this message translates to:
  /// **'Latest first'**
  String get groupsLatestFirst;

  /// Settled groups section header with zero-padded count.
  ///
  /// In en, this message translates to:
  /// **'Settled · {count}'**
  String groupsSettledHeader(String count);

  /// Settled groups section trailing label.
  ///
  /// In en, this message translates to:
  /// **'History kept'**
  String get groupsHistoryKept;

  /// Amount text for a settled group row.
  ///
  /// In en, this message translates to:
  /// **'Settled'**
  String get groupsSettledText;

  /// Amount text for a group row with no expenses yet.
  ///
  /// In en, this message translates to:
  /// **'—'**
  String get groupsEmptyAmount;

  /// Balance label for a group row with no expenses yet.
  ///
  /// In en, this message translates to:
  /// **'Empty'**
  String get groupsEmpty;

  /// Groups home footer left label.
  ///
  /// In en, this message translates to:
  /// **'Every cent accounted for'**
  String get groupsFooterLeft;

  /// Groups home footer right label.
  ///
  /// In en, this message translates to:
  /// **'Local-first'**
  String get groupsFooterRight;

  /// Empty groups card kicker.
  ///
  /// In en, this message translates to:
  /// **'No groups yet'**
  String get groupsEmptyTitle;

  /// Empty groups card body copy.
  ///
  /// In en, this message translates to:
  /// **'Create a group for a trip, a flat or a dinner. Every group keeps its own currency and its own ledger — nothing is added up across currencies.'**
  String get groupsEmptyBody;

  /// Groups header plus key, empty-state action and New group header label.
  ///
  /// In en, this message translates to:
  /// **'New group'**
  String get groupsNewGroup;

  /// Member count label in a group row meta line.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 member} other{{count} members}}'**
  String groupsMemberCount(int count);

  /// Meta date placeholder for a group with no expenses yet.
  ///
  /// In en, this message translates to:
  /// **'new'**
  String get groupsMetaNew;

  /// Latest activity line for a group with no rows.
  ///
  /// In en, this message translates to:
  /// **'No expenses yet · invite people to start'**
  String get groupsNoExpensesYet;

  /// Latest expense activity line on a group row.
  ///
  /// In en, this message translates to:
  /// **'{payer} paid {amount} for {title}'**
  String groupsActivityExpenseLine(String payer, String amount, String title);

  /// Latest settlement activity line on a group row.
  ///
  /// In en, this message translates to:
  /// **'{from} paid {to} {amount}'**
  String groupsActivitySettlementLine(String from, String to, String amount);

  /// Display name used for the signed-in user in activity lines.
  ///
  /// In en, this message translates to:
  /// **'You'**
  String get groupsYouName;

  /// Lowercase display name used for the signed-in user as settlement recipient.
  ///
  /// In en, this message translates to:
  /// **'you'**
  String get groupsYouLowerName;

  /// Fallback display name when a profile is missing locally.
  ///
  /// In en, this message translates to:
  /// **'Someone'**
  String get groupsUnknownMember;

  /// Accessibility label for a group row where you are owed.
  ///
  /// In en, this message translates to:
  /// **'{name}, you are owed {amount}'**
  String groupsRowAriaOwed(String name, String amount);

  /// Accessibility label for a group row where you owe.
  ///
  /// In en, this message translates to:
  /// **'{name}, you owe {amount}'**
  String groupsRowAriaOwe(String name, String amount);

  /// Accessibility label for a zero-balance group row.
  ///
  /// In en, this message translates to:
  /// **'{name}, all square'**
  String groupsRowAriaSquare(String name);

  /// Local calendar date label for today.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get dateToday;

  /// Local calendar date label for yesterday.
  ///
  /// In en, this message translates to:
  /// **'Yesterday'**
  String get dateYesterday;

  /// Signal-coloured prefix shown before pending row metadata.
  ///
  /// In en, this message translates to:
  /// **'Syncing · '**
  String get syncingPrefix;

  /// Title of the New group full sheet.
  ///
  /// In en, this message translates to:
  /// **'New group'**
  String get newGroupTitle;

  /// Label for the New group name field.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get newGroupNameLabel;

  /// Placeholder for the New group name field.
  ///
  /// In en, this message translates to:
  /// **'Porto Spring, Flat 12B…'**
  String get newGroupNamePlaceholder;

  /// Validation error for an empty group name.
  ///
  /// In en, this message translates to:
  /// **'Enter a group name.'**
  String get errorEnterGroupName;

  /// Validation error for a group name longer than 80 characters.
  ///
  /// In en, this message translates to:
  /// **'Use 80 characters or fewer.'**
  String get errorGroupNameTooLong;

  /// Label above the New group currency picker.
  ///
  /// In en, this message translates to:
  /// **'Currency'**
  String get newGroupCurrencyLabel;

  /// Placeholder for the New group currency search field.
  ///
  /// In en, this message translates to:
  /// **'Search ISO 4217 currencies'**
  String get newGroupSearchCurrencies;

  /// Hint under the New group currency grid.
  ///
  /// In en, this message translates to:
  /// **'One currency per group. Every expense and payment in it uses this currency, and it locks once the first expense or payment is added.'**
  String get newGroupCurrencyHint;

  /// Empty result line for the New group currency search.
  ///
  /// In en, this message translates to:
  /// **'No currency matches “{query}”'**
  String newGroupNoCurrencyMatches(String query);

  /// Section label above the New group icon and colour pickers.
  ///
  /// In en, this message translates to:
  /// **'Icon & colour'**
  String get newGroupIconColour;

  /// Auto monogram icon option semantic label.
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get newGroupIconAuto;

  /// Plane icon option semantic label.
  ///
  /// In en, this message translates to:
  /// **'Plane'**
  String get newGroupIconPlane;

  /// Home icon option semantic label.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get newGroupIconHome;

  /// Food icon option semantic label.
  ///
  /// In en, this message translates to:
  /// **'Food'**
  String get newGroupIconFood;

  /// Gift icon option semantic label.
  ///
  /// In en, this message translates to:
  /// **'Gift'**
  String get newGroupIconGift;

  /// Mountain icon option semantic label.
  ///
  /// In en, this message translates to:
  /// **'Mountain'**
  String get newGroupIconMountain;

  /// Briefcase icon option semantic label.
  ///
  /// In en, this message translates to:
  /// **'Briefcase'**
  String get newGroupIconBriefcase;

  /// Heart icon option semantic label.
  ///
  /// In en, this message translates to:
  /// **'Heart'**
  String get newGroupIconHeart;

  /// Sparkles icon option semantic label.
  ///
  /// In en, this message translates to:
  /// **'Sparkles'**
  String get newGroupIconSparkles;

  /// Signal colour swatch semantic label.
  ///
  /// In en, this message translates to:
  /// **'Signal'**
  String get newGroupColourSignal;

  /// Acid colour swatch semantic label.
  ///
  /// In en, this message translates to:
  /// **'Acid'**
  String get newGroupColourAcid;

  /// Paper colour swatch semantic label.
  ///
  /// In en, this message translates to:
  /// **'Paper'**
  String get newGroupColourPaper;

  /// Rose colour swatch semantic label.
  ///
  /// In en, this message translates to:
  /// **'Rose'**
  String get newGroupColourRose;

  /// Graphite colour swatch semantic label.
  ///
  /// In en, this message translates to:
  /// **'Graphite'**
  String get newGroupColourGraphite;

  /// Simplify debts toggle row title on New group.
  ///
  /// In en, this message translates to:
  /// **'Simplify debts'**
  String get newGroupSimplifyTitle;

  /// Simplify debts toggle row subtitle.
  ///
  /// In en, this message translates to:
  /// **'Fewest payments when settling up'**
  String get newGroupSimplifySubtitle;

  /// Primary CTA on the New group sheet.
  ///
  /// In en, this message translates to:
  /// **'Create group'**
  String get newGroupCreateCta;

  /// CTA busy label while creating a group locally.
  ///
  /// In en, this message translates to:
  /// **'Creating…'**
  String get newGroupCreating;

  /// CTA saved label after creating a group locally.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get newGroupSaved;

  /// Accessibility label for the Groups sync pill combining status and action.
  ///
  /// In en, this message translates to:
  /// **'{status}, {action}'**
  String syncPillSemantic(String status, String action);

  /// Fallback two-letter monogram for group names without letters or digits.
  ///
  /// In en, this message translates to:
  /// **'NG'**
  String get groupsMonogramFallback;

  /// Centered top-bar label on Group detail with the group currency.
  ///
  /// In en, this message translates to:
  /// **'Group · {currency}'**
  String groupTopbarTitle(String currency);

  /// Centered top-bar label on a left read-only group.
  ///
  /// In en, this message translates to:
  /// **'Left · read-only'**
  String get groupTopbarLeft;

  /// Kicker on the left-group read-only bar.
  ///
  /// In en, this message translates to:
  /// **'Read-only'**
  String get groupReadOnlyKicker;

  /// Body copy on the left-group read-only bar.
  ///
  /// In en, this message translates to:
  /// **'You left this group. Its history stays on this device.'**
  String get groupReadOnlyBody;

  /// Inline loading card copy while fetching an unknown group snapshot.
  ///
  /// In en, this message translates to:
  /// **'Loading group…'**
  String get groupLoadLoading;

  /// Kicker on the unknown group snapshot error card.
  ///
  /// In en, this message translates to:
  /// **'Group unavailable'**
  String get groupLoadErrorKicker;

  /// Body copy on the unknown group snapshot error card.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load this group yet. Check your connection and retry.'**
  String get groupLoadErrorBody;

  /// Member count label on Group detail when only the viewer is a member.
  ///
  /// In en, this message translates to:
  /// **'1 member · just you'**
  String get groupMemberJustYou;

  /// Mono label at the top of the group balance hero.
  ///
  /// In en, this message translates to:
  /// **'Your balance'**
  String get groupBalanceLabel;

  /// Hero label when debts are simplified.
  ///
  /// In en, this message translates to:
  /// **'Simplify on'**
  String get groupSimplifyOn;

  /// Hero label when debts are shown as direct IOUs.
  ///
  /// In en, this message translates to:
  /// **'Direct IOUs'**
  String get groupDirectIous;

  /// Hero subline when the viewer is owed in the group.
  ///
  /// In en, this message translates to:
  /// **'Owed to you · {count, plural, =1{1 person owes you} other{{count} people owe you}}'**
  String groupBalanceOwed(int count);

  /// Hero subline when the viewer owes in the group.
  ///
  /// In en, this message translates to:
  /// **'You owe · settle from Balances'**
  String get groupBalanceOwe;

  /// Hero subline when the group has rows and the viewer is square.
  ///
  /// In en, this message translates to:
  /// **'All square in {currency}'**
  String groupBalanceSquare(String currency);

  /// Hero subline when the group has no expenses or payments.
  ///
  /// In en, this message translates to:
  /// **'Nothing to split yet'**
  String get groupBalanceEmpty;

  /// Hero subline for a left read-only group.
  ///
  /// In en, this message translates to:
  /// **'You left this group · history kept'**
  String get groupBalanceLeft;

  /// Accessibility label for the group balance hero amount.
  ///
  /// In en, this message translates to:
  /// **'{label}, {amount} in {currency}'**
  String groupHeroAria(String label, String amount, String currency);

  /// Expenses segmented option label on Group detail.
  ///
  /// In en, this message translates to:
  /// **'Expenses'**
  String get groupTabExpenses;

  /// Balances segmented option label on Group detail.
  ///
  /// In en, this message translates to:
  /// **'Balances'**
  String get groupTabBalances;

  /// Payments segmented option label on Group detail.
  ///
  /// In en, this message translates to:
  /// **'Payments'**
  String get groupTabPayments;

  /// Accessibility label for the group detail FAB.
  ///
  /// In en, this message translates to:
  /// **'Add expense'**
  String get groupAddExpense;

  /// Search bar placeholder on the Group detail Expenses tab.
  ///
  /// In en, this message translates to:
  /// **'Search in {group}'**
  String expensesSearchPlaceholder(String group);

  /// No-hits line when expense search has no matches.
  ///
  /// In en, this message translates to:
  /// **'No expenses match “{query}”'**
  String expensesNoMatches(String query);

  /// Empty expenses card kicker on Group detail.
  ///
  /// In en, this message translates to:
  /// **'No expenses yet'**
  String get expensesEmptyTitle;

  /// Empty expenses card body copy on Group detail.
  ///
  /// In en, this message translates to:
  /// **'Share an invite link so people can join, then add the first expense with the orange button.'**
  String get expensesEmptyBody;

  /// Empty expenses card CTA that opens Share invite sheet.
  ///
  /// In en, this message translates to:
  /// **'Share invite link'**
  String get expensesShareInviteLink;

  /// Empty expenses CTA label after the invite link was copied.
  ///
  /// In en, this message translates to:
  /// **'Link copied · valid 7 days'**
  String get expensesInviteCopied;

  /// Expense row meta line combining payer names and category label.
  ///
  /// In en, this message translates to:
  /// **'Paid by {names} · {category}'**
  String expensePaidByMeta(String names, String category);

  /// Expense row effect label when the viewer paid and owes the same amount.
  ///
  /// In en, this message translates to:
  /// **'Square'**
  String get expenseEffectSquare;

  /// Expense row effect label when the viewer is not a payer or participant.
  ///
  /// In en, this message translates to:
  /// **'Not involved'**
  String get expenseEffectNotInvolved;

  /// Expense row effect label when only the viewer is involved.
  ///
  /// In en, this message translates to:
  /// **'Just you'**
  String get expenseEffectJustYou;

  /// Accessibility label for an expense row.
  ///
  /// In en, this message translates to:
  /// **'{title}, {meta}, {amount}, {effect}'**
  String expenseRowAria(
    String title,
    String meta,
    String amount,
    String effect,
  );

  /// Expense category label for general.
  ///
  /// In en, this message translates to:
  /// **'General'**
  String get categoryGeneral;

  /// Expense category label for food and drink.
  ///
  /// In en, this message translates to:
  /// **'Food & drink'**
  String get categoryFoodDrink;

  /// Expense category label for groceries.
  ///
  /// In en, this message translates to:
  /// **'Groceries'**
  String get categoryGroceries;

  /// Expense category label for transport.
  ///
  /// In en, this message translates to:
  /// **'Transport'**
  String get categoryTransport;

  /// Expense category label for lodging.
  ///
  /// In en, this message translates to:
  /// **'Lodging'**
  String get categoryLodging;

  /// Expense category label for entertainment.
  ///
  /// In en, this message translates to:
  /// **'Entertainment'**
  String get categoryEntertainment;

  /// Expense category label for shopping.
  ///
  /// In en, this message translates to:
  /// **'Shopping'**
  String get categoryShopping;

  /// Expense category label for utilities.
  ///
  /// In en, this message translates to:
  /// **'Utilities'**
  String get categoryUtilities;

  /// Expense category label for health.
  ///
  /// In en, this message translates to:
  /// **'Health'**
  String get categoryHealth;

  /// Expense category label for travel.
  ///
  /// In en, this message translates to:
  /// **'Travel'**
  String get categoryTravel;

  /// Expense category label for fees.
  ///
  /// In en, this message translates to:
  /// **'Fees'**
  String get categoryFees;

  /// Expense category label for other.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get categoryOther;

  /// Title of the Share invite full sheet.
  ///
  /// In en, this message translates to:
  /// **'Invite to group'**
  String get inviteSheetTitle;

  /// Mono label above the invite link URL box.
  ///
  /// In en, this message translates to:
  /// **'Invite link'**
  String get inviteLinkLabel;

  /// Invite link expiry and usage meta label.
  ///
  /// In en, this message translates to:
  /// **'{days, plural, =1{Expires in 1 day} other{Expires in {days} days}} · {uses} of {maxUses} uses'**
  String inviteExpiryMeta(int days, int uses, int maxUses);

  /// Primary CTA on Share invite sheet.
  ///
  /// In en, this message translates to:
  /// **'Copy link'**
  String get inviteCopyLink;

  /// CTA label after copying the invite link.
  ///
  /// In en, this message translates to:
  /// **'Link copied'**
  String get inviteLinkCopied;

  /// Tall key that opens the OS share sheet.
  ///
  /// In en, this message translates to:
  /// **'Share link'**
  String get inviteShareLink;

  /// Note copy at the bottom of Share invite sheet.
  ///
  /// In en, this message translates to:
  /// **'Anyone signed in who opens this link can join as a member. Links are multi-use (up to 10) and expire after 7 days by default; revoke any time from Members & invites.'**
  String get inviteSheetNote;

  /// Loading copy while Share invite sheet creates or refreshes the link.
  ///
  /// In en, this message translates to:
  /// **'Creating invite link…'**
  String get inviteCreating;

  /// Offline or network error notice when Share invite sheet cannot create a link.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t create an invite link. Check your connection and try again.'**
  String get inviteCreateError;

  /// Error notice when the invite link cannot be written to the clipboard.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t copy the link. Try again.'**
  String get inviteCopyError;

  /// Error notice when the OS share sheet cannot be opened for an invite link.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open sharing. Try again.'**
  String get inviteShareError;

  /// Status shown when an active invite link was created on another device and has no local URL.
  ///
  /// In en, this message translates to:
  /// **'Created on another device'**
  String get inviteCreatedOnAnotherDevice;

  /// Note explaining why another device's invite link has no copyable URL.
  ///
  /// In en, this message translates to:
  /// **'This link was created on another device, so its URL isn\'t available here.'**
  String get inviteOtherDeviceNote;

  /// Primary CTA on the Balances tab linking to Settle up.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Settle up · 1 payment} other{Settle up · {count} payments}}'**
  String balancesSettleUpCta(int count);

  /// Text link on the Balances tab opening the custom payment sheet.
  ///
  /// In en, this message translates to:
  /// **'Record a payment'**
  String get balancesRecordPayment;

  /// Meta line under a Balances net row showing the paid total.
  ///
  /// In en, this message translates to:
  /// **'Paid {amount}'**
  String balancesPaidMeta(String amount);

  /// Net row label for a member who gets money back.
  ///
  /// In en, this message translates to:
  /// **'Gets back'**
  String get balancesGetsBack;

  /// Net row label for a member who pays.
  ///
  /// In en, this message translates to:
  /// **'Pays'**
  String get balancesPays;

  /// Net row label for a square member.
  ///
  /// In en, this message translates to:
  /// **'Square'**
  String get balancesSquare;

  /// Small tag beside the viewer's name in the Balances net list.
  ///
  /// In en, this message translates to:
  /// **'You'**
  String get balancesYouTag;

  /// Label on the first Balances bento tile.
  ///
  /// In en, this message translates to:
  /// **'Spent by you'**
  String get balancesSpentByYou;

  /// Caption on the Spent by you bento tile.
  ///
  /// In en, this message translates to:
  /// **'Paid out of pocket'**
  String get balancesPaidOutOfPocket;

  /// Label on the second Balances bento tile.
  ///
  /// In en, this message translates to:
  /// **'Total spent'**
  String get balancesTotalSpent;

  /// Expense count caption on the Total spent bento tile.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 expense} other{{count} expenses}}'**
  String balancesExpenseCount(int count);

  /// Note at the bottom of the Balances tab.
  ///
  /// In en, this message translates to:
  /// **'Net per person in {currency}. Positive gets money back, negative pays. Each group settles on its own.'**
  String balancesNote(String currency);

  /// Accessibility label for a Balances net row.
  ///
  /// In en, this message translates to:
  /// **'{name}, {paid}, {label}, {amount} in {currency}'**
  String balancesRowAria(
    String name,
    String paid,
    String label,
    String amount,
    String currency,
  );

  /// Payment row title with sender and recipient names.
  ///
  /// In en, this message translates to:
  /// **'{from} paid {to}'**
  String paymentsRowTitle(String from, String to);

  /// Payment row meta line with the short date label.
  ///
  /// In en, this message translates to:
  /// **'{date} · recorded'**
  String paymentsRecordedMeta(String date);

  /// Small label under a payment row amount.
  ///
  /// In en, this message translates to:
  /// **'Payment'**
  String get paymentsLabelPayment;

  /// Accessibility label for a payment row.
  ///
  /// In en, this message translates to:
  /// **'{title}, {meta}, {amount}'**
  String paymentsRowAria(String title, String meta, String amount);

  /// Empty payments card kicker.
  ///
  /// In en, this message translates to:
  /// **'No payments yet'**
  String get paymentsEmptyTitle;

  /// Empty payments card body copy.
  ///
  /// In en, this message translates to:
  /// **'When someone pays back, record it from Balances → Settle up. Teilo records payments; it never moves money.'**
  String get paymentsEmptyBody;

  /// Full sheet title for editing an existing payment.
  ///
  /// In en, this message translates to:
  /// **'Edit payment'**
  String get paymentsEditTitle;

  /// Rose text action on the Edit payment sheet opening the delete confirm.
  ///
  /// In en, this message translates to:
  /// **'Delete payment'**
  String get paymentsDeleteAction;

  /// Intro copy on the Edit payment sheet.
  ///
  /// In en, this message translates to:
  /// **'Edit or delete this payment for {group}. Tap either person to change who paid whom.'**
  String paymentsEditLede(String group);

  /// Mono pending marker on the Edit payment sheet for queued rows.
  ///
  /// In en, this message translates to:
  /// **'Syncing · saved on this device'**
  String get paymentsEditPending;

  /// Generic save-changes action label on edit sheets.
  ///
  /// In en, this message translates to:
  /// **'Save changes'**
  String get saveChanges;

  /// Title shared by the record-one, custom and edit payment sheets.
  ///
  /// In en, this message translates to:
  /// **'Record a payment'**
  String get recordPaymentTitle;

  /// Intro copy on the custom payment sheet.
  ///
  /// In en, this message translates to:
  /// **'Record a partial or custom payment for {group}. Tap either person to change who paid whom.'**
  String recordCustomLede(String group);

  /// Label above the amount field on payment sheets.
  ///
  /// In en, this message translates to:
  /// **'Amount · {currency}'**
  String recordPaymentAmountLabel(String currency);

  /// Live amount preview under the amount field.
  ///
  /// In en, this message translates to:
  /// **'{amount} · exact minor units'**
  String recordPaymentPreview(String amount);

  /// Label above the payment date field.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get recordPaymentDateLabel;

  /// Label above the optional payment note field.
  ///
  /// In en, this message translates to:
  /// **'Note · optional'**
  String get recordNoteLabel;

  /// Placeholder for the optional payment note field.
  ///
  /// In en, this message translates to:
  /// **'Cash, bank transfer…'**
  String get recordNotePlaceholder;

  /// Mono label for the paying person's column.
  ///
  /// In en, this message translates to:
  /// **'{name} pays'**
  String recordPaymentFromPays(String name);

  /// Mono label when the viewer pays.
  ///
  /// In en, this message translates to:
  /// **'You pay'**
  String get recordPaymentYouPay;

  /// Inline error when the payment amount is invalid or zero.
  ///
  /// In en, this message translates to:
  /// **'Enter an amount greater than zero'**
  String get recordPaymentErrorAmount;

  /// Inline error when payer and recipient are the same person.
  ///
  /// In en, this message translates to:
  /// **'Pick two different people'**
  String get recordPaymentErrorSamePerson;

  /// Primary CTA on the custom payment sheet.
  ///
  /// In en, this message translates to:
  /// **'Record payment'**
  String get recordPaymentCta;

  /// Note at the bottom of custom and edit payment sheets.
  ///
  /// In en, this message translates to:
  /// **'Records a settlement in {group} using {currency}. Teilo records payments; it never moves money.'**
  String recordPaymentNote(String group, String currency);

  /// Text link on Settle up opening the custom payment sheet.
  ///
  /// In en, this message translates to:
  /// **'Record a payment…'**
  String get settleRecordPaymentEllipsis;

  /// Primary CTA on the record-one payment sheet with the formatted amount.
  ///
  /// In en, this message translates to:
  /// **'Record {amount}'**
  String settleRecordOneCta(String amount);

  /// Mono hint under the record-one amount in Simplified mode.
  ///
  /// In en, this message translates to:
  /// **'Suggested by Simplify debts'**
  String get settleRecordOneHintSimplify;

  /// Mono hint under the record-one amount in Direct mode.
  ///
  /// In en, this message translates to:
  /// **'Clears this direct IOU'**
  String get settleRecordOneHintDirect;

  /// Footer note on the record-one payment sheet.
  ///
  /// In en, this message translates to:
  /// **'Records the payment · Teilo never moves money'**
  String get settleRecordOneNote;

  /// Success title shown after recording payments.
  ///
  /// In en, this message translates to:
  /// **'Recorded'**
  String get settleRecordedTitle;

  /// Success line naming the recorded payment direction and amount.
  ///
  /// In en, this message translates to:
  /// **'{from} → {to} · {amount}'**
  String settleRecordedOneLine(String from, String to, String amount);

  /// Summary line on the record-all overlay.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 payment} other{{count} payments}} · {group}'**
  String settleRecordedSummary(int count, String group);

  /// Header label on the Settle up payment plan card.
  ///
  /// In en, this message translates to:
  /// **'Payment plan'**
  String get settlePlanCardTitle;

  /// Simplified option in the payment plan segmented control.
  ///
  /// In en, this message translates to:
  /// **'Simplified'**
  String get settlePlanSimplified;

  /// Direct option in the payment plan segmented control.
  ///
  /// In en, this message translates to:
  /// **'Direct'**
  String get settlePlanDirect;

  /// Simplified plan note when fewer payments than direct IOUs.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 payment} other{{count} payments}} · saves {saves}'**
  String settlePlanNoteSimplifiedSaves(int count, int saves);

  /// Simplified plan note when the plan is already minimal.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 payment} other{{count} payments}} · already minimal'**
  String settlePlanNoteSimplifiedMinimal(int count);

  /// Direct plan note counting direct IOUs.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 direct IOU} other{{count} direct IOUs}} · paid as they stand'**
  String settlePlanNoteDirect(int count);

  /// Acid mono note on the Settle up plan card when all square.
  ///
  /// In en, this message translates to:
  /// **'All square · nothing left to settle'**
  String get settleAllSquareNote;

  /// Intro copy under the Settle up title.
  ///
  /// In en, this message translates to:
  /// **'Record payments people made outside Teilo. Tap one payment to record it alone, or record them all at once.'**
  String get settleLede;

  /// Section header above the Who stands where cards.
  ///
  /// In en, this message translates to:
  /// **'Who stands where'**
  String get settleWhoStandsWhere;

  /// Primary dock CTA on Settle up recording every plan payment.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Record 1 payment} other{Record all {count} payments}}'**
  String settleRecordAllCta(int count);

  /// Disabled dock CTA on Settle up when the plan is empty.
  ///
  /// In en, this message translates to:
  /// **'Nothing to record'**
  String get settleNothingToRecord;

  /// Centered top-bar label on Settle up.
  ///
  /// In en, this message translates to:
  /// **'{group} · {currency}'**
  String settleTopbarTitle(String group, String currency);

  /// Accessibility label for a Settle up payment lane.
  ///
  /// In en, this message translates to:
  /// **'{from} pays {to} {amount}'**
  String settleLaneAria(String from, String to, String amount);

  /// Who stands where head for the viewer when owed.
  ///
  /// In en, this message translates to:
  /// **'You get back'**
  String get settleYouGetBack;

  /// Who stands where head for the viewer when owing.
  ///
  /// In en, this message translates to:
  /// **'You pay'**
  String get settleYouPay;

  /// Who stands where head for another member who is owed.
  ///
  /// In en, this message translates to:
  /// **'{name} gets back'**
  String settleNameGetsBack(String name);

  /// Who stands where head for another member who owes.
  ///
  /// In en, this message translates to:
  /// **'{name} pays'**
  String settleNamePays(String name);

  /// Payment line label naming the sender in a Who stands where card.
  ///
  /// In en, this message translates to:
  /// **'from {name}'**
  String settleFromLine(String name);

  /// Payment line label naming the recipient in a Who stands where card.
  ///
  /// In en, this message translates to:
  /// **'to {name}'**
  String settleToLine(String name);

  /// Accessibility label for a Who stands where card.
  ///
  /// In en, this message translates to:
  /// **'{head}, {amount}'**
  String settleStandAria(String head, String amount);

  /// Placeholder for the payment amount field on custom and edit payment sheets.
  ///
  /// In en, this message translates to:
  /// **'0.00'**
  String get recordPaymentAmountPlaceholder;

  /// Accessibility label for the payment date field combining label and displayed date.
  ///
  /// In en, this message translates to:
  /// **'{label} {value}'**
  String recordPaymentDateAria(String label, String value);

  /// Title of the Add expense full sheet.
  ///
  /// In en, this message translates to:
  /// **'New expense'**
  String get expenseNewTitle;

  /// Title of the Edit expense full sheet.
  ///
  /// In en, this message translates to:
  /// **'Edit expense'**
  String get expenseEditTitle;

  /// Edit key label on Expense detail.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get expenseEditAction;

  /// Mono label on the amount paper tile.
  ///
  /// In en, this message translates to:
  /// **'Amount'**
  String get expenseAmountLabel;

  /// Currency chip on the amount tile for decimal currencies.
  ///
  /// In en, this message translates to:
  /// **'{currency} · exact cents'**
  String expenseAmountChipCents(String currency);

  /// Currency chip on the amount tile for zero-decimal currencies.
  ///
  /// In en, this message translates to:
  /// **'{currency} · whole yen'**
  String expenseAmountChipWhole(String currency);

  /// Accessibility label for the amount tile.
  ///
  /// In en, this message translates to:
  /// **'Amount, {amount}'**
  String expenseAmountAria(String amount);

  /// Label above the expense title field.
  ///
  /// In en, this message translates to:
  /// **'For'**
  String get expenseTitleLabel;

  /// Placeholder for the expense title field.
  ///
  /// In en, this message translates to:
  /// **'What was it for?'**
  String get expenseTitlePlaceholder;

  /// Inline error when the expense title is empty.
  ///
  /// In en, this message translates to:
  /// **'Enter what this was for.'**
  String get expenseTitleErrorRequired;

  /// Inline error when the expense title exceeds 200 characters.
  ///
  /// In en, this message translates to:
  /// **'Use 200 characters or fewer.'**
  String get expenseTitleErrorTooLong;

  /// Label on the Paid by meta tile.
  ///
  /// In en, this message translates to:
  /// **'Paid by'**
  String get expensePaidByLabel;

  /// Title of the multiple payers toggle row and Paid by tile value when enabled.
  ///
  /// In en, this message translates to:
  /// **'Multiple payers'**
  String get expenseMultiplePayers;

  /// Subtitle of the multiple payers toggle row.
  ///
  /// In en, this message translates to:
  /// **'Paid by more than one person'**
  String get expenseMultiplePayersSubtitle;

  /// Label on the Category meta tile.
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get expenseCategoryLabel;

  /// Label on the Date meta tile.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get expenseDateLabel;

  /// Section header above the split mode segmented control.
  ///
  /// In en, this message translates to:
  /// **'Split'**
  String get expenseSplitHeader;

  /// Selected participant count beside the Split header.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 person} other{{count} people}}'**
  String expenseSplitPersonCount(int count);

  /// Equal split mode option label.
  ///
  /// In en, this message translates to:
  /// **'Equally'**
  String get expenseSplitEqual;

  /// Percent split mode option label.
  ///
  /// In en, this message translates to:
  /// **'Percent'**
  String get expenseSplitPercent;

  /// Shares split mode option label.
  ///
  /// In en, this message translates to:
  /// **'Shares'**
  String get expenseSplitShares;

  /// Exact amounts split mode option label.
  ///
  /// In en, this message translates to:
  /// **'Exact'**
  String get expenseSplitExact;

  /// Validation note when the expense amount is zero.
  ///
  /// In en, this message translates to:
  /// **'Enter an amount'**
  String get expenseSplitErrorAmount;

  /// Validation note when the expense amount exceeds the contract limit.
  ///
  /// In en, this message translates to:
  /// **'Amount is too large'**
  String get expenseSplitErrorAmountTooLarge;

  /// Validation note when no split participant is selected.
  ///
  /// In en, this message translates to:
  /// **'Pick at least one person'**
  String get expenseSplitErrorNoParticipants;

  /// Validation note when percent weights sum below 100%.
  ///
  /// In en, this message translates to:
  /// **'{value} left to assign'**
  String expenseSplitErrorPercentLeft(String value);

  /// Validation note when percent weights sum above 100%.
  ///
  /// In en, this message translates to:
  /// **'{value} over 100%'**
  String expenseSplitErrorPercentOver(String value);

  /// Validation note when all share weights are zero.
  ///
  /// In en, this message translates to:
  /// **'Give someone at least one share'**
  String get expenseSplitErrorSharesZero;

  /// Validation note when exact split amounts sum below the total.
  ///
  /// In en, this message translates to:
  /// **'{amount} left to assign'**
  String expenseSplitErrorExactLeft(String amount);

  /// Validation note when exact split amounts sum above the total.
  ///
  /// In en, this message translates to:
  /// **'{amount} over the total'**
  String expenseSplitErrorExactOver(String amount);

  /// Validation note when multi-payer amounts sum below the total.
  ///
  /// In en, this message translates to:
  /// **'{amount} left to assign to payers'**
  String expenseSplitErrorPayerLeft(String amount);

  /// Validation note when multi-payer amounts sum above the total.
  ///
  /// In en, this message translates to:
  /// **'{amount} over the total in payers'**
  String expenseSplitErrorPayerOver(String amount);

  /// Fallback validation note for out-of-range split values.
  ///
  /// In en, this message translates to:
  /// **'Check the split values'**
  String get expenseSplitErrorInvalid;

  /// Acid validation note when a decimal-currency expense split is valid.
  ///
  /// In en, this message translates to:
  /// **'Adds up to {amount} · exact to the cent'**
  String expenseSplitOkSingleCents(String amount);

  /// Acid validation note when a zero-decimal expense split is valid.
  ///
  /// In en, this message translates to:
  /// **'Adds up to {amount} · exact to the yen'**
  String expenseSplitOkSingleWhole(String amount);

  /// Acid validation note when a multi-payer expense split is valid.
  ///
  /// In en, this message translates to:
  /// **'Adds up to {amount} · {count, plural, =1{1 payer} other{{count} payers}}'**
  String expenseSplitOkMulti(String amount, int count);

  /// Primary CTA on the Add expense sheet.
  ///
  /// In en, this message translates to:
  /// **'Save expense'**
  String get expenseSaveExpense;

  /// Busy CTA label while saving an expense locally.
  ///
  /// In en, this message translates to:
  /// **'Saving…'**
  String get expenseSaving;

  /// Saved CTA label after an expense is written locally.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get expenseSaved;

  /// Mono footer note at the bottom of the Add/Edit expense sheet.
  ///
  /// In en, this message translates to:
  /// **'Saved on this device instantly · syncs in the background'**
  String get expenseFooterNote;

  /// Semantic label for decreasing a payer amount.
  ///
  /// In en, this message translates to:
  /// **'Less from {name}'**
  String expensePayerDecAria(String name);

  /// Semantic label for increasing a payer amount.
  ///
  /// In en, this message translates to:
  /// **'More from {name}'**
  String expensePayerIncAria(String name);

  /// Semantic label for decreasing a participant split value.
  ///
  /// In en, this message translates to:
  /// **'Less for {name}'**
  String expenseParticipantDecAria(String name);

  /// Semantic label for increasing a participant split value.
  ///
  /// In en, this message translates to:
  /// **'More for {name}'**
  String expenseParticipantIncAria(String name);

  /// Centered mono top-bar title on Expense detail.
  ///
  /// In en, this message translates to:
  /// **'Expense · {group}'**
  String expenseDetailTopbarTitle(String group);

  /// Payer line in the Expense detail signal hero.
  ///
  /// In en, this message translates to:
  /// **'Paid by {names}'**
  String expenseDetailPaidBy(String names);

  /// Expense detail sync label while the expense has a pending outbox entry.
  ///
  /// In en, this message translates to:
  /// **'Saved · syncing'**
  String get expenseDetailSavedSyncing;

  /// Total label at the bottom of the split breakdown card.
  ///
  /// In en, this message translates to:
  /// **'Total'**
  String get expenseDetailTotal;

  /// Split breakdown header for an equal split.
  ///
  /// In en, this message translates to:
  /// **'Split equally'**
  String get expenseSplitTitleEqual;

  /// Split breakdown header for a percent split.
  ///
  /// In en, this message translates to:
  /// **'Split by percent'**
  String get expenseSplitTitlePercent;

  /// Split breakdown header for a shares split.
  ///
  /// In en, this message translates to:
  /// **'Split by shares'**
  String get expenseSplitTitleShares;

  /// Split breakdown header for an exact-amount split.
  ///
  /// In en, this message translates to:
  /// **'Exact amounts'**
  String get expenseSplitTitleExact;

  /// Participant count in the split breakdown header.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 participant} other{{count} participants}}'**
  String expenseSplitParticipants(int count);

  /// Small extra next to a split participant name showing what they paid.
  ///
  /// In en, this message translates to:
  /// **'paid {amount}'**
  String expenseSplitPaidExtra(String amount);

  /// Small extra next to a percent-split participant name.
  ///
  /// In en, this message translates to:
  /// **'· {value}%'**
  String expenseSplitPercentExtra(String value);

  /// Small extra next to a shares-split participant name.
  ///
  /// In en, this message translates to:
  /// **'· {count}×'**
  String expenseSplitSharesExtra(int count);

  /// Small extra next to an equal-split participant name.
  ///
  /// In en, this message translates to:
  /// **'· 1×'**
  String get expenseSplitEqualExtra;

  /// Mono header on the Expense detail note card.
  ///
  /// In en, this message translates to:
  /// **'Note'**
  String get expenseDetailNoteTitle;

  /// Mono header on the Expense detail comments card.
  ///
  /// In en, this message translates to:
  /// **'Comments'**
  String get expenseCommentsTitle;

  /// Placeholder for the comment composer input.
  ///
  /// In en, this message translates to:
  /// **'Add a comment…'**
  String get expenseCommentPlaceholder;

  /// Accessibility label for the comment composer input.
  ///
  /// In en, this message translates to:
  /// **'Add a comment'**
  String get expenseCommentInputLabel;

  /// Accessibility label for the inline comment edit input.
  ///
  /// In en, this message translates to:
  /// **'Edit comment'**
  String get expenseCommentEditInputLabel;

  /// Signal key that posts a comment.
  ///
  /// In en, this message translates to:
  /// **'Post'**
  String get expenseCommentPost;

  /// Inline action on own comments to edit the comment body.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get expenseCommentEdit;

  /// Inline action on own comments to delete the comment.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get expenseCommentDelete;

  /// Inline action that saves an edited comment.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get expenseCommentSave;

  /// Note shown instead of the composer in a left group.
  ///
  /// In en, this message translates to:
  /// **'Comments are read-only after leaving the group.'**
  String get expenseCommentReadOnlyNote;

  /// Mono header on the Expense detail history card.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get expenseHistoryTitle;

  /// Created line on the expense history card.
  ///
  /// In en, this message translates to:
  /// **'{name} added this expense'**
  String expenseHistoryAddedBy(String name);

  /// Created line while the expense has a pending edit.
  ///
  /// In en, this message translates to:
  /// **'{name} added this expense · edit syncing'**
  String expenseHistoryAddedBySyncing(String name);

  /// History timeline row for an expense update activity.
  ///
  /// In en, this message translates to:
  /// **'{name} edited this expense'**
  String expenseHistoryEditedBy(String name);

  /// History timeline row for an expense delete activity.
  ///
  /// In en, this message translates to:
  /// **'{name} deleted this expense'**
  String expenseHistoryDeletedBy(String name);

  /// History timeline row for a comment activity.
  ///
  /// In en, this message translates to:
  /// **'{name} commented: “{body}”'**
  String expenseHistoryCommentedBy(String name, String body);

  /// Fallback history timeline row for an unknown expense activity.
  ///
  /// In en, this message translates to:
  /// **'{name} changed this expense'**
  String expenseHistoryChangedBy(String name);

  /// Rose text action on Expense detail opening the delete confirm sheet.
  ///
  /// In en, this message translates to:
  /// **'Delete expense'**
  String get expenseHistoryDeleteAction;

  /// Notice shown on Expenses after confirming an expense delete.
  ///
  /// In en, this message translates to:
  /// **'Expense deleted.'**
  String get expenseDeletedNotice;

  /// Fallback message when a deep-linked expense is missing locally.
  ///
  /// In en, this message translates to:
  /// **'Expense not found in this group'**
  String get expenseNotFound;

  /// Inline footer label while older activity history is loading.
  ///
  /// In en, this message translates to:
  /// **'Loading older activity…'**
  String get activityLoadingOlder;

  /// Inline footer error copy when older activity history fails to load.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load older activity.'**
  String get activityLoadOlderError;

  /// Display title on the Group stats screen.
  ///
  /// In en, this message translates to:
  /// **'Stats'**
  String get groupStatsHeading;

  /// Mono kicker above the Group stats title.
  ///
  /// In en, this message translates to:
  /// **'Group spending'**
  String get groupStatsKicker;

  /// Right-side header label naming the group's only currency.
  ///
  /// In en, this message translates to:
  /// **'{currency} only'**
  String groupStatsCurrencyOnly(String currency);

  /// Mono label on the paper total-spent hero tile.
  ///
  /// In en, this message translates to:
  /// **'Total spent'**
  String get groupStatsTotalSpent;

  /// Mono label beside the your-share percentage badge on the stats hero.
  ///
  /// In en, this message translates to:
  /// **'your share · {amount}'**
  String groupStatsShareLabel(String amount);

  /// Formatted percentage value used on stats badges and chart rows.
  ///
  /// In en, this message translates to:
  /// **'{value}%'**
  String groupStatsPercent(int value);

  /// Section header on the By category stats card.
  ///
  /// In en, this message translates to:
  /// **'By category'**
  String get groupStatsByCategory;

  /// Category count caption on the By category stats card.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 category} other{{count} categories}}'**
  String groupStatsCategoryCount(int count);

  /// Section header on the Paid by stats card.
  ///
  /// In en, this message translates to:
  /// **'Paid by'**
  String get groupStatsPaidBy;

  /// Caption on the Paid by stats card.
  ///
  /// In en, this message translates to:
  /// **'Out of pocket'**
  String get groupStatsOutOfPocket;

  /// Note under the stats charts naming the group's only currency.
  ///
  /// In en, this message translates to:
  /// **'Every figure is in {currency}, this group’s only currency. Teilo never converts between currencies.'**
  String groupStatsCurrencyNote(String currency);

  /// Empty-state copy when the group has no expenses to chart.
  ///
  /// In en, this message translates to:
  /// **'No spending yet — add the first expense to see stats.'**
  String get groupStatsEmpty;

  /// Accessibility label for the total-spent hero amount.
  ///
  /// In en, this message translates to:
  /// **'Total spent, {amount} in {currency}'**
  String groupStatsTotalAria(String amount, String currency);

  /// Accessibility label combining your-share percentage and amount.
  ///
  /// In en, this message translates to:
  /// **'{percent} your share, {amount} in {currency}'**
  String groupStatsShareAria(String percent, String amount, String currency);

  /// Accessibility label for one By category stat row.
  ///
  /// In en, this message translates to:
  /// **'{category}, {amount} in {currency}, {percent}'**
  String groupStatsCategoryRowAria(
    String category,
    String amount,
    String currency,
    String percent,
  );

  /// Accessibility label for one Paid by stat row.
  ///
  /// In en, this message translates to:
  /// **'{name}, paid {amount} in {currency}, {percent}'**
  String groupStatsPaidRowAria(
    String name,
    String amount,
    String currency,
    String percent,
  );

  /// Centered top-bar title on Group settings.
  ///
  /// In en, this message translates to:
  /// **'{group} · {currency}'**
  String settingsTopbarTitle(String group, String currency);

  /// Owner line when the signed-in user owns the group.
  ///
  /// In en, this message translates to:
  /// **'You are the owner'**
  String get settingsOwnerYou;

  /// Owner line naming another member as the group owner.
  ///
  /// In en, this message translates to:
  /// **'{name} is the owner'**
  String settingsOwnerName(String name);

  /// Placeholder for the Group settings name field.
  ///
  /// In en, this message translates to:
  /// **'Group name'**
  String get settingsNamePlaceholder;

  /// Section label above the Group settings icon grid.
  ///
  /// In en, this message translates to:
  /// **'Icon'**
  String get settingsIconLabel;

  /// Right-side hint on the Group settings icon section.
  ///
  /// In en, this message translates to:
  /// **'Curated set or monogram'**
  String get settingsIconHint;

  /// Semantic label for the monogram icon option on Group settings.
  ///
  /// In en, this message translates to:
  /// **'Monogram'**
  String get settingsIconMonogram;

  /// Section label above the Group settings colour swatches.
  ///
  /// In en, this message translates to:
  /// **'Colour'**
  String get settingsColourLabel;

  /// Title of the Currency row on Group settings.
  ///
  /// In en, this message translates to:
  /// **'Currency · {code}'**
  String settingsCurrencyTitle(String code);

  /// Subtitle on the Currency row when expenses or payments lock it.
  ///
  /// In en, this message translates to:
  /// **'Locked · expenses exist'**
  String get settingsCurrencyLockedSub;

  /// Subtitle and small key label to change an unlocked group currency.
  ///
  /// In en, this message translates to:
  /// **'Change'**
  String get settingsCurrencyChange;

  /// Accessibility label for the dashed currency lock key on Group settings.
  ///
  /// In en, this message translates to:
  /// **'Currency locked'**
  String get settingsCurrencyLockedAria;

  /// Title of the currency picker sheet opened from Group settings.
  ///
  /// In en, this message translates to:
  /// **'Change currency'**
  String get settingsCurrencySheetTitle;

  /// Note under the settings list explaining the currency lock rule.
  ///
  /// In en, this message translates to:
  /// **'Currency can only change while the group has no expenses or payments at all, soft-deleted ones included.'**
  String get settingsCurrencyNote;

  /// Title of the mute notifications toggle on Group settings.
  ///
  /// In en, this message translates to:
  /// **'Mute notifications'**
  String get settingsMuteTitle;

  /// Subtitle of the mute notifications toggle on Group settings.
  ///
  /// In en, this message translates to:
  /// **'Silence push for this group only'**
  String get settingsMuteSubtitle;

  /// Member count and active invite link count on the Members & invites settings row.
  ///
  /// In en, this message translates to:
  /// **'{members, plural, =1{1 member} other{{members} members}} · {links, plural, =1{1 active link} other{{links} active links}}'**
  String settingsMembersMeta(int members, int links);

  /// Section header for destructive group settings.
  ///
  /// In en, this message translates to:
  /// **'Danger zone'**
  String get settingsDangerZone;

  /// Right-side mono hint on the Danger zone section header.
  ///
  /// In en, this message translates to:
  /// **'Careful'**
  String get settingsCareful;

  /// Title of the Leave group danger row.
  ///
  /// In en, this message translates to:
  /// **'Leave group'**
  String get settingsLeaveTitle;

  /// Hint under an enabled Leave group row.
  ///
  /// In en, this message translates to:
  /// **'History stays readable under Left groups.'**
  String get settingsLeaveEnabledHint;

  /// Hint under a Leave group row blocked by a non-zero pairwise balance.
  ///
  /// In en, this message translates to:
  /// **'Settle your balance in this group first.'**
  String get settingsLeaveBalanceHint;

  /// Hint under a Leave group row blocked because the caller is the only member.
  ///
  /// In en, this message translates to:
  /// **'Delete the group instead — you are the only member.'**
  String get settingsLeaveOnlyMemberHint;

  /// Title of the Delete group danger row.
  ///
  /// In en, this message translates to:
  /// **'Delete group'**
  String get settingsDeleteTitle;

  /// Hint under an enabled Delete group row.
  ///
  /// In en, this message translates to:
  /// **'Permanently deletes the group.'**
  String get settingsDeleteEnabledHint;

  /// Hint under a Delete group row blocked by existing rows.
  ///
  /// In en, this message translates to:
  /// **'Only available before the first expense or payment.'**
  String get settingsDeleteNotEmptyHint;

  /// Hint under a Delete group row when another member owns the group.
  ///
  /// In en, this message translates to:
  /// **'{name} is the owner.'**
  String settingsDeleteOwnerHint(String name);

  /// Notice shown when the server rejects a currency change as locked.
  ///
  /// In en, this message translates to:
  /// **'Currency can\'t change because expenses or payments exist.'**
  String get settingsErrorCurrencyLocked;

  /// Notice shown when the server rejects group deletion as not empty.
  ///
  /// In en, this message translates to:
  /// **'This group still has expenses or payments. It can\'t be deleted.'**
  String get settingsErrorGroupNotEmpty;

  /// Top-right key on Members & invites opening the Add known member sheet.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get membersAddKey;

  /// Section header for the active member list.
  ///
  /// In en, this message translates to:
  /// **'Members'**
  String get membersSectionTitle;

  /// Member section meta line with role hint.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 member · roles} other{{count} members · roles}}'**
  String membersSectionMeta(int count);

  /// Role badge for a group owner.
  ///
  /// In en, this message translates to:
  /// **'Owner'**
  String get membersRoleOwner;

  /// Role badge for a regular group member.
  ///
  /// In en, this message translates to:
  /// **'Member'**
  String get membersRoleMember;

  /// Small key on an eligible member row to remove that member.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get membersRemoveKey;

  /// Note under the member list explaining removal and leave rules.
  ///
  /// In en, this message translates to:
  /// **'Any active member can edit any expense. Only the owner can remove a zero-balance member; a member may leave only when their pairwise balance with everyone is zero.'**
  String get membersNote;

  /// Section header for active invite links.
  ///
  /// In en, this message translates to:
  /// **'Invite links'**
  String get membersInviteLinksTitle;

  /// Right-side mono hint on the Invite links section header.
  ///
  /// In en, this message translates to:
  /// **'Revocable'**
  String get membersRevocable;

  /// Empty invite links card kicker.
  ///
  /// In en, this message translates to:
  /// **'No active invite links'**
  String get membersNoInvitesTitle;

  /// Empty invite links card body copy.
  ///
  /// In en, this message translates to:
  /// **'Create a link and share it. Anyone signed in who opens it can join this group until it expires or is revoked.'**
  String get membersNoInvitesBody;

  /// Signal key opening the Share invite sheet from the empty invite state.
  ///
  /// In en, this message translates to:
  /// **'Create invite link'**
  String get membersCreateInviteLink;

  /// Tall key opening the Share invite sheet when active links exist.
  ///
  /// In en, this message translates to:
  /// **'Create another invite link'**
  String get membersCreateAnotherInvite;

  /// Small key to revoke an active invite link.
  ///
  /// In en, this message translates to:
  /// **'Revoke'**
  String get membersRevokeKey;

  /// Note under the Invite links section.
  ///
  /// In en, this message translates to:
  /// **'Invite links are multi-use (up to 10) and expire after 7 days by default. Tokens are stored only as a hash on the server.'**
  String get membersInviteNote;

  /// Notice shown after an invite link is revoked.
  ///
  /// In en, this message translates to:
  /// **'Invite link revoked.'**
  String get membersInviteRevokedNotice;

  /// Notice shown when revoking an invite link fails offline or on the network.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t revoke the invite link. Check your connection and try again.'**
  String get inviteRevokeError;

  /// Notice shown after adding a known person to the group.
  ///
  /// In en, this message translates to:
  /// **'{name} added to the group.'**
  String membersMemberAddedNotice(String name);

  /// Notice shown after removing a zero-balance member from the group.
  ///
  /// In en, this message translates to:
  /// **'{name} removed from the group.'**
  String membersMemberRemovedNotice(String name);

  /// Notice shown when the server rejects adding a member at the 64-member limit.
  ///
  /// In en, this message translates to:
  /// **'This group has reached its member limit.'**
  String get membersErrorMemberLimit;

  /// Notice shown when the server rejects leaving or removing a non-zero-balance member.
  ///
  /// In en, this message translates to:
  /// **'Settle this balance in this group first.'**
  String get membersErrorBalanceNotZero;

  /// Title of the Add known member full sheet.
  ///
  /// In en, this message translates to:
  /// **'Add to {group}'**
  String addMemberTitle(String group);

  /// Lede copy at the top of the Add known member sheet.
  ///
  /// In en, this message translates to:
  /// **'Pick someone you already share a group with. No directory search, no email lookup.'**
  String get addMemberLede;

  /// Empty candidates card kicker on the Add known member sheet.
  ///
  /// In en, this message translates to:
  /// **'Nobody new to add'**
  String get addMemberEmptyTitle;

  /// Empty candidates card body on the Add known member sheet.
  ///
  /// In en, this message translates to:
  /// **'Everyone you share a group with is already in {group}. Invite someone with a link instead.'**
  String addMemberEmptyBody(String group);

  /// Fallback candidate meta when shared group names are unavailable.
  ///
  /// In en, this message translates to:
  /// **'Shares a group with you'**
  String get addMemberSharesGroupWithYou;

  /// Accessibility label for a candidate row on the Add known member sheet.
  ///
  /// In en, this message translates to:
  /// **'Add {name}'**
  String addMemberCandidateAria(String name);

  /// Note at the bottom of the Add known member sheet.
  ///
  /// In en, this message translates to:
  /// **'Adding a known person makes them an active member immediately. They can see the group and its history.'**
  String get addMemberNote;

  /// Notice after confirming Leave group.
  ///
  /// In en, this message translates to:
  /// **'You left {group}.'**
  String groupLeftNotice(String group);

  /// Notice after confirming Delete group.
  ///
  /// In en, this message translates to:
  /// **'Deleted {group}.'**
  String groupDeletedNotice(String group);

  /// Accessibility label combining a settings row title and its subtitle or hint.
  ///
  /// In en, this message translates to:
  /// **'{title}, {subtitle}'**
  String settingsRowAria(String title, String subtitle);

  /// Accessibility label for a member row Remove key.
  ///
  /// In en, this message translates to:
  /// **'Remove {name}'**
  String membersRemoveAria(String name);

  /// Accessibility label for an invite row Revoke key including its expiry/use meta.
  ///
  /// In en, this message translates to:
  /// **'Revoke invite link, {meta}'**
  String membersRevokeAria(String meta);

  /// Accessibility label for a member row's paid out-of-pocket figure.
  ///
  /// In en, this message translates to:
  /// **'{name}, paid {amount} in {currency}'**
  String membersPaidAria(String name, String amount, String currency);

  /// Mono kicker above the Friends tab title.
  ///
  /// In en, this message translates to:
  /// **'People you share groups with'**
  String get friendsKicker;

  /// Placeholder inside the Friends tab search bar.
  ///
  /// In en, this message translates to:
  /// **'Search friends'**
  String get friendsSearchPlaceholder;

  /// Friends list section header with zero-padded count.
  ///
  /// In en, this message translates to:
  /// **'Your friends · {count}'**
  String friendsSectionHeader(String count);

  /// Right-side label on the Friends and Friend detail balance sections.
  ///
  /// In en, this message translates to:
  /// **'Per currency'**
  String get friendsPerCurrency;

  /// Muted chip and balance row status when a friend or currency balance is zero.
  ///
  /// In en, this message translates to:
  /// **'Settled'**
  String get friendsSettled;

  /// No-hits line when the Friends search has no matches.
  ///
  /// In en, this message translates to:
  /// **'Nobody matches “{query}”'**
  String friendsNoMatches(String query);

  /// Empty-state card kicker on the Friends tab.
  ///
  /// In en, this message translates to:
  /// **'No friends yet'**
  String get friendsEmptyTitle;

  /// Empty-state card body on the Friends tab.
  ///
  /// In en, this message translates to:
  /// **'Friends are everyone you share an active group with. Create a group and invite someone to get started.'**
  String get friendsEmptyBody;

  /// Note under the Friends list explaining per-currency chips.
  ///
  /// In en, this message translates to:
  /// **'One chip per currency: positive means they owe you. Tap a person for their shared groups. To settle up, open the group the balance belongs to.'**
  String get friendsNote;

  /// Accessibility label for a friend row with open balances.
  ///
  /// In en, this message translates to:
  /// **'{name}, {balances}'**
  String friendsRowAria(String name, String balances);

  /// Accessibility label for a friend row with no open balances.
  ///
  /// In en, this message translates to:
  /// **'{name}, settled'**
  String friendsRowAriaSettled(String name);

  /// Accessibility fragment for a positive friend balance in one currency.
  ///
  /// In en, this message translates to:
  /// **'owes you {amount} in {currency}'**
  String friendsBalanceOwesYouAria(String amount, String currency);

  /// Accessibility fragment for a negative friend balance in one currency.
  ///
  /// In en, this message translates to:
  /// **'you owe {amount} in {currency}'**
  String friendsBalanceYouOweAria(String amount, String currency);

  /// Shared group count in the Friend detail profile tile and Shared groups header.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 shared group} other{{count} shared groups}}'**
  String friendDetailSharedGroupCount(int count);

  /// Section header for per-currency balances on Friend detail.
  ///
  /// In en, this message translates to:
  /// **'Pairwise balances'**
  String get friendDetailPairwiseBalances;

  /// Friend detail balance row status when the friend owes you.
  ///
  /// In en, this message translates to:
  /// **'Owes you'**
  String get friendDetailOwesYou;

  /// Friend detail balance row status when you owe the friend.
  ///
  /// In en, this message translates to:
  /// **'You owe'**
  String get friendDetailYouOwe;

  /// Empty-state card kicker on Friend detail when every currency balance is zero.
  ///
  /// In en, this message translates to:
  /// **'No open balance'**
  String get friendDetailEmptyTitle;

  /// Empty-state card body on Friend detail.
  ///
  /// In en, this message translates to:
  /// **'You are all square with {name} across every shared currency.'**
  String friendDetailEmptyBody(String name);

  /// Note under the Friend detail balances explaining per-currency rows.
  ///
  /// In en, this message translates to:
  /// **'One row per currency. Nothing is combined across currencies. To add an expense or settle up, open one of the shared groups.'**
  String get friendDetailNote;

  /// Section header for shared groups on Friend detail.
  ///
  /// In en, this message translates to:
  /// **'Shared groups'**
  String get friendDetailSharedGroups;

  /// Accessibility label for one Friend detail currency balance row.
  ///
  /// In en, this message translates to:
  /// **'{code}, {name}, {status}, {amount}'**
  String friendsBalanceRowAria(
    String code,
    String name,
    String status,
    String amount,
  );

  /// Mono scope kicker on the Activity tab when no group filter is selected.
  ///
  /// In en, this message translates to:
  /// **'All groups'**
  String get activityAllGroups;

  /// Filter chip label showing events across every active group.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get activityFilterAll;

  /// Accessibility label for the Activity filter chips row.
  ///
  /// In en, this message translates to:
  /// **'Filter activity by group'**
  String get activityFilterLabel;

  /// Empty-state card kicker on the Activity tab when there are no events.
  ///
  /// In en, this message translates to:
  /// **'No activity yet'**
  String get activityEmptyTitle;

  /// Empty-state card body copy on the Activity tab.
  ///
  /// In en, this message translates to:
  /// **'Expenses, payments, comments and group changes appear here as they happen, across all your groups.'**
  String get activityEmptyBody;

  /// Filter no-events line when the selected group has no activity.
  ///
  /// In en, this message translates to:
  /// **'Nothing in this group yet'**
  String get activityNoEventsInGroup;

  /// Activity row sentence for an added expense.
  ///
  /// In en, this message translates to:
  /// **'{name} added {description}'**
  String activityExpenseAdded(String name, String description);

  /// Activity row sentence for an updated expense.
  ///
  /// In en, this message translates to:
  /// **'{name} updated {description}'**
  String activityExpenseUpdated(String name, String description);

  /// Activity row sentence for a deleted expense.
  ///
  /// In en, this message translates to:
  /// **'{name} deleted {description}'**
  String activityExpenseDeleted(String name, String description);

  /// Activity row sentence for a recorded settlement; the amount is shown on the right.
  ///
  /// In en, this message translates to:
  /// **'{from} paid {to}'**
  String activitySettlementRecorded(String from, String to);

  /// Activity row meta line for a settlement payment.
  ///
  /// In en, this message translates to:
  /// **'{group} · payment'**
  String activityMetaPayment(String group);

  /// Activity row sentence for a comment.
  ///
  /// In en, this message translates to:
  /// **'{name} commented on {description}'**
  String activityCommentAdded(String name, String description);

  /// Activity row meta line for a comment including the quoted body.
  ///
  /// In en, this message translates to:
  /// **'{group} · “{body}”'**
  String activityCommentMeta(String group, String body);

  /// Fallback expense description in Activity copy when the local expense is unavailable.
  ///
  /// In en, this message translates to:
  /// **'an expense'**
  String get activityUnknownExpense;

  /// Activity row sentence when a member joins a group.
  ///
  /// In en, this message translates to:
  /// **'{name} joined {group}'**
  String activityMemberJoined(String name, String group);

  /// Activity row sentence when a member leaves or is removed from a group.
  ///
  /// In en, this message translates to:
  /// **'{name} left {group}'**
  String activityMemberLeft(String name, String group);

  /// Activity row sentence when Simplify debts is turned on.
  ///
  /// In en, this message translates to:
  /// **'{name} turned on Simplify debts'**
  String activitySettingsSimplifyOn(String name);

  /// Activity row sentence when Simplify debts is turned off.
  ///
  /// In en, this message translates to:
  /// **'{name} turned off Simplify debts'**
  String activitySettingsSimplifyOff(String name);

  /// Activity row sentence when the group currency changes.
  ///
  /// In en, this message translates to:
  /// **'{name} changed the currency to {currency}'**
  String activitySettingsCurrency(String name, String currency);

  /// Mono kicker above the Account tab title.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get accountKicker;

  /// Subtitle for the Profile row on Account.
  ///
  /// In en, this message translates to:
  /// **'Name, avatar colour'**
  String get accountRowProfileSub;

  /// Subtitle for the Notifications row on Account combining enabled push types and muted active groups.
  ///
  /// In en, this message translates to:
  /// **'{types} of 6 types on · {groups, plural, =1{1 muted group} other{{groups} muted groups}}'**
  String accountNotificationsSummary(int types, int groups);

  /// Title for the Sync status row on Account.
  ///
  /// In en, this message translates to:
  /// **'Sync status'**
  String get accountSyncStatus;

  /// Subtitle for the Account sync row when idle and synced.
  ///
  /// In en, this message translates to:
  /// **'Up to date · last synced just now'**
  String get accountSyncUpToDate;

  /// Subtitle for the Account sync row while syncing.
  ///
  /// In en, this message translates to:
  /// **'Syncing now…'**
  String get accountSyncSyncing;

  /// Subtitle for the Account sync row with pending outbox changes.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 change waiting to sync} other{{count} changes waiting to sync}}'**
  String accountSyncPending(int count);

  /// Subtitle for the Account sync row while offline.
  ///
  /// In en, this message translates to:
  /// **'Offline · saved on this device'**
  String get accountSyncOffline;

  /// Subtitle for the Account sync row while retrying.
  ///
  /// In en, this message translates to:
  /// **'Retrying · connection issue'**
  String get accountSyncRetrying;

  /// Title for the Server row on Account.
  ///
  /// In en, this message translates to:
  /// **'Server'**
  String get accountRowServer;

  /// Subtitle for the Server row on Account.
  ///
  /// In en, this message translates to:
  /// **'{host} · change to self-host'**
  String accountServerSub(String host);

  /// Subtitle for the About row on Account.
  ///
  /// In en, this message translates to:
  /// **'Version, licences, source'**
  String get accountRowAboutSub;

  /// Title for the Sign out row on Account.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get accountSignOut;

  /// Subtitle for the Sign out row on Account.
  ///
  /// In en, this message translates to:
  /// **'Unsynced changes are checked first'**
  String get accountSignOutSub;

  /// Title for the Delete account row on Account.
  ///
  /// In en, this message translates to:
  /// **'Delete account'**
  String get accountDelete;

  /// Subtitle for the Delete account row on Account.
  ///
  /// In en, this message translates to:
  /// **'Anonymises you · group history stays correct'**
  String get accountDeleteSub;

  /// Left mono footer label on Account.
  ///
  /// In en, this message translates to:
  /// **'Teilo 0.1 · MIT'**
  String get accountFooterVersion;

  /// Error notice shown when deleting the account fails because the device is offline.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t delete your account. Check your connection and try again.'**
  String get accountDeleteError;

  /// Error notice shown when the server rejects or fails account deletion.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t delete your account. Try again in a moment.'**
  String get accountDeleteServerError;

  /// Typed notice shown after deleting the account and returning to Welcome.
  ///
  /// In en, this message translates to:
  /// **'Your account was deleted. Group history stays correct for others.'**
  String get accountDeletedNotice;

  /// Mono kicker above the Profile edit heading.
  ///
  /// In en, this message translates to:
  /// **'How you appear to groups'**
  String get profileKicker;

  /// Label above the avatar colour swatches on Profile edit.
  ///
  /// In en, this message translates to:
  /// **'Avatar colour'**
  String get profileAvatarColour;

  /// Right-side hint beside the avatar colour label on Profile edit.
  ///
  /// In en, this message translates to:
  /// **'Deterministic if untouched'**
  String get profileAvatarColourHint;

  /// Label for the read-only email field on Profile edit.
  ///
  /// In en, this message translates to:
  /// **'Email · read-only'**
  String get profileEmailLabel;

  /// Note under the read-only email field on Profile edit.
  ///
  /// In en, this message translates to:
  /// **'Email is managed by your sign-in provider. Changing it happens in Supabase Auth, not in Teilo.'**
  String get profileEmailNote;

  /// Primary CTA label on Profile edit.
  ///
  /// In en, this message translates to:
  /// **'Save profile'**
  String get profileSave;

  /// Busy CTA label while saving the profile locally.
  ///
  /// In en, this message translates to:
  /// **'Saving…'**
  String get profileSaving;

  /// Typed notice shown after saving the profile and returning to Account.
  ///
  /// In en, this message translates to:
  /// **'Profile saved.'**
  String get profileSavedNotice;

  /// Mono kicker above the Notification settings heading.
  ///
  /// In en, this message translates to:
  /// **'Push & alerts'**
  String get notificationsKicker;

  /// Section header for push notification type toggles.
  ///
  /// In en, this message translates to:
  /// **'Push types'**
  String get notificationsSectionTypes;

  /// Right-side hint for the push types section.
  ///
  /// In en, this message translates to:
  /// **'All on by default'**
  String get notificationsAllOn;

  /// Push type toggle label for added expenses.
  ///
  /// In en, this message translates to:
  /// **'Expenses added'**
  String get notificationsExpenseAdded;

  /// Subtitle for the Expenses added push type toggle.
  ///
  /// In en, this message translates to:
  /// **'Someone adds an expense'**
  String get notificationsExpenseAddedSub;

  /// Push type toggle label for updated expenses.
  ///
  /// In en, this message translates to:
  /// **'Expenses updated'**
  String get notificationsExpenseUpdated;

  /// Subtitle for the Expenses updated push type toggle.
  ///
  /// In en, this message translates to:
  /// **'Someone edits an expense'**
  String get notificationsExpenseUpdatedSub;

  /// Push type toggle label for deleted expenses.
  ///
  /// In en, this message translates to:
  /// **'Expenses deleted'**
  String get notificationsExpenseDeleted;

  /// Subtitle for the Expenses deleted push type toggle.
  ///
  /// In en, this message translates to:
  /// **'Someone deletes an expense'**
  String get notificationsExpenseDeletedSub;

  /// Push type toggle label for recorded payments.
  ///
  /// In en, this message translates to:
  /// **'Payments recorded'**
  String get notificationsSettlementRecorded;

  /// Subtitle for the Payments recorded push type toggle.
  ///
  /// In en, this message translates to:
  /// **'Someone records a settlement'**
  String get notificationsSettlementRecordedSub;

  /// Push type toggle label for comments.
  ///
  /// In en, this message translates to:
  /// **'Comments'**
  String get notificationsCommentAdded;

  /// Subtitle for the Comments push type toggle.
  ///
  /// In en, this message translates to:
  /// **'Someone comments on an expense'**
  String get notificationsCommentAddedSub;

  /// Push type toggle label for members joining.
  ///
  /// In en, this message translates to:
  /// **'Members joining'**
  String get notificationsMemberJoined;

  /// Subtitle for the Members joining push type toggle.
  ///
  /// In en, this message translates to:
  /// **'Someone joins a group'**
  String get notificationsMemberJoinedSub;

  /// Note under the push types list explaining optional push.
  ///
  /// In en, this message translates to:
  /// **'Push is optional. If this server has no push configured, Teilo still syncs when you open it.'**
  String get notificationsPushNote;

  /// Section header for per-group mute toggles.
  ///
  /// In en, this message translates to:
  /// **'Muted groups'**
  String get notificationsMutedGroups;

  /// Live muted group count beside the Muted groups header.
  ///
  /// In en, this message translates to:
  /// **'{count} muted'**
  String notificationsMutedCount(int count);

  /// Subtitle for each group mute row on Notification settings.
  ///
  /// In en, this message translates to:
  /// **'Mute this group’s notifications'**
  String get notificationsMuteGroupSub;

  /// Note under the muted groups list.
  ///
  /// In en, this message translates to:
  /// **'Muting a group silences push for it without changing your per-type preferences. Activity is still recorded.'**
  String get notificationsMuteNote;

  /// Empty line shown when there are no active groups to mute.
  ///
  /// In en, this message translates to:
  /// **'No groups to mute yet'**
  String get notificationsNoGroups;

  /// Inline hint shown when OS push permission is denied.
  ///
  /// In en, this message translates to:
  /// **'Notifications are turned off in system settings. Open settings to allow push alerts.'**
  String get notificationsPermissionDenied;

  /// Link opening OS notification settings.
  ///
  /// In en, this message translates to:
  /// **'Open settings'**
  String get notificationsOpenSettings;

  /// Mono kicker on Left groups and subtitle for the Left groups row on Account.
  ///
  /// In en, this message translates to:
  /// **'Read-only history'**
  String get leftGroupsKicker;

  /// Lede copy under the Left groups heading.
  ///
  /// In en, this message translates to:
  /// **'You left these groups. They no longer appear on Groups, Friends or Activity; the history already on this device stays readable.'**
  String get leftGroupsLede;

  /// Empty-state card kicker on Left groups.
  ///
  /// In en, this message translates to:
  /// **'No left groups'**
  String get leftGroupsEmptyTitle;

  /// Empty-state card body copy on Left groups.
  ///
  /// In en, this message translates to:
  /// **'When you leave a group it appears here, read-only.'**
  String get leftGroupsEmptyBody;

  /// Right-side status on a left group row.
  ///
  /// In en, this message translates to:
  /// **'Read-only'**
  String get leftGroupsReadOnly;

  /// Small right-side sub-status on a left group row.
  ///
  /// In en, this message translates to:
  /// **'Left'**
  String get leftGroupsLeft;

  /// Note under the Left groups list.
  ///
  /// In en, this message translates to:
  /// **'A left group is read-only: no new expenses, payments, comments or invites. The server sends no further changes for it.'**
  String get leftGroupsNote;

  /// Accessibility label for a left group row.
  ///
  /// In en, this message translates to:
  /// **'{name}, {last}, {meta}, read-only'**
  String leftGroupsRowAria(String name, String last, String meta);

  /// Display heading on the About screen.
  ///
  /// In en, this message translates to:
  /// **'About Teilo'**
  String get aboutHeading;

  /// Mono kicker above the About Teilo heading.
  ///
  /// In en, this message translates to:
  /// **'Open source · MIT'**
  String get aboutKicker;

  /// Hero build line on About for non-release builds.
  ///
  /// In en, this message translates to:
  /// **'dev build · {host}'**
  String aboutDevBuildHost(String host);

  /// Hero server host line on About for release builds.
  ///
  /// In en, this message translates to:
  /// **'{host}'**
  String aboutHost(String host);

  /// Title of the Licence row on About.
  ///
  /// In en, this message translates to:
  /// **'Licence'**
  String get aboutLicenceTitle;

  /// Subtitle of the Licence row on About.
  ///
  /// In en, this message translates to:
  /// **'MIT · source and issue tracker in the repository'**
  String get aboutLicenceSub;

  /// Title of the Third-party notices row on About.
  ///
  /// In en, this message translates to:
  /// **'Third-party notices'**
  String get aboutThirdPartyTitle;

  /// Subtitle of the Third-party notices row on About.
  ///
  /// In en, this message translates to:
  /// **'Flutter · Archivo · Inter Tight · JetBrains Mono · Lucide icons · packages'**
  String get aboutThirdPartySub;

  /// Title of the Fonts row on About.
  ///
  /// In en, this message translates to:
  /// **'Fonts'**
  String get aboutFontsTitle;

  /// Subtitle of the Fonts row on About.
  ///
  /// In en, this message translates to:
  /// **'Archivo & Inter Tight & JetBrains Mono · SIL Open Font License 1.1'**
  String get aboutFontsSub;

  /// Title of the Privacy row on About.
  ///
  /// In en, this message translates to:
  /// **'Privacy'**
  String get aboutPrivacyTitle;

  /// Subtitle of the Privacy row on About.
  ///
  /// In en, this message translates to:
  /// **'No telemetry, no analytics, no ads'**
  String get aboutPrivacySub;

  /// Note under the About rows.
  ///
  /// In en, this message translates to:
  /// **'Teilo is an open-source expense splitter. One currency per group, integer minor units, local-first sync. Your data stays on this device until it syncs to your server.'**
  String get aboutNote;

  /// Title of the Sync status compact sheet.
  ///
  /// In en, this message translates to:
  /// **'Sync status'**
  String get syncStatusTitle;

  /// Mono label beside the sync status pill in the Sync status sheet.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get syncSheetStatusLabel;

  /// Sync status sheet sentence when synced and idle.
  ///
  /// In en, this message translates to:
  /// **'Everything is up to date.'**
  String get syncSheetIdleBody;

  /// Sync status sheet sentence while syncing.
  ///
  /// In en, this message translates to:
  /// **'Pushing and draining the outbox, then pulling changes…'**
  String get syncSheetSyncingBody;

  /// Sync status sheet sentence while retrying.
  ///
  /// In en, this message translates to:
  /// **'Could not reach the server. Retrying automatically.'**
  String get syncSheetRetryingBody;

  /// Label of the last synced row in the Sync status sheet.
  ///
  /// In en, this message translates to:
  /// **'Last synced'**
  String get syncSheetLastSynced;

  /// Label of the pending count row in the Sync status sheet.
  ///
  /// In en, this message translates to:
  /// **'Pending'**
  String get syncSheetPending;

  /// Pending row subtitle in the Sync status sheet.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 change waiting} other{{count} changes waiting}}'**
  String syncSheetPendingSummary(int count);

  /// Section heading above pending outbox rows in the Sync status sheet.
  ///
  /// In en, this message translates to:
  /// **'Waiting to sync'**
  String get syncSheetWaitingToSync;

  /// Trailing section label above pending outbox rows in the Sync status sheet.
  ///
  /// In en, this message translates to:
  /// **'Outbox'**
  String get syncSheetOutbox;

  /// Manual sync action label on the Sync status sheet.
  ///
  /// In en, this message translates to:
  /// **'Sync now'**
  String get syncNow;

  /// Note at the bottom of the Sync status sheet.
  ///
  /// In en, this message translates to:
  /// **'Sync runs in the background when connected; with SSE connected no polling runs. Manual sync is always safe to retry — every mutation carries an idempotency key.'**
  String get syncSheetNote;

  /// Last synced value when the device has not completed a sync yet.
  ///
  /// In en, this message translates to:
  /// **'Not synced yet'**
  String get syncSheetNeverSynced;

  /// Relative last-synced label for less than a minute ago.
  ///
  /// In en, this message translates to:
  /// **'just now'**
  String get syncRelativeJustNow;

  /// Relative last-synced label in minutes.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 min ago} other{{count} min ago}}'**
  String syncRelativeMinutes(int count);

  /// Relative last-synced label in hours.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 hour ago} other{{count} hours ago}}'**
  String syncRelativeHours(int count);

  /// Pending outbox item label for a settlement payment.
  ///
  /// In en, this message translates to:
  /// **'{from} → {to}'**
  String syncOutboxSettlementItem(String from, String to);

  /// Non-blocking notice shown when a manual sync fails.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t sync. Your changes are safe on this device.'**
  String get syncFailedNotice;

  /// Notice shown when signing out or wiping local data fails.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t sign out. Your session and data are still on this device.'**
  String get signOutFailedNotice;

  /// Subtitle on the Account Sign out row while sign-out is in progress.
  ///
  /// In en, this message translates to:
  /// **'Signing out…'**
  String get accountSigningOut;

  /// Mono kicker on the Sign out sheet when unsynced changes exist.
  ///
  /// In en, this message translates to:
  /// **'Unsynced changes'**
  String get signoutKickerPending;

  /// Mono kicker on the Sign out sheet when everything is synced.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get signoutKickerClean;

  /// Title on the Sign out sheet with unsynced changes.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 unsynced change} other{{count} unsynced changes}}'**
  String signoutPendingTitle(int count);

  /// Body copy on the Sign out sheet with unsynced changes.
  ///
  /// In en, this message translates to:
  /// **'These changes have not reached the server yet. Sync now, or sign out and discard them from this device.'**
  String get signoutPendingBody;

  /// Primary action on the Sign out sheet when changes are pending.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 change · Sync now} other{{count} changes · Sync now}}'**
  String signoutSyncNow(int count);

  /// Destructive action on the Sign out sheet that discards pending changes.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Sign out and discard 1 change} other{Sign out and discard {count} changes}}'**
  String signoutDiscard(int count);

  /// Title on the Sign out sheet when everything is synced.
  ///
  /// In en, this message translates to:
  /// **'Sign out?'**
  String get signoutCleanTitle;

  /// Body copy on the Sign out sheet when everything is synced.
  ///
  /// In en, this message translates to:
  /// **'Your changes are synced. Signing out clears this device’s local database.'**
  String get signoutCleanBody;

  /// Timestamp label on a foreground in-app notification banner.
  ///
  /// In en, this message translates to:
  /// **'now'**
  String get bannerTimeNow;

  /// Server-wins conflict notice naming the item and actor.
  ///
  /// In en, this message translates to:
  /// **'{item} was changed by {actor}; your edit was not applied.'**
  String noticeConflict(String item, String actor);

  /// Fallback item name when a conflict notice cannot resolve the entity locally.
  ///
  /// In en, this message translates to:
  /// **'This item'**
  String get noticeFallbackItem;

  /// Notice when the caller is no longer an active member of a group.
  ///
  /// In en, this message translates to:
  /// **'You left this group.'**
  String get noticeLeftGroup;

  /// Notice when a pending edit is rejected after leaving the group.
  ///
  /// In en, this message translates to:
  /// **'You left this group; your edit was not applied.'**
  String get noticeLeftGroupRejected;

  /// Notice shown after a cursor reset refreshes local state from the server.
  ///
  /// In en, this message translates to:
  /// **'This device was refreshed from the server to stay in sync.'**
  String get noticeRefreshedFromServer;

  /// Notice shown after signing out and discarding unsynced changes.
  ///
  /// In en, this message translates to:
  /// **'Signed out. Unsynced changes were discarded.'**
  String get signedOutDiscardedNotice;

  /// Fallback notice when a notification deep-link target is unknown, expired or missing.
  ///
  /// In en, this message translates to:
  /// **'This item is no longer available.'**
  String get noticeNotificationTargetUnavailable;

  /// Fallback expense label used in localised foreground push banner copy.
  ///
  /// In en, this message translates to:
  /// **'an expense'**
  String get pushBannerFallbackExpense;

  /// Fallback foreground banner body for expense_added when server text is absent.
  ///
  /// In en, this message translates to:
  /// **'Added {description}'**
  String pushBannerExpenseAdded(String description);

  /// Fallback foreground banner body for expense_updated when server text is absent.
  ///
  /// In en, this message translates to:
  /// **'Updated {description}'**
  String pushBannerExpenseUpdated(String description);

  /// Fallback foreground banner body for expense_deleted when server text is absent.
  ///
  /// In en, this message translates to:
  /// **'Deleted {description}'**
  String pushBannerExpenseDeleted(String description);

  /// Fallback foreground banner body for settlement_recorded when server text is absent.
  ///
  /// In en, this message translates to:
  /// **'Recorded a payment'**
  String get pushBannerSettlementRecorded;

  /// Fallback foreground banner body for comment_added when server text is absent.
  ///
  /// In en, this message translates to:
  /// **'Commented on {description}'**
  String pushBannerCommentAdded(String description);

  /// Fallback foreground banner body for member_joined when server text is absent.
  ///
  /// In en, this message translates to:
  /// **'Joined the group'**
  String get pushBannerMemberJoined;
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
