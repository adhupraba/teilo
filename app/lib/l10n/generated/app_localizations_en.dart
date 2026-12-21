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
      'Split expenses with friends, offline-first, in each group’s own currency. Money that is always right.';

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
  String get friendDetailTitle => 'Friend';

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
  String get joinLoading => 'Loading invite…';

  @override
  String joinLede(String name) {
    return '$name invited you to join this group.';
  }

  @override
  String get joinMembersLabel => 'Members';

  @override
  String joinMembersAfterJoin(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count members after you join',
      one: '1 member after you join',
    );
    return '$_temp0';
  }

  @override
  String get joinCurrencyLabel => 'Currency';

  @override
  String joinCurrencyValue(String code) {
    return '$code · one currency for this group';
  }

  @override
  String get joinSignedInAs => 'Signed in as';

  @override
  String get joinSignedInFallback => 'your account';

  @override
  String joinCta(String group) {
    return 'Join $group';
  }

  @override
  String get joinJoining => 'Joining…';

  @override
  String get joinNotNow => 'Not now';

  @override
  String joinNote(String currency) {
    return 'Joining makes you an active member. You’ll see expenses, balances and payments in $currency only.';
  }

  @override
  String get joinNetworkError =>
      'Couldn\'t load this invite. Check your connection and try again.';

  @override
  String get joinJoinError =>
      'Couldn\'t join the group. Check your connection and try again.';

  @override
  String get inviteExpiredTitle => 'This invite has expired';

  @override
  String get inviteExpiredBody =>
      'The link is expired, revoked or has reached its maximum number of uses. Ask a group member for a new link.';

  @override
  String get inviteExpiredNote =>
      'Invite links expire after 7 days by default and can be revoked at any time by any member of the group.';

  @override
  String get inviteInvalidTitle => 'This invite link doesn\'t work';

  @override
  String get inviteInvalidBody =>
      'The link is invalid or no longer available. Ask a group member for a new link.';

  @override
  String get inviteBackToGroups => 'Back to Groups';

  @override
  String get authCallbackTitle => 'Confirming your email';

  @override
  String get pageNotFoundTitle => 'Page not found';

  @override
  String get pageNotFoundBody => 'That link doesn\'t lead anywhere in Teilo.';

  @override
  String get brandMarkLetter => 'T';

  @override
  String get welcomeBrandKicker => 'Teilo · expense splitting';

  @override
  String get welcomeWordmarkDot => '.';

  @override
  String get welcomeBentoKicker => 'One currency per group';

  @override
  String get welcomeBentoTitle => 'Nothing converted, nothing guessed.';

  @override
  String get welcomeBentoOfflineKicker => 'Offline first';

  @override
  String get welcomeBentoOfflineValue => '0 ms';

  @override
  String get welcomeBentoOfflineCaption => 'waits on the network';

  @override
  String get welcomeBentoExactKicker => 'Exact';

  @override
  String get welcomeBentoExactSymbol => '€';

  @override
  String get welcomeBentoExactCaption => 'integer minor units';

  @override
  String welcomeServerEntry(String host) {
    return 'Server · $host';
  }

  @override
  String get welcomeFooterOpenSource => 'Open source · MIT';

  @override
  String get welcomeFooterNoTelemetry => 'No telemetry';

  @override
  String get back => 'Back';

  @override
  String get cancel => 'Cancel';

  @override
  String get signInKicker => 'Your groups are on this device';

  @override
  String get emailLabel => 'Email';

  @override
  String get passwordLabel => 'Password';

  @override
  String get emailPlaceholder => 'you@example.com';

  @override
  String get passwordPlaceholder => '••••••••';

  @override
  String get forgotPasswordLink => 'Forgot password?';

  @override
  String get signingIn => 'Signing in…';

  @override
  String get orContinueWith => 'or continue with';

  @override
  String get continueWithGoogle => 'Continue with Google';

  @override
  String get continueWithApple => 'Continue with Apple';

  @override
  String get newToTeilo => 'New to Teilo?';

  @override
  String get signInLegalNote =>
      'By continuing you agree to the MIT-licensed app’s terms. Teilo has no analytics or tracking.';

  @override
  String get errorEnterEmail => 'Enter your email.';

  @override
  String get errorInvalidEmail => 'Enter a valid email address.';

  @override
  String get errorEnterPassword => 'Enter your password.';

  @override
  String get errorInvalidCredentials => 'Email or password is incorrect';

  @override
  String get errorEmailNotConfirmed => 'Confirm your email before signing in.';

  @override
  String get errorEmailInUse =>
      'An account with this email already exists — sign in instead.';

  @override
  String get errorWeakPassword => 'Use a password with at least 8 characters.';

  @override
  String get errorRateLimited => 'Too many attempts. Try again in a moment.';

  @override
  String get errorNetwork =>
      'Couldn\'t reach the server. Check your connection and try again.';

  @override
  String get errorUnknown => 'Something went wrong. Try again.';

  @override
  String get errorEnterName => 'Enter your name.';

  @override
  String get errorNameTooLong => 'Use 80 characters or fewer.';

  @override
  String get errorPasswordLength => 'Use at least 8 characters.';

  @override
  String get errorPasswordMismatch => 'Passwords do not match.';

  @override
  String get signUpJoinKicker => 'Join Teilo';

  @override
  String get signUpKicker => 'Email + password';

  @override
  String get displayNameLabel => 'Display name';

  @override
  String get displayNamePlaceholder => 'Your name';

  @override
  String get passwordHelper => 'At least 8 characters';

  @override
  String get signUpVerificationHint =>
      'We’ll send a confirmation link to your email if the server requires verification.';

  @override
  String get creatingAccount => 'Creating account…';

  @override
  String get alreadyHaveAccount => 'Already have an account?';

  @override
  String get checkEmailKicker => 'Step 2 of 2';

  @override
  String checkEmailBody(String email) {
    return 'We sent a confirmation link to $email. Open it on this device to finish signing in.';
  }

  @override
  String get checkEmailGenericEmail => 'your email';

  @override
  String get resendEmail => 'Resend email';

  @override
  String get resendingEmail => 'Sending email…';

  @override
  String get useDifferentEmail => 'Use a different email';

  @override
  String get checkEmailNote =>
      'The link opens Teilo through a deep link and returns you to your groups. Links expire after 24 hours.';

  @override
  String confirmationResentNotice(String email) {
    return 'Confirmation email sent again to $email.';
  }

  @override
  String get resendFailedNotice =>
      'Couldn\'t resend the email. Check your connection and try again.';

  @override
  String get forgotPasswordTopKicker => 'Sign in';

  @override
  String get forgotPasswordKicker => 'Account recovery';

  @override
  String get forgotPasswordLede =>
      'Enter the email you use for Teilo. We’ll send a link to choose a new password.';

  @override
  String get sendResetLink => 'Send reset link';

  @override
  String get sendingResetLink => 'Sending link…';

  @override
  String get backToSignIn => 'Back to sign in';

  @override
  String get checkInboxTitle => 'Check your inbox';

  @override
  String checkInboxBody(String email) {
    return 'If an account exists for $email, a reset link is on its way. Open it on this device to choose a new password.';
  }

  @override
  String get resetTopKicker => 'Reset link';

  @override
  String get resetKicker => 'Choose a new password';

  @override
  String get newPasswordLabel => 'New password';

  @override
  String get confirmPasswordLabel => 'Confirm password';

  @override
  String get confirmPasswordPlaceholder => 'Repeat the password';

  @override
  String get updatePassword => 'Update password';

  @override
  String get updatingPassword => 'Updating…';

  @override
  String get resetNote =>
      'This screen opens from the email deep link. If the link has expired, request a new one from Forgot password.';

  @override
  String get passwordUpdatedTitle => 'Password updated';

  @override
  String get passwordUpdatedBody =>
      'Your password has been changed. Sign in with your new password on this device.';

  @override
  String get requestNewLink => 'Request a new link';

  @override
  String get serverKicker => 'Connection';

  @override
  String get serverSubKicker => 'Self-hosters welcome';

  @override
  String get serverLede =>
      'Point Teilo at any Teilo server. The app reads its public auth config from /v1/config before signing in.';

  @override
  String get serverUrlLabel => 'Server URL';

  @override
  String get serverDefaultUrl => 'https://api.teilo.app';

  @override
  String get beforeChangeServer => 'Before you change the server';

  @override
  String get changeServerWarning =>
      'Changing the server signs you out and wipes this device’s local data, including unsynced changes.';

  @override
  String get serverHint =>
      'The hosted instance uses Supabase Auth for identity. To self-host, run one Go binary plus PostgreSQL and point this at it.';

  @override
  String get useThisServer => 'Use this server';

  @override
  String get changeServer => 'Change server';

  @override
  String get serverNote =>
      'The server address is saved on this device only. Nothing is sent until you continue.';

  @override
  String get serverReachError => 'Can\'t reach that server at /v1/config';

  @override
  String get serverUrlInvalidError => 'Enter a valid https server address.';

  @override
  String get serverValidating => 'Checking server…';

  @override
  String get serverSaving => 'Saving server…';

  @override
  String get serverChangedNotice => 'Server changed. Sign in again.';

  @override
  String get serverSavedNotice =>
      'Server saved. Sign in with an account on this server.';

  @override
  String get confirmKicker => 'Please confirm';

  @override
  String confirmLeaveTitle(String group) {
    return 'Leave $group?';
  }

  @override
  String get confirmLeaveBody =>
      'The group will move to Left groups and become read-only on this device. Your history stays.';

  @override
  String get confirmLeaveCta => 'Leave group';

  @override
  String confirmDeleteGroupTitle(String group) {
    return 'Delete $group?';
  }

  @override
  String get confirmDeleteGroupBody =>
      'This permanently deletes the group. It is only allowed while the group has no expenses or payments.';

  @override
  String get confirmDeleteGroupCta => 'Delete group';

  @override
  String get confirmDeleteExpenseTitle => 'Delete this expense?';

  @override
  String get confirmDeleteExpenseBody =>
      'The expense disappears from lists and balances for everyone. Its history entry stays as deleted.';

  @override
  String get confirmDeleteExpenseCta => 'Delete expense';

  @override
  String get confirmDeleteSettlementTitle => 'Delete this payment?';

  @override
  String get confirmDeleteSettlementBody =>
      'The payment disappears from lists and balances for everyone. Its history entry stays as deleted.';

  @override
  String get confirmDeleteSettlementCta => 'Delete payment';

  @override
  String get confirmDeleteAccountTitle => 'Delete your account?';

  @override
  String get confirmDeleteAccountBody =>
      'This is permanent. Your profile is anonymised to “Deleted user”, your email and devices are removed, and historical expenses stay correct for other members.';

  @override
  String get confirmDeleteAccountCta => 'Delete account';

  @override
  String confirmRemoveMemberTitle(String name) {
    return 'Remove $name?';
  }

  @override
  String confirmRemoveMemberBody(String name) {
    return '$name will be removed from this group. Only zero-balance members can be removed.';
  }

  @override
  String get confirmRemoveMemberCta => 'Remove member';

  @override
  String get confirmChangeServerTitle => 'Change server?';

  @override
  String get confirmChangeServerBody =>
      'Changing the server signs you out and wipes this device’s local data, including unsynced changes.';

  @override
  String get confirmChangeServerCta => 'Change server';

  @override
  String bootPercent(int percent) {
    return '$percent%';
  }

  @override
  String get resetLinkExpired => 'This reset link has expired.';

  @override
  String get checkEmailLinkExpiredError =>
      'This confirmation link has expired or is invalid. Resend the email to try again.';

  @override
  String get syncSynced => 'Synced';

  @override
  String get syncSyncing => 'Syncing';

  @override
  String get syncOffline => 'Offline';

  @override
  String get syncRetrying => 'Retrying';

  @override
  String syncPending(int count) {
    return '$count pending';
  }

  @override
  String get syncOfflineStrip => 'Offline — changes are saved on this device';

  @override
  String get syncRetryStrip =>
      'Could not reach the server — retrying in the background.';

  @override
  String get syncActionSemantic => 'Sync now';

  @override
  String get groupsHint =>
      'Each balance stays in its group’s own currency. Nothing is added up across currencies or converted.';

  @override
  String get groupsOwedToYou => 'Owed to you';

  @override
  String get groupsYouOwe => 'You owe';

  @override
  String get groupsAllSquare => 'All square';

  @override
  String groupsGroupCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'groups',
      one: 'group',
    );
    return '$_temp0';
  }

  @override
  String groupsOpenHeader(String count) {
    return 'Open · $count';
  }

  @override
  String get groupsLatestFirst => 'Latest first';

  @override
  String groupsSettledHeader(String count) {
    return 'Settled · $count';
  }

  @override
  String get groupsHistoryKept => 'History kept';

  @override
  String get groupsSettledText => 'Settled';

  @override
  String get groupsEmptyAmount => '—';

  @override
  String get groupsEmpty => 'Empty';

  @override
  String get groupsFooterLeft => 'Every cent accounted for';

  @override
  String get groupsFooterRight => 'Local-first';

  @override
  String get groupsEmptyTitle => 'No groups yet';

  @override
  String get groupsEmptyBody =>
      'Create a group for a trip, a flat or a dinner. Every group keeps its own currency and its own ledger — nothing is added up across currencies.';

  @override
  String get groupsNewGroup => 'New group';

  @override
  String groupsMemberCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count members',
      one: '1 member',
    );
    return '$_temp0';
  }

  @override
  String get groupsMetaNew => 'new';

  @override
  String get groupsNoExpensesYet => 'No expenses yet · invite people to start';

  @override
  String groupsActivityExpenseLine(String payer, String amount, String title) {
    return '$payer paid $amount for $title';
  }

  @override
  String groupsActivitySettlementLine(String from, String to, String amount) {
    return '$from paid $to $amount';
  }

  @override
  String get groupsYouName => 'You';

  @override
  String get groupsYouLowerName => 'you';

  @override
  String get groupsUnknownMember => 'Someone';

  @override
  String groupsRowAriaOwed(String name, String amount) {
    return '$name, you are owed $amount';
  }

  @override
  String groupsRowAriaOwe(String name, String amount) {
    return '$name, you owe $amount';
  }

  @override
  String groupsRowAriaSquare(String name) {
    return '$name, all square';
  }

  @override
  String get dateToday => 'Today';

  @override
  String get dateYesterday => 'Yesterday';

  @override
  String get syncingPrefix => 'Syncing · ';

  @override
  String get newGroupTitle => 'New group';

  @override
  String get newGroupNameLabel => 'Name';

  @override
  String get newGroupNamePlaceholder => 'Porto Spring, Flat 12B…';

  @override
  String get errorEnterGroupName => 'Enter a group name.';

  @override
  String get errorGroupNameTooLong => 'Use 80 characters or fewer.';

  @override
  String get newGroupCurrencyLabel => 'Currency';

  @override
  String get newGroupSearchCurrencies => 'Search ISO 4217 currencies';

  @override
  String get newGroupCurrencyHint =>
      'One currency per group. Every expense and payment in it uses this currency, and it locks once the first expense or payment is added.';

  @override
  String newGroupNoCurrencyMatches(String query) {
    return 'No currency matches “$query”';
  }

  @override
  String get newGroupIconColour => 'Icon & colour';

  @override
  String get newGroupIconAuto => 'Auto';

  @override
  String get newGroupIconPlane => 'Plane';

  @override
  String get newGroupIconHome => 'Home';

  @override
  String get newGroupIconFood => 'Food';

  @override
  String get newGroupIconGift => 'Gift';

  @override
  String get newGroupIconMountain => 'Mountain';

  @override
  String get newGroupIconBriefcase => 'Briefcase';

  @override
  String get newGroupIconHeart => 'Heart';

  @override
  String get newGroupIconSparkles => 'Sparkles';

  @override
  String get newGroupColourSignal => 'Signal';

  @override
  String get newGroupColourAcid => 'Acid';

  @override
  String get newGroupColourPaper => 'Paper';

  @override
  String get newGroupColourRose => 'Rose';

  @override
  String get newGroupColourGraphite => 'Graphite';

  @override
  String get newGroupSimplifyTitle => 'Simplify debts';

  @override
  String get newGroupSimplifySubtitle => 'Fewest payments when settling up';

  @override
  String get newGroupCreateCta => 'Create group';

  @override
  String get newGroupCreating => 'Creating…';

  @override
  String get newGroupSaved => 'Saved';

  @override
  String syncPillSemantic(String status, String action) {
    return '$status, $action';
  }

  @override
  String get groupsMonogramFallback => 'NG';

  @override
  String groupTopbarTitle(String currency) {
    return 'Group · $currency';
  }

  @override
  String get groupTopbarLeft => 'Left · read-only';

  @override
  String get groupReadOnlyKicker => 'Read-only';

  @override
  String get groupReadOnlyBody =>
      'You left this group. Its history stays on this device.';

  @override
  String get groupLoadLoading => 'Loading group…';

  @override
  String get groupLoadErrorKicker => 'Group unavailable';

  @override
  String get groupLoadErrorBody =>
      'Couldn\'t load this group yet. Check your connection and retry.';

  @override
  String get groupMemberJustYou => '1 member · just you';

  @override
  String get groupBalanceLabel => 'Your balance';

  @override
  String get groupSimplifyOn => 'Simplify on';

  @override
  String get groupDirectIous => 'Direct IOUs';

  @override
  String groupBalanceOwed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count people owe you',
      one: '1 person owes you',
    );
    return 'Owed to you · $_temp0';
  }

  @override
  String get groupBalanceOwe => 'You owe · settle from Balances';

  @override
  String groupBalanceSquare(String currency) {
    return 'All square in $currency';
  }

  @override
  String get groupBalanceEmpty => 'Nothing to split yet';

  @override
  String get groupBalanceLeft => 'You left this group · history kept';

  @override
  String groupHeroAria(String label, String amount, String currency) {
    return '$label, $amount in $currency';
  }

  @override
  String get groupTabExpenses => 'Expenses';

  @override
  String get groupTabBalances => 'Balances';

  @override
  String get groupTabPayments => 'Payments';

  @override
  String get groupAddExpense => 'Add expense';

  @override
  String expensesSearchPlaceholder(String group) {
    return 'Search in $group';
  }

  @override
  String expensesNoMatches(String query) {
    return 'No expenses match “$query”';
  }

  @override
  String get expensesEmptyTitle => 'No expenses yet';

  @override
  String get expensesEmptyBody =>
      'Share an invite link so people can join, then add the first expense with the orange button.';

  @override
  String get expensesShareInviteLink => 'Share invite link';

  @override
  String get expensesInviteCopied => 'Link copied · valid 7 days';

  @override
  String expensePaidByMeta(String names, String category) {
    return 'Paid by $names · $category';
  }

  @override
  String get expenseEffectSquare => 'Square';

  @override
  String get expenseEffectNotInvolved => 'Not involved';

  @override
  String get expenseEffectJustYou => 'Just you';

  @override
  String expenseRowAria(
    String title,
    String meta,
    String amount,
    String effect,
  ) {
    return '$title, $meta, $amount, $effect';
  }

  @override
  String get categoryGeneral => 'General';

  @override
  String get categoryFoodDrink => 'Food & drink';

  @override
  String get categoryGroceries => 'Groceries';

  @override
  String get categoryTransport => 'Transport';

  @override
  String get categoryLodging => 'Lodging';

  @override
  String get categoryEntertainment => 'Entertainment';

  @override
  String get categoryShopping => 'Shopping';

  @override
  String get categoryUtilities => 'Utilities';

  @override
  String get categoryHealth => 'Health';

  @override
  String get categoryTravel => 'Travel';

  @override
  String get categoryFees => 'Fees';

  @override
  String get categoryOther => 'Other';

  @override
  String get inviteSheetTitle => 'Invite to group';

  @override
  String get inviteLinkLabel => 'Invite link';

  @override
  String inviteExpiryMeta(int days, int uses, int maxUses) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'Expires in $days days',
      one: 'Expires in 1 day',
    );
    return '$_temp0 · $uses of $maxUses uses';
  }

  @override
  String get inviteCopyLink => 'Copy link';

  @override
  String get inviteLinkCopied => 'Link copied';

  @override
  String get inviteShareLink => 'Share link';

  @override
  String get inviteSheetNote =>
      'Anyone signed in who opens this link can join as a member. Links are multi-use (up to 10) and expire after 7 days by default; revoke any time from Members & invites.';

  @override
  String get inviteCreating => 'Creating invite link…';

  @override
  String get inviteCreateError =>
      'Couldn\'t create an invite link. Check your connection and try again.';

  @override
  String get inviteCopyError => 'Couldn\'t copy the link. Try again.';

  @override
  String get inviteShareError => 'Couldn\'t open sharing. Try again.';

  @override
  String get inviteCreatedOnAnotherDevice => 'Created on another device';

  @override
  String get inviteOtherDeviceNote =>
      'This link was created on another device, so its URL isn\'t available here.';

  @override
  String balancesSettleUpCta(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Settle up · $count payments',
      one: 'Settle up · 1 payment',
    );
    return '$_temp0';
  }

  @override
  String get balancesRecordPayment => 'Record a payment';

  @override
  String balancesPaidMeta(String amount) {
    return 'Paid $amount';
  }

  @override
  String get balancesGetsBack => 'Gets back';

  @override
  String get balancesPays => 'Pays';

  @override
  String get balancesSquare => 'Square';

  @override
  String get balancesYouTag => 'You';

  @override
  String get balancesSpentByYou => 'Spent by you';

  @override
  String get balancesPaidOutOfPocket => 'Paid out of pocket';

  @override
  String get balancesTotalSpent => 'Total spent';

  @override
  String balancesExpenseCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count expenses',
      one: '1 expense',
    );
    return '$_temp0';
  }

  @override
  String balancesNote(String currency) {
    return 'Net per person in $currency. Positive gets money back, negative pays. Each group settles on its own.';
  }

  @override
  String balancesRowAria(
    String name,
    String paid,
    String label,
    String amount,
    String currency,
  ) {
    return '$name, $paid, $label, $amount in $currency';
  }

  @override
  String paymentsRowTitle(String from, String to) {
    return '$from paid $to';
  }

  @override
  String paymentsRecordedMeta(String date) {
    return '$date · recorded';
  }

  @override
  String get paymentsLabelPayment => 'Payment';

  @override
  String paymentsRowAria(String title, String meta, String amount) {
    return '$title, $meta, $amount';
  }

  @override
  String get paymentsEmptyTitle => 'No payments yet';

  @override
  String get paymentsEmptyBody =>
      'When someone pays back, record it from Balances → Settle up. Teilo records payments; it never moves money.';

  @override
  String get paymentsEditTitle => 'Edit payment';

  @override
  String get paymentsDeleteAction => 'Delete payment';

  @override
  String paymentsEditLede(String group) {
    return 'Edit or delete this payment for $group. Tap either person to change who paid whom.';
  }

  @override
  String get paymentsEditPending => 'Syncing · saved on this device';

  @override
  String get saveChanges => 'Save changes';

  @override
  String get recordPaymentTitle => 'Record a payment';

  @override
  String recordCustomLede(String group) {
    return 'Record a partial or custom payment for $group. Tap either person to change who paid whom.';
  }

  @override
  String recordPaymentAmountLabel(String currency) {
    return 'Amount · $currency';
  }

  @override
  String recordPaymentPreview(String amount) {
    return '$amount · exact minor units';
  }

  @override
  String get recordPaymentDateLabel => 'Date';

  @override
  String get recordNoteLabel => 'Note · optional';

  @override
  String get recordNotePlaceholder => 'Cash, bank transfer…';

  @override
  String recordPaymentFromPays(String name) {
    return '$name pays';
  }

  @override
  String get recordPaymentYouPay => 'You pay';

  @override
  String get recordPaymentErrorAmount => 'Enter an amount greater than zero';

  @override
  String get recordPaymentErrorSamePerson => 'Pick two different people';

  @override
  String get recordPaymentCta => 'Record payment';

  @override
  String recordPaymentNote(String group, String currency) {
    return 'Records a settlement in $group using $currency. Teilo records payments; it never moves money.';
  }

  @override
  String get settleRecordPaymentEllipsis => 'Record a payment…';

  @override
  String settleRecordOneCta(String amount) {
    return 'Record $amount';
  }

  @override
  String get settleRecordOneHintSimplify => 'Suggested by Simplify debts';

  @override
  String get settleRecordOneHintDirect => 'Clears this direct IOU';

  @override
  String get settleRecordOneNote =>
      'Records the payment · Teilo never moves money';

  @override
  String get settleRecordedTitle => 'Recorded';

  @override
  String settleRecordedOneLine(String from, String to, String amount) {
    return '$from → $to · $amount';
  }

  @override
  String settleRecordedSummary(int count, String group) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count payments',
      one: '1 payment',
    );
    return '$_temp0 · $group';
  }

  @override
  String get settlePlanCardTitle => 'Payment plan';

  @override
  String get settlePlanSimplified => 'Simplified';

  @override
  String get settlePlanDirect => 'Direct';

  @override
  String settlePlanNoteSimplifiedSaves(int count, int saves) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count payments',
      one: '1 payment',
    );
    return '$_temp0 · saves $saves';
  }

  @override
  String settlePlanNoteSimplifiedMinimal(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count payments',
      one: '1 payment',
    );
    return '$_temp0 · already minimal';
  }

  @override
  String settlePlanNoteDirect(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count direct IOUs',
      one: '1 direct IOU',
    );
    return '$_temp0 · paid as they stand';
  }

  @override
  String get settleAllSquareNote => 'All square · nothing left to settle';

  @override
  String get settleLede =>
      'Record payments people made outside Teilo. Tap one payment to record it alone, or record them all at once.';

  @override
  String get settleWhoStandsWhere => 'Who stands where';

  @override
  String settleRecordAllCta(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Record all $count payments',
      one: 'Record 1 payment',
    );
    return '$_temp0';
  }

  @override
  String get settleNothingToRecord => 'Nothing to record';

  @override
  String settleTopbarTitle(String group, String currency) {
    return '$group · $currency';
  }

  @override
  String settleLaneAria(String from, String to, String amount) {
    return '$from pays $to $amount';
  }

  @override
  String get settleYouGetBack => 'You get back';

  @override
  String get settleYouPay => 'You pay';

  @override
  String settleNameGetsBack(String name) {
    return '$name gets back';
  }

  @override
  String settleNamePays(String name) {
    return '$name pays';
  }

  @override
  String settleFromLine(String name) {
    return 'from $name';
  }

  @override
  String settleToLine(String name) {
    return 'to $name';
  }

  @override
  String settleStandAria(String head, String amount) {
    return '$head, $amount';
  }

  @override
  String get recordPaymentAmountPlaceholder => '0.00';

  @override
  String recordPaymentDateAria(String label, String value) {
    return '$label $value';
  }

  @override
  String get expenseNewTitle => 'New expense';

  @override
  String get expenseEditTitle => 'Edit expense';

  @override
  String get expenseEditAction => 'Edit';

  @override
  String get expenseAmountLabel => 'Amount';

  @override
  String expenseAmountChipCents(String currency) {
    return '$currency · exact cents';
  }

  @override
  String expenseAmountChipWhole(String currency) {
    return '$currency · whole yen';
  }

  @override
  String expenseAmountAria(String amount) {
    return 'Amount, $amount';
  }

  @override
  String get expenseTitleLabel => 'For';

  @override
  String get expenseTitlePlaceholder => 'What was it for?';

  @override
  String get expenseTitleErrorRequired => 'Enter what this was for.';

  @override
  String get expenseTitleErrorTooLong => 'Use 200 characters or fewer.';

  @override
  String get expensePaidByLabel => 'Paid by';

  @override
  String get expenseMultiplePayers => 'Multiple payers';

  @override
  String get expenseMultiplePayersSubtitle => 'Paid by more than one person';

  @override
  String get expenseCategoryLabel => 'Category';

  @override
  String get expenseDateLabel => 'Date';

  @override
  String get expenseSplitHeader => 'Split';

  @override
  String expenseSplitPersonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count people',
      one: '1 person',
    );
    return '$_temp0';
  }

  @override
  String get expenseSplitEqual => 'Equally';

  @override
  String get expenseSplitPercent => 'Percent';

  @override
  String get expenseSplitShares => 'Shares';

  @override
  String get expenseSplitExact => 'Exact';

  @override
  String get expenseSplitErrorAmount => 'Enter an amount';

  @override
  String get expenseSplitErrorAmountTooLarge => 'Amount is too large';

  @override
  String get expenseSplitErrorNoParticipants => 'Pick at least one person';

  @override
  String expenseSplitErrorPercentLeft(String value) {
    return '$value left to assign';
  }

  @override
  String expenseSplitErrorPercentOver(String value) {
    return '$value over 100%';
  }

  @override
  String get expenseSplitErrorSharesZero => 'Give someone at least one share';

  @override
  String expenseSplitErrorExactLeft(String amount) {
    return '$amount left to assign';
  }

  @override
  String expenseSplitErrorExactOver(String amount) {
    return '$amount over the total';
  }

  @override
  String expenseSplitErrorPayerLeft(String amount) {
    return '$amount left to assign to payers';
  }

  @override
  String expenseSplitErrorPayerOver(String amount) {
    return '$amount over the total in payers';
  }

  @override
  String get expenseSplitErrorInvalid => 'Check the split values';

  @override
  String expenseSplitOkSingleCents(String amount) {
    return 'Adds up to $amount · exact to the cent';
  }

  @override
  String expenseSplitOkSingleWhole(String amount) {
    return 'Adds up to $amount · exact to the yen';
  }

  @override
  String expenseSplitOkMulti(String amount, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count payers',
      one: '1 payer',
    );
    return 'Adds up to $amount · $_temp0';
  }

  @override
  String get expenseSaveExpense => 'Save expense';

  @override
  String get expenseSaving => 'Saving…';

  @override
  String get expenseSaved => 'Saved';

  @override
  String get expenseFooterNote =>
      'Saved on this device instantly · syncs in the background';

  @override
  String expensePayerDecAria(String name) {
    return 'Less from $name';
  }

  @override
  String expensePayerIncAria(String name) {
    return 'More from $name';
  }

  @override
  String expenseParticipantDecAria(String name) {
    return 'Less for $name';
  }

  @override
  String expenseParticipantIncAria(String name) {
    return 'More for $name';
  }

  @override
  String expenseDetailTopbarTitle(String group) {
    return 'Expense · $group';
  }

  @override
  String expenseDetailPaidBy(String names) {
    return 'Paid by $names';
  }

  @override
  String get expenseDetailSavedSyncing => 'Saved · syncing';

  @override
  String get expenseDetailTotal => 'Total';

  @override
  String get expenseSplitTitleEqual => 'Split equally';

  @override
  String get expenseSplitTitlePercent => 'Split by percent';

  @override
  String get expenseSplitTitleShares => 'Split by shares';

  @override
  String get expenseSplitTitleExact => 'Exact amounts';

  @override
  String expenseSplitParticipants(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count participants',
      one: '1 participant',
    );
    return '$_temp0';
  }

  @override
  String expenseSplitPaidExtra(String amount) {
    return 'paid $amount';
  }

  @override
  String expenseSplitPercentExtra(String value) {
    return '· $value%';
  }

  @override
  String expenseSplitSharesExtra(int count) {
    return '· $count×';
  }

  @override
  String get expenseSplitEqualExtra => '· 1×';

  @override
  String get expenseDetailNoteTitle => 'Note';

  @override
  String get expenseCommentsTitle => 'Comments';

  @override
  String get expenseCommentPlaceholder => 'Add a comment…';

  @override
  String get expenseCommentInputLabel => 'Add a comment';

  @override
  String get expenseCommentEditInputLabel => 'Edit comment';

  @override
  String get expenseCommentPost => 'Post';

  @override
  String get expenseCommentEdit => 'Edit';

  @override
  String get expenseCommentDelete => 'Delete';

  @override
  String get expenseCommentSave => 'Save';

  @override
  String get expenseCommentReadOnlyNote =>
      'Comments are read-only after leaving the group.';

  @override
  String get expenseHistoryTitle => 'History';

  @override
  String expenseHistoryAddedBy(String name) {
    return '$name added this expense';
  }

  @override
  String expenseHistoryAddedBySyncing(String name) {
    return '$name added this expense · edit syncing';
  }

  @override
  String expenseHistoryEditedBy(String name) {
    return '$name edited this expense';
  }

  @override
  String expenseHistoryDeletedBy(String name) {
    return '$name deleted this expense';
  }

  @override
  String expenseHistoryCommentedBy(String name, String body) {
    return '$name commented: “$body”';
  }

  @override
  String expenseHistoryChangedBy(String name) {
    return '$name changed this expense';
  }

  @override
  String get expenseHistoryDeleteAction => 'Delete expense';

  @override
  String get expenseDeletedNotice => 'Expense deleted.';

  @override
  String get expenseNotFound => 'Expense not found in this group';

  @override
  String get activityLoadingOlder => 'Loading older activity…';

  @override
  String get activityLoadOlderError => 'Couldn\'t load older activity.';

  @override
  String get groupStatsHeading => 'Stats';

  @override
  String get groupStatsKicker => 'Group spending';

  @override
  String groupStatsCurrencyOnly(String currency) {
    return '$currency only';
  }

  @override
  String get groupStatsTotalSpent => 'Total spent';

  @override
  String groupStatsShareLabel(String amount) {
    return 'your share · $amount';
  }

  @override
  String groupStatsPercent(int value) {
    return '$value%';
  }

  @override
  String get groupStatsByCategory => 'By category';

  @override
  String groupStatsCategoryCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count categories',
      one: '1 category',
    );
    return '$_temp0';
  }

  @override
  String get groupStatsPaidBy => 'Paid by';

  @override
  String get groupStatsOutOfPocket => 'Out of pocket';

  @override
  String groupStatsCurrencyNote(String currency) {
    return 'Every figure is in $currency, this group’s only currency. Teilo never converts between currencies.';
  }

  @override
  String get groupStatsEmpty =>
      'No spending yet — add the first expense to see stats.';

  @override
  String groupStatsTotalAria(String amount, String currency) {
    return 'Total spent, $amount in $currency';
  }

  @override
  String groupStatsShareAria(String percent, String amount, String currency) {
    return '$percent your share, $amount in $currency';
  }

  @override
  String groupStatsCategoryRowAria(
    String category,
    String amount,
    String currency,
    String percent,
  ) {
    return '$category, $amount in $currency, $percent';
  }

  @override
  String groupStatsPaidRowAria(
    String name,
    String amount,
    String currency,
    String percent,
  ) {
    return '$name, paid $amount in $currency, $percent';
  }

  @override
  String settingsTopbarTitle(String group, String currency) {
    return '$group · $currency';
  }

  @override
  String get settingsOwnerYou => 'You are the owner';

  @override
  String settingsOwnerName(String name) {
    return '$name is the owner';
  }

  @override
  String get settingsNamePlaceholder => 'Group name';

  @override
  String get settingsIconLabel => 'Icon';

  @override
  String get settingsIconHint => 'Curated set or monogram';

  @override
  String get settingsIconMonogram => 'Monogram';

  @override
  String get settingsColourLabel => 'Colour';

  @override
  String settingsCurrencyTitle(String code) {
    return 'Currency · $code';
  }

  @override
  String get settingsCurrencyLockedSub => 'Locked · expenses exist';

  @override
  String get settingsCurrencyChange => 'Change';

  @override
  String get settingsCurrencyLockedAria => 'Currency locked';

  @override
  String get settingsCurrencySheetTitle => 'Change currency';

  @override
  String get settingsCurrencyNote =>
      'Currency can only change while the group has no expenses or payments at all, soft-deleted ones included.';

  @override
  String get settingsMuteTitle => 'Mute notifications';

  @override
  String get settingsMuteSubtitle => 'Silence push for this group only';

  @override
  String settingsMembersMeta(int members, int links) {
    String _temp0 = intl.Intl.pluralLogic(
      members,
      locale: localeName,
      other: '$members members',
      one: '1 member',
    );
    String _temp1 = intl.Intl.pluralLogic(
      links,
      locale: localeName,
      other: '$links active links',
      one: '1 active link',
    );
    return '$_temp0 · $_temp1';
  }

  @override
  String get settingsDangerZone => 'Danger zone';

  @override
  String get settingsCareful => 'Careful';

  @override
  String get settingsLeaveTitle => 'Leave group';

  @override
  String get settingsLeaveEnabledHint =>
      'History stays readable under Left groups.';

  @override
  String get settingsLeaveBalanceHint =>
      'Settle your balance in this group first.';

  @override
  String get settingsLeaveOnlyMemberHint =>
      'Delete the group instead — you are the only member.';

  @override
  String get settingsDeleteTitle => 'Delete group';

  @override
  String get settingsDeleteEnabledHint => 'Permanently deletes the group.';

  @override
  String get settingsDeleteNotEmptyHint =>
      'Only available before the first expense or payment.';

  @override
  String settingsDeleteOwnerHint(String name) {
    return '$name is the owner.';
  }

  @override
  String get settingsErrorCurrencyLocked =>
      'Currency can\'t change because expenses or payments exist.';

  @override
  String get settingsErrorGroupNotEmpty =>
      'This group still has expenses or payments. It can\'t be deleted.';

  @override
  String get membersAddKey => 'Add';

  @override
  String get membersSectionTitle => 'Members';

  @override
  String membersSectionMeta(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count members · roles',
      one: '1 member · roles',
    );
    return '$_temp0';
  }

  @override
  String get membersRoleOwner => 'Owner';

  @override
  String get membersRoleMember => 'Member';

  @override
  String get membersRemoveKey => 'Remove';

  @override
  String get membersNote =>
      'Any active member can edit any expense. Only the owner can remove a zero-balance member; a member may leave only when their pairwise balance with everyone is zero.';

  @override
  String get membersInviteLinksTitle => 'Invite links';

  @override
  String get membersRevocable => 'Revocable';

  @override
  String get membersNoInvitesTitle => 'No active invite links';

  @override
  String get membersNoInvitesBody =>
      'Create a link and share it. Anyone signed in who opens it can join this group until it expires or is revoked.';

  @override
  String get membersCreateInviteLink => 'Create invite link';

  @override
  String get membersCreateAnotherInvite => 'Create another invite link';

  @override
  String get membersRevokeKey => 'Revoke';

  @override
  String get membersInviteNote =>
      'Invite links are multi-use (up to 10) and expire after 7 days by default. Tokens are stored only as a hash on the server.';

  @override
  String get membersInviteRevokedNotice => 'Invite link revoked.';

  @override
  String get inviteRevokeError =>
      'Couldn\'t revoke the invite link. Check your connection and try again.';

  @override
  String membersMemberAddedNotice(String name) {
    return '$name added to the group.';
  }

  @override
  String membersMemberRemovedNotice(String name) {
    return '$name removed from the group.';
  }

  @override
  String get membersErrorMemberLimit =>
      'This group has reached its member limit.';

  @override
  String get membersErrorBalanceNotZero =>
      'Settle this balance in this group first.';

  @override
  String addMemberTitle(String group) {
    return 'Add to $group';
  }

  @override
  String get addMemberLede =>
      'Pick someone you already share a group with. No directory search, no email lookup.';

  @override
  String get addMemberEmptyTitle => 'Nobody new to add';

  @override
  String addMemberEmptyBody(String group) {
    return 'Everyone you share a group with is already in $group. Invite someone with a link instead.';
  }

  @override
  String get addMemberSharesGroupWithYou => 'Shares a group with you';

  @override
  String addMemberCandidateAria(String name) {
    return 'Add $name';
  }

  @override
  String get addMemberNote =>
      'Adding a known person makes them an active member immediately. They can see the group and its history.';

  @override
  String groupLeftNotice(String group) {
    return 'You left $group.';
  }

  @override
  String groupDeletedNotice(String group) {
    return 'Deleted $group.';
  }

  @override
  String settingsRowAria(String title, String subtitle) {
    return '$title, $subtitle';
  }

  @override
  String membersRemoveAria(String name) {
    return 'Remove $name';
  }

  @override
  String membersRevokeAria(String meta) {
    return 'Revoke invite link, $meta';
  }

  @override
  String membersPaidAria(String name, String amount, String currency) {
    return '$name, paid $amount in $currency';
  }

  @override
  String get friendsKicker => 'People you share groups with';

  @override
  String get friendsSearchPlaceholder => 'Search friends';

  @override
  String friendsSectionHeader(String count) {
    return 'Your friends · $count';
  }

  @override
  String get friendsPerCurrency => 'Per currency';

  @override
  String get friendsSettled => 'Settled';

  @override
  String friendsNoMatches(String query) {
    return 'Nobody matches “$query”';
  }

  @override
  String get friendsEmptyTitle => 'No friends yet';

  @override
  String get friendsEmptyBody =>
      'Friends are everyone you share an active group with. Create a group and invite someone to get started.';

  @override
  String get friendsNote =>
      'One chip per currency: positive means they owe you. Tap a person for their shared groups. To settle up, open the group the balance belongs to.';

  @override
  String friendsRowAria(String name, String balances) {
    return '$name, $balances';
  }

  @override
  String friendsRowAriaSettled(String name) {
    return '$name, settled';
  }

  @override
  String friendsBalanceOwesYouAria(String amount, String currency) {
    return 'owes you $amount in $currency';
  }

  @override
  String friendsBalanceYouOweAria(String amount, String currency) {
    return 'you owe $amount in $currency';
  }

  @override
  String friendDetailSharedGroupCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count shared groups',
      one: '1 shared group',
    );
    return '$_temp0';
  }

  @override
  String get friendDetailPairwiseBalances => 'Pairwise balances';

  @override
  String get friendDetailOwesYou => 'Owes you';

  @override
  String get friendDetailYouOwe => 'You owe';

  @override
  String get friendDetailEmptyTitle => 'No open balance';

  @override
  String friendDetailEmptyBody(String name) {
    return 'You are all square with $name across every shared currency.';
  }

  @override
  String get friendDetailNote =>
      'One row per currency. Nothing is combined across currencies. To add an expense or settle up, open one of the shared groups.';

  @override
  String get friendDetailSharedGroups => 'Shared groups';

  @override
  String friendsBalanceRowAria(
    String code,
    String name,
    String status,
    String amount,
  ) {
    return '$code, $name, $status, $amount';
  }

  @override
  String get activityAllGroups => 'All groups';

  @override
  String get activityFilterAll => 'All';

  @override
  String get activityFilterLabel => 'Filter activity by group';

  @override
  String get activityEmptyTitle => 'No activity yet';

  @override
  String get activityEmptyBody =>
      'Expenses, payments, comments and group changes appear here as they happen, across all your groups.';

  @override
  String get activityNoEventsInGroup => 'Nothing in this group yet';

  @override
  String activityExpenseAdded(String name, String description) {
    return '$name added $description';
  }

  @override
  String activityExpenseUpdated(String name, String description) {
    return '$name updated $description';
  }

  @override
  String activityExpenseDeleted(String name, String description) {
    return '$name deleted $description';
  }

  @override
  String activitySettlementRecorded(String from, String to) {
    return '$from paid $to';
  }

  @override
  String activityMetaPayment(String group) {
    return '$group · payment';
  }

  @override
  String activityCommentAdded(String name, String description) {
    return '$name commented on $description';
  }

  @override
  String activityCommentMeta(String group, String body) {
    return '$group · “$body”';
  }

  @override
  String get activityUnknownExpense => 'an expense';

  @override
  String activityMemberJoined(String name, String group) {
    return '$name joined $group';
  }

  @override
  String activityMemberLeft(String name, String group) {
    return '$name left $group';
  }

  @override
  String activitySettingsSimplifyOn(String name) {
    return '$name turned on Simplify debts';
  }

  @override
  String activitySettingsSimplifyOff(String name) {
    return '$name turned off Simplify debts';
  }

  @override
  String activitySettingsCurrency(String name, String currency) {
    return '$name changed the currency to $currency';
  }

  @override
  String get accountKicker => 'Settings';

  @override
  String get accountRowProfileSub => 'Name, avatar colour';

  @override
  String accountNotificationsSummary(int types, int groups) {
    String _temp0 = intl.Intl.pluralLogic(
      groups,
      locale: localeName,
      other: '$groups muted groups',
      one: '1 muted group',
    );
    return '$types of 6 types on · $_temp0';
  }

  @override
  String get accountSyncStatus => 'Sync status';

  @override
  String get accountSyncUpToDate => 'Up to date · last synced just now';

  @override
  String get accountSyncSyncing => 'Syncing now…';

  @override
  String accountSyncPending(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count changes waiting to sync',
      one: '1 change waiting to sync',
    );
    return '$_temp0';
  }

  @override
  String get accountSyncOffline => 'Offline · saved on this device';

  @override
  String get accountSyncRetrying => 'Retrying · connection issue';

  @override
  String get accountRowServer => 'Server';

  @override
  String accountServerSub(String host) {
    return '$host · change to self-host';
  }

  @override
  String get accountRowAboutSub => 'Version, licences, source';

  @override
  String get accountSignOut => 'Sign out';

  @override
  String get accountSignOutSub => 'Unsynced changes are checked first';

  @override
  String get accountDelete => 'Delete account';

  @override
  String get accountDeleteSub => 'Anonymises you · group history stays correct';

  @override
  String get accountFooterVersion => 'Teilo 0.1 · MIT';

  @override
  String get accountDeleteError =>
      'Couldn\'t delete your account. Check your connection and try again.';

  @override
  String get accountDeleteServerError =>
      'Couldn\'t delete your account. Try again in a moment.';

  @override
  String get accountDeletedNotice =>
      'Your account was deleted. Group history stays correct for others.';

  @override
  String get profileKicker => 'How you appear to groups';

  @override
  String get profileAvatarColour => 'Avatar colour';

  @override
  String get profileAvatarColourHint => 'Deterministic if untouched';

  @override
  String get profileEmailLabel => 'Email · read-only';

  @override
  String get profileEmailNote =>
      'Email is managed by your sign-in provider. Changing it happens in Supabase Auth, not in Teilo.';

  @override
  String get profileSave => 'Save profile';

  @override
  String get profileSaving => 'Saving…';

  @override
  String get profileSavedNotice => 'Profile saved.';

  @override
  String get notificationsKicker => 'Push & alerts';

  @override
  String get notificationsSectionTypes => 'Push types';

  @override
  String get notificationsAllOn => 'All on by default';

  @override
  String get notificationsExpenseAdded => 'Expenses added';

  @override
  String get notificationsExpenseAddedSub => 'Someone adds an expense';

  @override
  String get notificationsExpenseUpdated => 'Expenses updated';

  @override
  String get notificationsExpenseUpdatedSub => 'Someone edits an expense';

  @override
  String get notificationsExpenseDeleted => 'Expenses deleted';

  @override
  String get notificationsExpenseDeletedSub => 'Someone deletes an expense';

  @override
  String get notificationsSettlementRecorded => 'Payments recorded';

  @override
  String get notificationsSettlementRecordedSub =>
      'Someone records a settlement';

  @override
  String get notificationsCommentAdded => 'Comments';

  @override
  String get notificationsCommentAddedSub => 'Someone comments on an expense';

  @override
  String get notificationsMemberJoined => 'Members joining';

  @override
  String get notificationsMemberJoinedSub => 'Someone joins a group';

  @override
  String get notificationsPushNote =>
      'Push is optional. If this server has no push configured, Teilo still syncs when you open it.';

  @override
  String get notificationsMutedGroups => 'Muted groups';

  @override
  String notificationsMutedCount(int count) {
    return '$count muted';
  }

  @override
  String get notificationsMuteGroupSub => 'Mute this group’s notifications';

  @override
  String get notificationsMuteNote =>
      'Muting a group silences push for it without changing your per-type preferences. Activity is still recorded.';

  @override
  String get notificationsNoGroups => 'No groups to mute yet';

  @override
  String get notificationsPermissionDenied =>
      'Notifications are turned off in system settings. Open settings to allow push alerts.';

  @override
  String get notificationsOpenSettings => 'Open settings';

  @override
  String get leftGroupsKicker => 'Read-only history';

  @override
  String get leftGroupsLede =>
      'You left these groups. They no longer appear on Groups, Friends or Activity; the history already on this device stays readable.';

  @override
  String get leftGroupsEmptyTitle => 'No left groups';

  @override
  String get leftGroupsEmptyBody =>
      'When you leave a group it appears here, read-only.';

  @override
  String get leftGroupsReadOnly => 'Read-only';

  @override
  String get leftGroupsLeft => 'Left';

  @override
  String get leftGroupsNote =>
      'A left group is read-only: no new expenses, payments, comments or invites. The server sends no further changes for it.';

  @override
  String leftGroupsRowAria(String name, String last, String meta) {
    return '$name, $last, $meta, read-only';
  }

  @override
  String get aboutHeading => 'About Teilo';

  @override
  String get aboutKicker => 'Open source · MIT';

  @override
  String aboutDevBuildHost(String host) {
    return 'dev build · $host';
  }

  @override
  String aboutHost(String host) {
    return '$host';
  }

  @override
  String get aboutLicenceTitle => 'Licence';

  @override
  String get aboutLicenceSub =>
      'MIT · source and issue tracker in the repository';

  @override
  String get aboutThirdPartyTitle => 'Third-party notices';

  @override
  String get aboutThirdPartySub =>
      'Flutter · Archivo · Inter Tight · JetBrains Mono · Lucide icons · packages';

  @override
  String get aboutFontsTitle => 'Fonts';

  @override
  String get aboutFontsSub =>
      'Archivo & Inter Tight & JetBrains Mono · SIL Open Font License 1.1';

  @override
  String get aboutPrivacyTitle => 'Privacy';

  @override
  String get aboutPrivacySub => 'No telemetry, no analytics, no ads';

  @override
  String get aboutNote =>
      'Teilo is an open-source expense splitter. One currency per group, integer minor units, local-first sync. Your data stays on this device until it syncs to your server.';

  @override
  String get syncStatusTitle => 'Sync status';

  @override
  String get syncSheetStatusLabel => 'Status';

  @override
  String get syncSheetIdleBody => 'Everything is up to date.';

  @override
  String get syncSheetSyncingBody =>
      'Pushing and draining the outbox, then pulling changes…';

  @override
  String get syncSheetRetryingBody =>
      'Could not reach the server. Retrying automatically.';

  @override
  String get syncSheetLastSynced => 'Last synced';

  @override
  String get syncSheetPending => 'Pending';

  @override
  String syncSheetPendingSummary(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count changes waiting',
      one: '1 change waiting',
    );
    return '$_temp0';
  }

  @override
  String get syncSheetWaitingToSync => 'Waiting to sync';

  @override
  String get syncSheetOutbox => 'Outbox';

  @override
  String get syncNow => 'Sync now';

  @override
  String get syncSheetNote =>
      'Sync runs in the background when connected; with SSE connected no polling runs. Manual sync is always safe to retry — every mutation carries an idempotency key.';

  @override
  String get syncSheetNeverSynced => 'Not synced yet';

  @override
  String get syncRelativeJustNow => 'just now';

  @override
  String syncRelativeMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count min ago',
      one: '1 min ago',
    );
    return '$_temp0';
  }

  @override
  String syncRelativeHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count hours ago',
      one: '1 hour ago',
    );
    return '$_temp0';
  }

  @override
  String syncOutboxSettlementItem(String from, String to) {
    return '$from → $to';
  }

  @override
  String get syncFailedNotice =>
      'Couldn\'t sync. Your changes are safe on this device.';

  @override
  String get signOutFailedNotice =>
      'Couldn\'t sign out. Your session and data are still on this device.';

  @override
  String get accountSigningOut => 'Signing out…';

  @override
  String get signoutKickerPending => 'Unsynced changes';

  @override
  String get signoutKickerClean => 'Account';

  @override
  String signoutPendingTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count unsynced changes',
      one: '1 unsynced change',
    );
    return '$_temp0';
  }

  @override
  String get signoutPendingBody =>
      'These changes have not reached the server yet. Sync now, or sign out and discard them from this device.';

  @override
  String signoutSyncNow(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count changes · Sync now',
      one: '1 change · Sync now',
    );
    return '$_temp0';
  }

  @override
  String signoutDiscard(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Sign out and discard $count changes',
      one: 'Sign out and discard 1 change',
    );
    return '$_temp0';
  }

  @override
  String get signoutCleanTitle => 'Sign out?';

  @override
  String get signoutCleanBody =>
      'Your changes are synced. Signing out clears this device’s local database.';

  @override
  String get bannerTimeNow => 'now';

  @override
  String noticeConflict(String item, String actor) {
    return '$item was changed by $actor; your edit was not applied.';
  }

  @override
  String get noticeFallbackItem => 'This item';

  @override
  String get noticeLeftGroup => 'You left this group.';

  @override
  String get noticeLeftGroupRejected =>
      'You left this group; your edit was not applied.';

  @override
  String get noticeRefreshedFromServer =>
      'This device was refreshed from the server to stay in sync.';

  @override
  String get signedOutDiscardedNotice =>
      'Signed out. Unsynced changes were discarded.';

  @override
  String get noticeNotificationTargetUnavailable =>
      'This item is no longer available.';

  @override
  String get pushBannerFallbackExpense => 'an expense';

  @override
  String pushBannerExpenseAdded(String description) {
    return 'Added $description';
  }

  @override
  String pushBannerExpenseUpdated(String description) {
    return 'Updated $description';
  }

  @override
  String pushBannerExpenseDeleted(String description) {
    return 'Deleted $description';
  }

  @override
  String get pushBannerSettlementRecorded => 'Recorded a payment';

  @override
  String pushBannerCommentAdded(String description) {
    return 'Commented on $description';
  }

  @override
  String get pushBannerMemberJoined => 'Joined the group';
}
