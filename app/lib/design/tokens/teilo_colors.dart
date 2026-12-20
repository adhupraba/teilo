import 'package:material_ui/material_ui.dart';

/// Kern Glass colour tokens and their [ThemeExtension] carrier.
///
/// The static constants are the single raw source of every colour in
/// `docs/design/theme-tokens.md`. The instance fields expose the same values
/// through the widget tree; field names carry a `Color` suffix because Dart
/// does not allow a static and an instance member to share a name.
class TeiloColors extends ThemeExtension<TeiloColors> {
  /// Creates a colour extension, defaulting every token to its raw constant.
  const new({
    this.graphiteColor = TeiloColors.graphite,
    this.panelColor = TeiloColors.panel,
    this.panel2Color = TeiloColors.panel2,
    this.sheetColor = TeiloColors.sheet,
    this.hsheetColor = TeiloColors.hsheet,
    this.paperColor = TeiloColors.paper,
    this.inkColor = TeiloColors.ink,
    this.mutedColor = TeiloColors.muted,
    this.faintColor = TeiloColors.faint,
    this.lineHairlineColor = TeiloColors.lineHairline,
    this.lineStrongColor = TeiloColors.lineStrong,
    this.signalColor = TeiloColors.signal,
    this.acidColor = TeiloColors.acid,
    this.roseColor = TeiloColors.rose,
    this.dimColor = TeiloColors.dim,
    this.roseDarkColor = TeiloColors.roseDark,
    this.moneyPositiveColor = TeiloColors.moneyPositive,
    this.moneyNegativeColor = TeiloColors.moneyNegative,
    this.moneyNeutralColor = TeiloColors.moneyNeutral,
    this.scrimColor = TeiloColors.scrim,
    this.gridLineColor = TeiloColors.gridLine,
    this.glowSignalColor = TeiloColors.glowSignal,
    this.glowAcidColor = TeiloColors.glowAcid,
    this.signalTint12Color = TeiloColors.signalTint12,
    this.signalTint26Color = TeiloColors.signalTint26,
    this.signalBorder42Color = TeiloColors.signalBorder42,
    this.acidTint07Color = TeiloColors.acidTint07,
    this.acidBorder30Color = TeiloColors.acidBorder30,
    this.acidFlash28Color = TeiloColors.acidFlash28,
    this.roseTint08Color = TeiloColors.roseTint08,
    this.roseBorder35Color = TeiloColors.roseBorder35,
    this.ink72Color = TeiloColors.ink72,
    this.rowPressedColor = TeiloColors.rowPressed,
    this.chartTrackColor = TeiloColors.chartTrack,
    this.selectedLensFillColor = TeiloColors.selectedLensFill,
    this.punchHoleRingColor = TeiloColors.punchHoleRing,
    this.homeIndicatorColor = TeiloColors.homeIndicator,
    this.gestureBarColor = TeiloColors.gestureBar,
    this.ctaShadowColor = TeiloColors.ctaShadow,
    this.sheetShadowColor = TeiloColors.sheetShadow,
    this.sheetShadowCompactColor = TeiloColors.sheetShadowCompact,
  });

  /// App canvas, stage background and dark wells (`bg.graphite`).
  static const Color graphite = Color(0xFF0B0C0F);

  /// Cards, tiles, list containers, keys and nav surface base (`bg.panel`).
  static const Color panel = Color(0xFF121419);

  /// Nested wells, code chips, pressed keys and disabled CTA (`bg.panel2`).
  static const Color panel2 = Color(0xFF191C23);

  /// Modal sheet surface (`bg.sheet`).
  static const Color sheet = Color(0xFF101217);

  /// Compact bottom sheet surface (`bg.hsheet`).
  static const Color hsheet = Color(0xFF121419);

  /// Primary text and Paper surfaces (`fg.paper`).
  static const Color paper = Color(0xFFF1EEE6);

  /// Text and icons on paper, signal, acid and rose (`fg.ink`).
  static const Color ink = Color(0xFF0B0C0F);

  /// Secondary text, supporting copy and muted labels (`fg.muted`).
  static const Color muted = Color(0xFFAEAB9E);

  /// Tertiary metadata, hints, placeholders and footers (`fg.faint`).
  static const Color faint = Color(0xFF8F8D82);

  /// Card borders, row dividers and field borders (`line.hairline`).
  static const Color lineHairline = Color.fromRGBO(241, 238, 230, 0.12);

  /// Dashed tracks, grabber and strong borders (`line.strong`).
  static const Color lineStrong = Color.fromRGBO(241, 238, 230, 0.24);

  /// Primary action, selected mode, FAB, brand accent and sync pending.
  static const Color signal = Color(0xFFFF6A2B);

  /// Positive money (owed to you), success checks and settle confirmations.
  static const Color acid = Color(0xFFD8F558);

  /// Negative money (you owe), destructive actions, offline and danger.
  static const Color rose = Color(0xFFFF6B84);

  /// Dim group tile and avatar tone (`graphite.dim`).
  static const Color dim = Color(0xFF3A3E48);

  /// Chart delta/down badge legacy token (`rose.dark`).
  static const Color roseDark = Color(0xFFC2324C);

  /// Semantic positive money colour (alias of [acid]).
  static const Color moneyPositive = acid;

  /// Semantic negative money colour (alias of [rose]).
  static const Color moneyNegative = rose;

  /// Semantic square/neutral money colour (alias of [faint]).
  static const Color moneyNeutral = faint;

  /// Sheet scrim.
  static const Color scrim = Color.fromRGBO(0, 0, 0, 0.38);

  /// 28 px blueprint grid line.
  static const Color gridLine = Color.fromRGBO(241, 238, 230, 0.035);

  /// Top-left ambient glow (signal at 16 % opacity).
  static const Color glowSignal = Color.fromRGBO(255, 106, 43, 0.16);

  /// Bottom-right ambient glow (acid at 7 % opacity).
  static const Color glowAcid = Color.fromRGBO(216, 245, 88, 0.07);

  /// Selected icon tile and soft highlight (`signal.tint12`).
  static const Color signalTint12 = Color.fromRGBO(255, 106, 43, 0.12);

  /// Android selected pill fill (`signal.tint26`).
  static const Color signalTint26 = Color.fromRGBO(255, 106, 43, 0.26);

  /// Selected icon border and pending border (`signal.border42`).
  static const Color signalBorder42 = Color.fromRGBO(255, 106, 43, 0.42);

  /// Positive balance chip fill (`acid.tint07`).
  static const Color acidTint07 = Color.fromRGBO(216, 245, 88, 0.07);

  /// Positive chip border (`acid.border30`).
  static const Color acidBorder30 = Color.fromRGBO(216, 245, 88, 0.3);

  /// New or updated row flash (`acid.flash28`).
  static const Color acidFlash28 = Color.fromRGBO(216, 245, 88, 0.28);

  /// Negative chip fill and offline strip fill (`rose.tint08`).
  static const Color roseTint08 = Color.fromRGBO(255, 107, 132, 0.08);

  /// Negative chip border and danger card (`rose.border35`).
  static const Color roseBorder35 = Color.fromRGBO(255, 107, 132, 0.35);

  /// Labels on paper tiles (`ink.onPaper`).
  static const Color ink72 = Color.fromRGBO(11, 12, 15, 0.72);

  /// Pressed list row background.
  static const Color rowPressed = Color.fromRGBO(241, 238, 230, 0.05);

  /// Stat/chart bar track background.
  static const Color chartTrack = Color.fromRGBO(241, 238, 230, 0.07);

  /// iOS selected-tab darker glass lens fill.
  static const Color selectedLensFill = Color.fromRGBO(3, 4, 7, 0.55);

  /// Android punch-hole camera ring colour.
  static const Color punchHoleRing = Color(0xFF1C1F26);

  /// iOS home indicator bar colour.
  static const Color homeIndicator = Color.fromRGBO(241, 238, 230, 0.85);

  /// Android gesture bar colour at 50 % opacity.
  static const Color gestureBar = Color.fromRGBO(241, 238, 230, 0.5);

  /// Signal glow colour used by the primary CTA shadow.
  static const Color ctaShadow = Color.fromRGBO(255, 106, 43, 0.9);

  /// Full modal sheet elevation shadow colour.
  static const Color sheetShadow = Color.fromRGBO(0, 0, 0, 0.55);

  /// Compact bottom sheet elevation shadow colour.
  static const Color sheetShadowCompact = Color.fromRGBO(0, 0, 0, 0.5);

  /// Graphite canvas colour in the theme extension.
  final Color graphiteColor;

  /// Panel surface colour in the theme extension.
  final Color panelColor;

  /// Nested panel colour in the theme extension.
  final Color panel2Color;

  /// Modal sheet colour in the theme extension.
  final Color sheetColor;

  /// Compact sheet colour in the theme extension.
  final Color hsheetColor;

  /// Paper colour in the theme extension.
  final Color paperColor;

  /// Ink colour in the theme extension.
  final Color inkColor;

  /// Muted text colour in the theme extension.
  final Color mutedColor;

  /// Faint text colour in the theme extension.
  final Color faintColor;

  /// Hairline border colour in the theme extension.
  final Color lineHairlineColor;

  /// Strong border colour in the theme extension.
  final Color lineStrongColor;

  /// Signal accent colour in the theme extension.
  final Color signalColor;

  /// Acid positive colour in the theme extension.
  final Color acidColor;

  /// Rose negative colour in the theme extension.
  final Color roseColor;

  /// Dim tone colour in the theme extension.
  final Color dimColor;

  /// Dark rose legacy colour in the theme extension.
  final Color roseDarkColor;

  /// Positive money colour in the theme extension.
  final Color moneyPositiveColor;

  /// Negative money colour in the theme extension.
  final Color moneyNegativeColor;

  /// Neutral money colour in the theme extension.
  final Color moneyNeutralColor;

  /// Scrim colour in the theme extension.
  final Color scrimColor;

  /// Blueprint grid colour in the theme extension.
  final Color gridLineColor;

  /// Top-left glow colour in the theme extension.
  final Color glowSignalColor;

  /// Bottom-right glow colour in the theme extension.
  final Color glowAcidColor;

  /// Signal 12 % tint in the theme extension.
  final Color signalTint12Color;

  /// Signal 26 % tint in the theme extension.
  final Color signalTint26Color;

  /// Signal 42 % border in the theme extension.
  final Color signalBorder42Color;

  /// Acid 7 % tint in the theme extension.
  final Color acidTint07Color;

  /// Acid 30 % border in the theme extension.
  final Color acidBorder30Color;

  /// Acid 28 % flash in the theme extension.
  final Color acidFlash28Color;

  /// Rose 8 % tint in the theme extension.
  final Color roseTint08Color;

  /// Rose 35 % border in the theme extension.
  final Color roseBorder35Color;

  /// Ink 72 % label colour in the theme extension.
  final Color ink72Color;

  /// Pressed row colour in the theme extension.
  final Color rowPressedColor;

  /// Chart track colour in the theme extension.
  final Color chartTrackColor;

  /// iOS selected-tab lens fill in the theme extension.
  final Color selectedLensFillColor;

  /// Android punch-hole ring colour in the theme extension.
  final Color punchHoleRingColor;

  /// iOS home indicator colour in the theme extension.
  final Color homeIndicatorColor;

  /// Android gesture bar colour in the theme extension.
  final Color gestureBarColor;

  /// Primary CTA shadow colour in the theme extension.
  final Color ctaShadowColor;

  /// Full sheet shadow colour in the theme extension.
  final Color sheetShadowColor;

  /// Compact sheet shadow colour in the theme extension.
  final Color sheetShadowCompactColor;

  @override
  TeiloColors copyWith({
    Color? graphiteColor,
    Color? panelColor,
    Color? panel2Color,
    Color? sheetColor,
    Color? hsheetColor,
    Color? paperColor,
    Color? inkColor,
    Color? mutedColor,
    Color? faintColor,
    Color? lineHairlineColor,
    Color? lineStrongColor,
    Color? signalColor,
    Color? acidColor,
    Color? roseColor,
    Color? dimColor,
    Color? roseDarkColor,
    Color? moneyPositiveColor,
    Color? moneyNegativeColor,
    Color? moneyNeutralColor,
    Color? scrimColor,
    Color? gridLineColor,
    Color? glowSignalColor,
    Color? glowAcidColor,
    Color? signalTint12Color,
    Color? signalTint26Color,
    Color? signalBorder42Color,
    Color? acidTint07Color,
    Color? acidBorder30Color,
    Color? acidFlash28Color,
    Color? roseTint08Color,
    Color? roseBorder35Color,
    Color? ink72Color,
    Color? rowPressedColor,
    Color? chartTrackColor,
    Color? selectedLensFillColor,
    Color? punchHoleRingColor,
    Color? homeIndicatorColor,
    Color? gestureBarColor,
    Color? ctaShadowColor,
    Color? sheetShadowColor,
    Color? sheetShadowCompactColor,
  }) {
    return TeiloColors(
      graphiteColor: graphiteColor ?? this.graphiteColor,
      panelColor: panelColor ?? this.panelColor,
      panel2Color: panel2Color ?? this.panel2Color,
      sheetColor: sheetColor ?? this.sheetColor,
      hsheetColor: hsheetColor ?? this.hsheetColor,
      paperColor: paperColor ?? this.paperColor,
      inkColor: inkColor ?? this.inkColor,
      mutedColor: mutedColor ?? this.mutedColor,
      faintColor: faintColor ?? this.faintColor,
      lineHairlineColor: lineHairlineColor ?? this.lineHairlineColor,
      lineStrongColor: lineStrongColor ?? this.lineStrongColor,
      signalColor: signalColor ?? this.signalColor,
      acidColor: acidColor ?? this.acidColor,
      roseColor: roseColor ?? this.roseColor,
      dimColor: dimColor ?? this.dimColor,
      roseDarkColor: roseDarkColor ?? this.roseDarkColor,
      moneyPositiveColor: moneyPositiveColor ?? this.moneyPositiveColor,
      moneyNegativeColor: moneyNegativeColor ?? this.moneyNegativeColor,
      moneyNeutralColor: moneyNeutralColor ?? this.moneyNeutralColor,
      scrimColor: scrimColor ?? this.scrimColor,
      gridLineColor: gridLineColor ?? this.gridLineColor,
      glowSignalColor: glowSignalColor ?? this.glowSignalColor,
      glowAcidColor: glowAcidColor ?? this.glowAcidColor,
      signalTint12Color: signalTint12Color ?? this.signalTint12Color,
      signalTint26Color: signalTint26Color ?? this.signalTint26Color,
      signalBorder42Color: signalBorder42Color ?? this.signalBorder42Color,
      acidTint07Color: acidTint07Color ?? this.acidTint07Color,
      acidBorder30Color: acidBorder30Color ?? this.acidBorder30Color,
      acidFlash28Color: acidFlash28Color ?? this.acidFlash28Color,
      roseTint08Color: roseTint08Color ?? this.roseTint08Color,
      roseBorder35Color: roseBorder35Color ?? this.roseBorder35Color,
      ink72Color: ink72Color ?? this.ink72Color,
      rowPressedColor: rowPressedColor ?? this.rowPressedColor,
      chartTrackColor: chartTrackColor ?? this.chartTrackColor,
      selectedLensFillColor:
          selectedLensFillColor ?? this.selectedLensFillColor,
      punchHoleRingColor: punchHoleRingColor ?? this.punchHoleRingColor,
      homeIndicatorColor: homeIndicatorColor ?? this.homeIndicatorColor,
      gestureBarColor: gestureBarColor ?? this.gestureBarColor,
      ctaShadowColor: ctaShadowColor ?? this.ctaShadowColor,
      sheetShadowColor: sheetShadowColor ?? this.sheetShadowColor,
      sheetShadowCompactColor:
          sheetShadowCompactColor ?? this.sheetShadowCompactColor,
    );
  }

  @override
  TeiloColors lerp(covariant TeiloColors? other, double t) {
    if (other == null) {
      return this;
    }
    return TeiloColors(
      graphiteColor: Color.lerp(graphiteColor, other.graphiteColor, t)!,
      panelColor: Color.lerp(panelColor, other.panelColor, t)!,
      panel2Color: Color.lerp(panel2Color, other.panel2Color, t)!,
      sheetColor: Color.lerp(sheetColor, other.sheetColor, t)!,
      hsheetColor: Color.lerp(hsheetColor, other.hsheetColor, t)!,
      paperColor: Color.lerp(paperColor, other.paperColor, t)!,
      inkColor: Color.lerp(inkColor, other.inkColor, t)!,
      mutedColor: Color.lerp(mutedColor, other.mutedColor, t)!,
      faintColor: Color.lerp(faintColor, other.faintColor, t)!,
      lineHairlineColor: Color.lerp(
        lineHairlineColor,
        other.lineHairlineColor,
        t,
      )!,
      lineStrongColor: Color.lerp(lineStrongColor, other.lineStrongColor, t)!,
      signalColor: Color.lerp(signalColor, other.signalColor, t)!,
      acidColor: Color.lerp(acidColor, other.acidColor, t)!,
      roseColor: Color.lerp(roseColor, other.roseColor, t)!,
      dimColor: Color.lerp(dimColor, other.dimColor, t)!,
      roseDarkColor: Color.lerp(roseDarkColor, other.roseDarkColor, t)!,
      moneyPositiveColor: Color.lerp(
        moneyPositiveColor,
        other.moneyPositiveColor,
        t,
      )!,
      moneyNegativeColor: Color.lerp(
        moneyNegativeColor,
        other.moneyNegativeColor,
        t,
      )!,
      moneyNeutralColor: Color.lerp(
        moneyNeutralColor,
        other.moneyNeutralColor,
        t,
      )!,
      scrimColor: Color.lerp(scrimColor, other.scrimColor, t)!,
      gridLineColor: Color.lerp(gridLineColor, other.gridLineColor, t)!,
      glowSignalColor: Color.lerp(glowSignalColor, other.glowSignalColor, t)!,
      glowAcidColor: Color.lerp(glowAcidColor, other.glowAcidColor, t)!,
      signalTint12Color: Color.lerp(
        signalTint12Color,
        other.signalTint12Color,
        t,
      )!,
      signalTint26Color: Color.lerp(
        signalTint26Color,
        other.signalTint26Color,
        t,
      )!,
      signalBorder42Color: Color.lerp(
        signalBorder42Color,
        other.signalBorder42Color,
        t,
      )!,
      acidTint07Color: Color.lerp(acidTint07Color, other.acidTint07Color, t)!,
      acidBorder30Color: Color.lerp(
        acidBorder30Color,
        other.acidBorder30Color,
        t,
      )!,
      acidFlash28Color: Color.lerp(
        acidFlash28Color,
        other.acidFlash28Color,
        t,
      )!,
      roseTint08Color: Color.lerp(roseTint08Color, other.roseTint08Color, t)!,
      roseBorder35Color: Color.lerp(
        roseBorder35Color,
        other.roseBorder35Color,
        t,
      )!,
      ink72Color: Color.lerp(ink72Color, other.ink72Color, t)!,
      rowPressedColor: Color.lerp(rowPressedColor, other.rowPressedColor, t)!,
      chartTrackColor: Color.lerp(chartTrackColor, other.chartTrackColor, t)!,
      selectedLensFillColor: Color.lerp(
        selectedLensFillColor,
        other.selectedLensFillColor,
        t,
      )!,
      punchHoleRingColor: Color.lerp(
        punchHoleRingColor,
        other.punchHoleRingColor,
        t,
      )!,
      homeIndicatorColor: Color.lerp(
        homeIndicatorColor,
        other.homeIndicatorColor,
        t,
      )!,
      gestureBarColor: Color.lerp(gestureBarColor, other.gestureBarColor, t)!,
      ctaShadowColor: Color.lerp(ctaShadowColor, other.ctaShadowColor, t)!,
      sheetShadowColor: Color.lerp(
        sheetShadowColor,
        other.sheetShadowColor,
        t,
      )!,
      sheetShadowCompactColor: Color.lerp(
        sheetShadowCompactColor,
        other.sheetShadowCompactColor,
        t,
      )!,
    );
  }
}
