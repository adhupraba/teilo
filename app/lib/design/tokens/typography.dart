import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/tokens/teilo_colors.dart';

/// Kern Glass typography tokens: bundled family names, the type ramp and the
/// tabular-figures helper.
abstract final class TeiloTypography {
  /// Bundled display family (Archivo, SIL OFL 1.1).
  static const String fontFamilyDisplay = 'Archivo';

  /// Bundled UI family (Inter Tight, SIL OFL 1.1).
  static const String fontFamilyUi = 'Inter Tight';

  /// Bundled mono/figures family (JetBrains Mono, SIL OFL 1.1).
  static const String fontFamilyMono = 'JetBrains Mono';

  /// Tabular figures feature list used by every money figure.
  static const List<FontFeature> tabularFigures = <FontFeature>[
    FontFeature.tabularFigures(),
  ];

  /// Returns [style] with tabular figures applied.
  static TextStyle withTabularFigures(TextStyle style) {
    return style.copyWith(fontFeatures: tabularFigures);
  }

  /// Welcome wordmark (`display.authLogo`): Archivo 110 % / 900.
  static const TextStyle authLogo = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontSize: 66,
    height: 0.9,
    fontWeight: FontWeight.w900,
    letterSpacing: -0.055 * 66,
    color: TeiloColors.paper,
    fontVariations: <FontVariation>[FontVariation('wdth', 110)],
  );

  /// Boot wordmark (`display.bootWordmark`): Archivo 125 % / 900, 94 px.
  static const TextStyle bootWordmark = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontSize: 94,
    height: 0.9,
    fontWeight: FontWeight.w900,
    letterSpacing: -0.065 * 94,
    color: TeiloColors.paper,
    fontVariations: <FontVariation>[FontVariation('wdth', 125)],
  );

  /// Confirm sheet title (`title.confirm`): Archivo 90 % / 800, 24 px.
  static const TextStyle confirmTitle = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontSize: 24,
    height: 1,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.02 * 24,
    color: TeiloColors.paper,
    fontVariations: <FontVariation>[FontVariation('wdth', 90)],
  );

  /// Balance and insights hero (`display.heroAmount`).
  static const TextStyle heroAmount = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontSize: 64,
    height: 0.92,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.04 * 64,
    color: TeiloColors.paper,
    fontFeatures: tabularFigures,
    fontVariations: <FontVariation>[FontVariation('wdth', 110)],
  );

  /// Add expense amount (`display.amountBig`).
  static const TextStyle amountBig = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontSize: 58,
    height: 1.05,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.05 * 58,
    color: TeiloColors.ink,
    fontFeatures: tabularFigures,
    fontVariations: <FontVariation>[FontVariation('wdth', 106)],
  );

  /// Group "Your balance" figure (`display.amount`).
  static const TextStyle amount = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontSize: 48,
    height: 0.95,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.04 * 48,
    color: TeiloColors.paper,
    fontFeatures: tabularFigures,
    fontVariations: <FontVariation>[FontVariation('wdth', 108)],
  );

  /// Group stats total hero (`display.statsAmount`): Archivo 110% / 800, 56 px.
  static const TextStyle statsAmount = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontSize: 56,
    height: 0.95,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.045 * 56,
    color: TeiloColors.ink,
    fontFeatures: tabularFigures,
    fontVariations: <FontVariation>[FontVariation('wdth', 110)],
  );

  /// Pushed screen titles (`display.title`).
  static const TextStyle title = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontSize: 42,
    height: 0.93,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.035 * 42,
    color: TeiloColors.paper,
    fontVariations: <FontVariation>[FontVariation('wdth', 86)],
  );

  /// Group name header (`display.groupTitle`).
  static const TextStyle groupTitle = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontSize: 34,
    height: 0.95,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.03 * 34,
    color: TeiloColors.paper,
    fontVariations: <FontVariation>[FontVariation('wdth', 84)],
  );

  /// Tab root title (`display.greet`).
  static const TextStyle greet = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontSize: 31,
    height: 1,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.03 * 31,
    color: TeiloColors.paper,
    fontVariations: <FontVariation>[FontVariation('wdth', 86)],
  );

  /// Welcome bento card and section hero (`display.sectionHero`).
  static const TextStyle sectionHero = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontSize: 28,
    height: 0.98,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.03 * 28,
    color: TeiloColors.paper,
    fontVariations: <FontVariation>[FontVariation('wdth', 90)],
  );

  /// Stat tiles and card amounts (`display.bigNumber`).
  static const TextStyle bigNumber = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontSize: 25,
    height: 1.02,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.03 * 25,
    color: TeiloColors.paper,
    fontFeatures: tabularFigures,
    fontVariations: <FontVariation>[FontVariation('wdth', 100)],
  );

  /// List and lane amounts (`display.rowAmount`).
  static const TextStyle rowAmount = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontSize: 16,
    height: 1,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.02 * 16,
    color: TeiloColors.paper,
    fontFeatures: tabularFigures,
    fontVariations: <FontVariation>[FontVariation('wdth', 96)],
  );

  /// Group list names (`display.rowTitle`).
  static const TextStyle rowTitle = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontSize: 15.5,
    height: 1,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.02 * 15.5,
    color: TeiloColors.paper,
    fontVariations: <FontVariation>[FontVariation('wdth', 96)],
  );

  /// Sheet titles (`title.sheet`).
  static const TextStyle titleSheet = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontSize: 19,
    height: 1,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.02 * 19,
    color: TeiloColors.paper,
    fontVariations: <FontVariation>[FontVariation('wdth', 90)],
  );

  /// Expense detail title (`title.expense`) on paper.
  static const TextStyle titleExpense = TextStyle(
    fontFamily: fontFamilyUi,
    fontSize: 22,
    height: 1.12,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.03 * 22,
    color: TeiloColors.ink,
  );

  /// Expense detail hero amount (`display.expenseDetailAmount`).
  static const TextStyle expenseDetailAmount = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontSize: 62,
    height: 0.9,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.05 * 62,
    color: TeiloColors.ink,
    fontFeatures: tabularFigures,
    fontVariations: <FontVariation>[FontVariation('wdth', 106)],
  );

  /// Comment author name in an Expense detail bubble.
  static const TextStyle expenseCommentName = TextStyle(
    fontFamily: fontFamilyUi,
    fontSize: 12,
    height: 1.2,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.01 * 12,
    color: TeiloColors.paper,
  );

  /// Comment body text in an Expense detail bubble.
  static const TextStyle expenseCommentBody = TextStyle(
    fontFamily: fontFamilyUi,
    fontSize: 13,
    height: 1.45,
    fontWeight: FontWeight.w400,
    letterSpacing: -0.01 * 13,
    color: TeiloColors.paper,
  );

  /// Expense detail note body copy.
  static const TextStyle expenseNoteBody = TextStyle(
    fontFamily: fontFamilyUi,
    fontSize: 14,
    height: 1.5,
    fontWeight: FontWeight.w400,
    letterSpacing: -0.01 * 14,
    color: TeiloColors.paper,
  );

  /// Primary body copy (`body`).
  static const TextStyle body = TextStyle(
    fontFamily: fontFamilyUi,
    fontSize: 14.5,
    height: 1.5,
    fontWeight: FontWeight.w400,
    letterSpacing: -0.01 * 14.5,
    color: TeiloColors.paper,
  );

  /// Screen intros and ledes (`body.lede`).
  static const TextStyle bodyLede = TextStyle(
    fontFamily: fontFamilyUi,
    fontSize: 14,
    height: 1.5,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
    color: TeiloColors.muted,
  );

  /// Compact body copy (`body` small).
  static const TextStyle bodySmall = TextStyle(
    fontFamily: fontFamilyUi,
    fontSize: 13,
    height: 1.45,
    fontWeight: FontWeight.w400,
    letterSpacing: -0.01 * 13,
    color: TeiloColors.paper,
  );

  /// List row primary text and people names (`body.tileTitle`).
  static const TextStyle bodyTileTitle = TextStyle(
    fontFamily: fontFamilyUi,
    fontSize: 13.5,
    height: 1.2,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.01 * 13.5,
    color: TeiloColors.paper,
  );

  /// Group list name (`body.groupName`).
  static const TextStyle bodyGroupName = TextStyle(
    fontFamily: fontFamilyUi,
    fontSize: 15,
    height: 1.2,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.02 * 15,
    color: TeiloColors.paper,
  );

  /// Kickers, metadata, field labels and keys (`label.mono`).
  static const TextStyle labelMono = TextStyle(
    fontFamily: fontFamilyMono,
    fontSize: 10,
    height: 1.3,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.08 * 10,
    color: TeiloColors.muted,
  );

  /// Wrapping invite URL in the Members & invites list: mono 10.5 px.
  static const TextStyle inviteUrl = TextStyle(
    fontFamily: fontFamilyMono,
    fontSize: 10.5,
    height: 1.35,
    fontWeight: FontWeight.w500,
    letterSpacing: 0.02 * 10.5,
    color: TeiloColors.paper,
  );

  /// Sub-row metadata, tags and small chips (`label.monoSmall`).
  static const TextStyle labelMonoSmall = TextStyle(
    fontFamily: fontFamilyMono,
    fontSize: 8.5,
    height: 1.2,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.08 * 8.5,
    color: TeiloColors.faint,
  );

  /// Group stats your-share badge (`label.shareBadge`): mono 9 px / 800.
  static const TextStyle shareBadge = TextStyle(
    fontFamily: fontFamilyMono,
    fontSize: 9,
    height: 1,
    fontWeight: FontWeight.w800,
    letterSpacing: 0.6,
    color: TeiloColors.paper,
    fontFeatures: tabularFigures,
  );

  /// Primary CTA and tall key labels (`label.cta`).
  static const TextStyle labelCta = TextStyle(
    fontFamily: fontFamilyMono,
    fontSize: 11.5,
    height: 1,
    fontWeight: FontWeight.w800,
    letterSpacing: 0.10 * 11.5,
    color: TeiloColors.ink,
  );

  /// Friend balance chips (`label.amountChip`).
  static const TextStyle labelAmountChip = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontSize: 13,
    height: 1,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.01 * 13,
    color: TeiloColors.paper,
    fontFeatures: tabularFigures,
    fontVariations: <FontVariation>[FontVariation('wdth', 96)],
  );

  /// Labels on paper tiles (`ink.onPaper`).
  static const TextStyle inkOnPaper = TextStyle(
    fontFamily: fontFamilyMono,
    fontSize: 10,
    height: 1.3,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.07 * 10,
    color: TeiloColors.ink72,
  );

  /// Key button label (`label.mono` at 10 px, weight 700).
  static const TextStyle keyLabel = TextStyle(
    fontFamily: fontFamilyMono,
    fontSize: 10,
    height: 1,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.8,
    color: TeiloColors.paper,
  );

  /// Small key label (9 px, weight 700).
  static const TextStyle keySmallLabel = TextStyle(
    fontFamily: fontFamilyMono,
    fontSize: 9,
    height: 1,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.72,
    color: TeiloColors.paper,
  );

  /// Tall key label (11 px, weight 700).
  static const TextStyle keyTallLabel = TextStyle(
    fontFamily: fontFamilyMono,
    fontSize: 11,
    height: 1,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.88,
    color: TeiloColors.paper,
  );

  /// Standard text-button label.
  static const TextStyle textButton = TextStyle(
    fontFamily: fontFamilyUi,
    fontSize: 14,
    height: 1.2,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.14,
    color: TeiloColors.signal,
  );

  /// Quiet uppercase mono text-button label.
  static const TextStyle quietTextButton = TextStyle(
    fontFamily: fontFamilyMono,
    fontSize: 9.5,
    height: 1,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.57,
    color: TeiloColors.muted,
  );

  /// Editable field value style.
  static const TextStyle fieldValue = TextStyle(
    fontFamily: fontFamilyUi,
    fontSize: 15,
    height: 1.2,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.15,
    color: TeiloColors.paper,
  );

  /// Editable field placeholder style.
  static const TextStyle fieldPlaceholder = TextStyle(
    fontFamily: fontFamilyUi,
    fontSize: 15,
    height: 1.2,
    fontWeight: FontWeight.w500,
    letterSpacing: -0.15,
    color: TeiloColors.faint,
  );

  /// Search field value style.
  static const TextStyle searchValue = TextStyle(
    fontFamily: fontFamilyUi,
    fontSize: 14,
    height: 1.2,
    fontWeight: FontWeight.w500,
    letterSpacing: -0.14,
    color: TeiloColors.paper,
  );

  /// Search field placeholder style.
  static const TextStyle searchPlaceholder = TextStyle(
    fontFamily: fontFamilyUi,
    fontSize: 14,
    height: 1.2,
    fontWeight: FontWeight.w500,
    letterSpacing: -0.14,
    color: TeiloColors.faint,
  );

  /// Segmented control option label.
  static const TextStyle segmentedLabel = TextStyle(
    fontFamily: fontFamilyMono,
    fontSize: 9.5,
    height: 1,
    fontWeight: FontWeight.w800,
    letterSpacing: 0.665,
    color: TeiloColors.muted,
  );

  /// Sync status pill label.
  static const TextStyle syncPillLabel = TextStyle(
    fontFamily: fontFamilyMono,
    fontSize: 9.5,
    height: 1,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.76,
    color: TeiloColors.paper,
  );

  /// Offline/retry strip label.
  static const TextStyle stripLabel = TextStyle(
    fontFamily: fontFamilyMono,
    fontSize: 9,
    height: 1.3,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.45,
    color: TeiloColors.muted,
  );

  /// Notice toast body copy.
  static const TextStyle noticeText = TextStyle(
    fontFamily: fontFamilyUi,
    fontSize: 12.5,
    height: 1.4,
    fontWeight: FontWeight.w400,
    letterSpacing: -0.01 * 12.5,
    color: TeiloColors.paper,
  );

  /// Notice toast action label.
  static const TextStyle noticeAction = TextStyle(
    fontFamily: fontFamilyUi,
    fontSize: 12.5,
    height: 1,
    fontWeight: FontWeight.w600,
    color: TeiloColors.signal,
  );

  /// Empty card body copy.
  static const TextStyle emptyBody = TextStyle(
    fontFamily: fontFamilyUi,
    fontSize: 13.5,
    height: 1.45,
    fontWeight: FontWeight.w400,
    letterSpacing: -0.01 * 13.5,
    color: TeiloColors.muted,
  );

  /// In-app banner title.
  static const TextStyle bannerTitle = TextStyle(
    fontFamily: fontFamilyUi,
    fontSize: 13,
    height: 1.2,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.01 * 13,
    color: TeiloColors.paper,
  );

  /// In-app banner body copy.
  static const TextStyle bannerBody = TextStyle(
    fontFamily: fontFamilyUi,
    fontSize: 12.5,
    height: 1.35,
    fontWeight: FontWeight.w400,
    letterSpacing: -0.01 * 12.5,
    color: TeiloColors.paper,
  );

  /// Amount keypad key label.
  static const TextStyle keypadKey = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontSize: 22,
    height: 1,
    fontWeight: FontWeight.w700,
    color: TeiloColors.paper,
    fontVariations: <FontVariation>[FontVariation('wdth', 105)],
  );

  /// Amount keypad header hint.
  static const TextStyle keypadHint = TextStyle(
    fontFamily: fontFamilyMono,
    fontSize: 9,
    height: 1.2,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.45,
    color: TeiloColors.paper,
  );

  /// Amount keypad formatted amount display.
  static const TextStyle keypadAmount = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontSize: 40,
    height: 1,
    fontWeight: FontWeight.w800,
    color: TeiloColors.paper,
    fontFeatures: tabularFigures,
    fontVariations: <FontVariation>[FontVariation('wdth', 108)],
  );

  /// Amount keypad currency symbol display.
  static const TextStyle keypadSymbol = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontSize: 22,
    height: 1,
    fontWeight: FontWeight.w800,
    color: TeiloColors.signal,
    fontVariations: <FontVariation>[FontVariation('wdth', 108)],
  );

  /// Stepper value readout.
  static const TextStyle stepperValue = TextStyle(
    fontFamily: fontFamilyMono,
    fontSize: 10,
    height: 1,
    fontWeight: FontWeight.w700,
    color: TeiloColors.paper,
    fontFeatures: tabularFigures,
  );

  /// Default avatar initials.
  static const TextStyle avatarInitials = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontSize: 12,
    height: 1,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.12,
    color: TeiloColors.ink,
  );

  /// Small avatar initials.
  static const TextStyle avatarInitialsSmall = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontSize: 9,
    height: 1,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.09,
    color: TeiloColors.ink,
  );

  /// Large avatar initials.
  static const TextStyle avatarInitialsLarge = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontSize: 18,
    height: 1,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.18,
    color: TeiloColors.ink,
  );

  /// Default group tile monogram.
  static const TextStyle groupTileMonogram = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontVariations: <FontVariation>[FontVariation('wdth', 90)],
    fontWeight: FontWeight.w800,
    fontSize: 15,
    letterSpacing: -0.3,
    height: 1,
    color: TeiloColors.ink,
  );

  /// Small group tile monogram.
  static const TextStyle groupTileMonogramSmall = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontVariations: <FontVariation>[FontVariation('wdth', 90)],
    fontWeight: FontWeight.w800,
    fontSize: 11,
    letterSpacing: -0.22,
    height: 1,
    color: TeiloColors.ink,
  );

  /// Large group tile monogram.
  static const TextStyle groupTileMonogramLarge = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontVariations: <FontVariation>[FontVariation('wdth', 90)],
    fontWeight: FontWeight.w800,
    fontSize: 21,
    letterSpacing: -0.42,
    height: 1,
    color: TeiloColors.ink,
  );

  /// Extra-large group tile monogram.
  static const TextStyle groupTileMonogramXl = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontVariations: <FontVariation>[FontVariation('wdth', 90)],
    fontWeight: FontWeight.w800,
    fontSize: 28,
    letterSpacing: -0.56,
    height: 1,
    color: TeiloColors.ink,
  );

  /// Category code tile label.
  static const TextStyle categoryTileCode = TextStyle(
    fontFamily: fontFamilyMono,
    fontSize: 10,
    height: 1,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.4,
    color: TeiloColors.muted,
  );

  /// Small category code tile label.
  static const TextStyle categoryTileCodeSmall = TextStyle(
    fontFamily: fontFamilyMono,
    fontSize: 8,
    height: 1,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.32,
    color: TeiloColors.muted,
  );

  /// iOS nav tab label.
  static const TextStyle navIosLabel = TextStyle(
    fontFamily: fontFamilyMono,
    fontSize: 8.5,
    height: 1.2,
    fontWeight: FontWeight.w800,
    letterSpacing: 0.68,
    color: TeiloColors.paper,
  );

  /// Android Kern bar tab label.
  static const TextStyle navAndroidLabel = TextStyle(
    fontFamily: fontFamilyMono,
    fontSize: 9,
    height: 1.1,
    fontWeight: FontWeight.w800,
    letterSpacing: 0.81,
    color: TeiloColors.paper,
  );

  /// Material [TextTheme] with the ramp wired into its named slots.
  static const TextTheme textTheme = TextTheme(
    displayLarge: TeiloTypography.authLogo,
    displayMedium: TeiloTypography.heroAmount,
    displaySmall: TeiloTypography.amountBig,
    headlineLarge: TeiloTypography.amount,
    headlineMedium: TeiloTypography.title,
    headlineSmall: TeiloTypography.groupTitle,
    titleLarge: TeiloTypography.greet,
    titleMedium: TeiloTypography.titleSheet,
    titleSmall: TeiloTypography.titleExpense,
    bodyLarge: TeiloTypography.body,
    bodyMedium: TeiloTypography.bodyLede,
    bodySmall: TeiloTypography.bodySmall,
    labelLarge: TeiloTypography.labelCta,
    labelMedium: TeiloTypography.labelMono,
    labelSmall: TeiloTypography.labelMonoSmall,
  );

  /// Currency picker symbol glyph.
  static const TextStyle currencySymbol = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontSize: 17,
    height: 1,
    fontWeight: FontWeight.w800,
    color: TeiloColors.paper,
  );

  /// Currency picker ISO code.
  static const TextStyle currencyCode = TextStyle(
    fontFamily: fontFamilyMono,
    fontSize: 9,
    height: 1.2,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.72,
    color: TeiloColors.muted,
  );

  /// Groups home count tile value.
  static const TextStyle countValue = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontSize: 24,
    height: 1,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.035 * 24,
    color: TeiloColors.paper,
    fontFeatures: tabularFigures,
    fontVariations: <FontVariation>[FontVariation('wdth', 100)],
  );

  /// Icon picker monogram option label.
  static const TextStyle iconOptionMonogram = TextStyle(
    fontFamily: fontFamilyDisplay,
    fontSize: 13,
    height: 1,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.02 * 13,
    color: TeiloColors.paper,
    fontVariations: <FontVariation>[FontVariation('wdth', 100)],
  );

  /// Second line of a group row (latest activity).
  static const TextStyle rowSubtitle = TextStyle(
    fontFamily: fontFamilyUi,
    fontSize: 12.5,
    height: 1.25,
    fontWeight: FontWeight.w400,
    letterSpacing: -0.01 * 12.5,
    color: TeiloColors.muted,
  );

  /// Supporting hint copy under counts or pickers.
  static const TextStyle hintText = TextStyle(
    fontFamily: fontFamilyUi,
    fontSize: 12,
    height: 1.45,
    fontWeight: FontWeight.w400,
    color: TeiloColors.muted,
  );
}
