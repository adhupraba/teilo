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

  /// Sub-row metadata, tags and small chips (`label.monoSmall`).
  static const TextStyle labelMonoSmall = TextStyle(
    fontFamily: fontFamilyMono,
    fontSize: 8.5,
    height: 1.2,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.08 * 8.5,
    color: TeiloColors.faint,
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
}
