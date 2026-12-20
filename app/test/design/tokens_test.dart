import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/tokens/tokens.dart';

import '../support/pump.dart';

void main() {
  group('TeiloColors raw tokens', () {
    const expected = <String, Color>{
      'graphite': Color(0xFF0B0C0F),
      'panel': Color(0xFF121419),
      'panel2': Color(0xFF191C23),
      'sheet': Color(0xFF101217),
      'hsheet': Color(0xFF121419),
      'paper': Color(0xFFF1EEE6),
      'ink': Color(0xFF0B0C0F),
      'muted': Color(0xFFAEAB9E),
      'faint': Color(0xFF8F8D82),
      'lineHairline': Color.fromRGBO(241, 238, 230, 0.12),
      'lineStrong': Color.fromRGBO(241, 238, 230, 0.24),
      'signal': Color(0xFFFF6A2B),
      'acid': Color(0xFFD8F558),
      'rose': Color(0xFFFF6B84),
      'dim': Color(0xFF3A3E48),
      'roseDark': Color(0xFFC2324C),
      'moneyPositive': Color(0xFFD8F558),
      'moneyNegative': Color(0xFFFF6B84),
      'moneyNeutral': Color(0xFF8F8D82),
      'scrim': Color.fromRGBO(0, 0, 0, 0.38),
      'gridLine': Color.fromRGBO(241, 238, 230, 0.035),
      'glowSignal': Color.fromRGBO(255, 106, 43, 0.16),
      'glowAcid': Color.fromRGBO(216, 245, 88, 0.07),
      'signalTint12': Color.fromRGBO(255, 106, 43, 0.12),
      'signalTint26': Color.fromRGBO(255, 106, 43, 0.26),
      'signalBorder42': Color.fromRGBO(255, 106, 43, 0.42),
      'acidTint07': Color.fromRGBO(216, 245, 88, 0.07),
      'acidBorder30': Color.fromRGBO(216, 245, 88, 0.3),
      'acidFlash28': Color.fromRGBO(216, 245, 88, 0.28),
      'roseTint08': Color.fromRGBO(255, 107, 132, 0.08),
      'roseBorder35': Color.fromRGBO(255, 107, 132, 0.35),
      'ink72': Color.fromRGBO(11, 12, 15, 0.72),
      'rowPressed': Color.fromRGBO(241, 238, 230, 0.05),
      'chartTrack': Color.fromRGBO(241, 238, 230, 0.07),
      'selectedLensFill': Color.fromRGBO(3, 4, 7, 0.55),
      'punchHoleRing': Color(0xFF1C1F26),
      'homeIndicator': Color.fromRGBO(241, 238, 230, 0.85),
      'gestureBar': Color.fromRGBO(241, 238, 230, 0.5),
      'ctaShadow': Color.fromRGBO(255, 106, 43, 0.9),
      'sheetShadow': Color.fromRGBO(0, 0, 0, 0.55),
      'sheetShadowCompact': Color.fromRGBO(0, 0, 0, 0.5),
    };

    test('match the theme-tokens reference table exactly', () {
      final actual = <String, Color>{
        'graphite': TeiloColors.graphite,
        'panel': TeiloColors.panel,
        'panel2': TeiloColors.panel2,
        'sheet': TeiloColors.sheet,
        'hsheet': TeiloColors.hsheet,
        'paper': TeiloColors.paper,
        'ink': TeiloColors.ink,
        'muted': TeiloColors.muted,
        'faint': TeiloColors.faint,
        'lineHairline': TeiloColors.lineHairline,
        'lineStrong': TeiloColors.lineStrong,
        'signal': TeiloColors.signal,
        'acid': TeiloColors.acid,
        'rose': TeiloColors.rose,
        'dim': TeiloColors.dim,
        'roseDark': TeiloColors.roseDark,
        'moneyPositive': TeiloColors.moneyPositive,
        'moneyNegative': TeiloColors.moneyNegative,
        'moneyNeutral': TeiloColors.moneyNeutral,
        'scrim': TeiloColors.scrim,
        'gridLine': TeiloColors.gridLine,
        'glowSignal': TeiloColors.glowSignal,
        'glowAcid': TeiloColors.glowAcid,
        'signalTint12': TeiloColors.signalTint12,
        'signalTint26': TeiloColors.signalTint26,
        'signalBorder42': TeiloColors.signalBorder42,
        'acidTint07': TeiloColors.acidTint07,
        'acidBorder30': TeiloColors.acidBorder30,
        'acidFlash28': TeiloColors.acidFlash28,
        'roseTint08': TeiloColors.roseTint08,
        'roseBorder35': TeiloColors.roseBorder35,
        'ink72': TeiloColors.ink72,
        'rowPressed': TeiloColors.rowPressed,
        'chartTrack': TeiloColors.chartTrack,
        'selectedLensFill': TeiloColors.selectedLensFill,
        'punchHoleRing': TeiloColors.punchHoleRing,
        'homeIndicator': TeiloColors.homeIndicator,
        'gestureBar': TeiloColors.gestureBar,
        'ctaShadow': TeiloColors.ctaShadow,
        'sheetShadow': TeiloColors.sheetShadow,
        'sheetShadowCompact': TeiloColors.sheetShadowCompact,
      };

      expect(actual, expected);
      expect(actual.keys.toSet(), expected.keys.toSet());
    });
  });

  group('TeiloColors theme extension', () {
    test('defaults every field to the raw token', () {
      const colors = TeiloColors();

      expect(colors.graphiteColor, TeiloColors.graphite);
      expect(colors.panelColor, TeiloColors.panel);
      expect(colors.panel2Color, TeiloColors.panel2);
      expect(colors.sheetColor, TeiloColors.sheet);
      expect(colors.hsheetColor, TeiloColors.hsheet);
      expect(colors.paperColor, TeiloColors.paper);
      expect(colors.inkColor, TeiloColors.ink);
      expect(colors.mutedColor, TeiloColors.muted);
      expect(colors.faintColor, TeiloColors.faint);
      expect(colors.lineHairlineColor, TeiloColors.lineHairline);
      expect(colors.lineStrongColor, TeiloColors.lineStrong);
      expect(colors.signalColor, TeiloColors.signal);
      expect(colors.acidColor, TeiloColors.acid);
      expect(colors.roseColor, TeiloColors.rose);
      expect(colors.dimColor, TeiloColors.dim);
      expect(colors.roseDarkColor, TeiloColors.roseDark);
      expect(colors.moneyPositiveColor, TeiloColors.moneyPositive);
      expect(colors.moneyNegativeColor, TeiloColors.moneyNegative);
      expect(colors.moneyNeutralColor, TeiloColors.moneyNeutral);
      expect(colors.scrimColor, TeiloColors.scrim);
      expect(colors.gridLineColor, TeiloColors.gridLine);
      expect(colors.glowSignalColor, TeiloColors.glowSignal);
      expect(colors.glowAcidColor, TeiloColors.glowAcid);
      expect(colors.signalTint12Color, TeiloColors.signalTint12);
      expect(colors.signalTint26Color, TeiloColors.signalTint26);
      expect(colors.signalBorder42Color, TeiloColors.signalBorder42);
      expect(colors.acidTint07Color, TeiloColors.acidTint07);
      expect(colors.acidBorder30Color, TeiloColors.acidBorder30);
      expect(colors.acidFlash28Color, TeiloColors.acidFlash28);
      expect(colors.roseTint08Color, TeiloColors.roseTint08);
      expect(colors.roseBorder35Color, TeiloColors.roseBorder35);
      expect(colors.ink72Color, TeiloColors.ink72);
      expect(colors.rowPressedColor, TeiloColors.rowPressed);
      expect(colors.chartTrackColor, TeiloColors.chartTrack);
      expect(colors.selectedLensFillColor, TeiloColors.selectedLensFill);
      expect(colors.punchHoleRingColor, TeiloColors.punchHoleRing);
      expect(colors.homeIndicatorColor, TeiloColors.homeIndicator);
      expect(colors.gestureBarColor, TeiloColors.gestureBar);
      expect(colors.ctaShadowColor, TeiloColors.ctaShadow);
      expect(colors.sheetShadowColor, TeiloColors.sheetShadow);
      expect(colors.sheetShadowCompactColor, TeiloColors.sheetShadowCompact);
    });

    test('copyWith replaces only the given fields', () {
      const colors = TeiloColors();
      final copy = colors.copyWith(
        paperColor: TeiloColors.signal,
        lineHairlineColor: TeiloColors.lineStrong,
        selectedLensFillColor: TeiloColors.paper,
      );

      expect(copy.paperColor, TeiloColors.signal);
      expect(copy.lineHairlineColor, TeiloColors.lineStrong);
      expect(copy.selectedLensFillColor, TeiloColors.paper);
      expect(copy.graphiteColor, TeiloColors.graphite);
      expect(copy.acidColor, TeiloColors.acid);
      expect(copy.roseColor, TeiloColors.rose);
      expect(colors.copyWith().paperColor, colors.paperColor);
    });

    test('lerp interpolates every colour and tolerates a null other', () {
      const from = TeiloColors();
      final to = from.copyWith(
        paperColor: TeiloColors.signal,
        acidColor: TeiloColors.rose,
        scrimColor: TeiloColors.panel2,
        selectedLensFillColor: TeiloColors.paper,
      );

      expect(from.lerp(null, 0.5), same(from));

      final mid = from.lerp(to, 0.5);
      expect(mid.paperColor, Color.lerp(from.paperColor, to.paperColor, 0.5));
      expect(mid.acidColor, Color.lerp(from.acidColor, to.acidColor, 0.5));
      expect(mid.scrimColor, Color.lerp(from.scrimColor, to.scrimColor, 0.5));
      expect(
        mid.selectedLensFillColor,
        Color.lerp(from.selectedLensFillColor, to.selectedLensFillColor, 0.5),
      );
      expect(mid.graphiteColor, from.graphiteColor);

      expect(from.lerp(to, 0).paperColor, from.paperColor);
      expect(from.lerp(to, 1).paperColor, to.paperColor);
    });

    test('satisfies the ThemeExtension contract', () {
      const colors = TeiloColors();
      expect(colors, isA<ThemeExtension<TeiloColors>>());
      expect(colors.copyWith(), isA<TeiloColors>());
      expect(colors.lerp(const TeiloColors(), 0.5), isA<TeiloColors>());
    });
  });

  group('contrast', () {
    double ratio(Color foreground, Color background) {
      final a = foreground.computeLuminance();
      final b = background.computeLuminance();
      final lighter = a > b ? a : b;
      final darker = a > b ? b : a;
      return (lighter + 0.05) / (darker + 0.05);
    }

    const normalPairs = <String, ({Color fg, Color bg})>{
      'paper on panel': (fg: TeiloColors.paper, bg: TeiloColors.panel),
      'paper on graphite': (fg: TeiloColors.paper, bg: TeiloColors.graphite),
      'muted on panel': (fg: TeiloColors.muted, bg: TeiloColors.panel),
      'muted on graphite': (fg: TeiloColors.muted, bg: TeiloColors.graphite),
      'faint on panel': (fg: TeiloColors.faint, bg: TeiloColors.panel),
      'faint on graphite': (fg: TeiloColors.faint, bg: TeiloColors.graphite),
      'ink on signal': (fg: TeiloColors.ink, bg: TeiloColors.signal),
      'ink on acid': (fg: TeiloColors.ink, bg: TeiloColors.acid),
      'ink on rose': (fg: TeiloColors.ink, bg: TeiloColors.rose),
      'ink on paper': (fg: TeiloColors.ink, bg: TeiloColors.paper),
      'acid on panel': (fg: TeiloColors.acid, bg: TeiloColors.panel),
      'rose on panel': (fg: TeiloColors.rose, bg: TeiloColors.panel),
      'signal on panel': (fg: TeiloColors.signal, bg: TeiloColors.panel),
    };

    const largePairs = <String, ({Color fg, Color bg})>{
      'ink on signal large': (fg: TeiloColors.ink, bg: TeiloColors.signal),
      'ink on paper large': (fg: TeiloColors.ink, bg: TeiloColors.paper),
      'acid on panel large': (fg: TeiloColors.acid, bg: TeiloColors.panel),
      'rose on panel large': (fg: TeiloColors.rose, bg: TeiloColors.panel),
      'signal on panel large': (fg: TeiloColors.signal, bg: TeiloColors.panel),
    };

    test('all normal text pairs meet WCAG AA 4.5:1', () {
      for (final entry in normalPairs.entries) {
        final value = ratio(entry.value.fg, entry.value.bg);
        expect(
          value,
          greaterThanOrEqualTo(4.5),
          reason: '${entry.key} contrast is ${value.toStringAsFixed(2)}',
        );
      }
    });

    test('all large text pairs meet WCAG AA 3:1', () {
      for (final entry in largePairs.entries) {
        final value = ratio(entry.value.fg, entry.value.bg);
        expect(
          value,
          greaterThanOrEqualTo(3),
          reason: '${entry.key} contrast is ${value.toStringAsFixed(2)}',
        );
      }
    });

    test('muted on panel is the minimum normal text pair', () {
      final mutedOnPanel = ratio(TeiloColors.muted, TeiloColors.panel);
      final paperOnPanel = ratio(TeiloColors.paper, TeiloColors.panel);
      expect(mutedOnPanel, closeTo(8, 0.1));
      expect(paperOnPanel, greaterThan(mutedOnPanel));
    });
  });

  group('TeiloTypography', () {
    bool hasVariation(
      List<FontVariation>? variations,
      String axis,
      double value,
    ) {
      return variations != null &&
          variations.any(
            (variation) => variation.axis == axis && variation.value == value,
          );
    }

    bool hasTabular(List<FontFeature>? features) {
      return features != null &&
          features.any(
            (feature) => feature.feature == 'tnum' && feature.value == 1,
          );
    }

    test('exposes bundled family constants', () {
      expect(TeiloTypography.fontFamilyDisplay, 'Archivo');
      expect(TeiloTypography.fontFamilyUi, 'Inter Tight');
      expect(TeiloTypography.fontFamilyMono, 'JetBrains Mono');
    });

    test('display ramp matches theme-tokens sizes and axes', () {
      const logo = TeiloTypography.authLogo;
      expect(logo.fontFamily, 'Archivo');
      expect(logo.fontSize, 66);
      expect(logo.height, 0.9);
      expect(logo.fontWeight, FontWeight.w900);
      expect(logo.letterSpacing, closeTo(-0.055 * 66, 1e-9));
      expect(hasVariation(logo.fontVariations, 'wdth', 110), isTrue);

      const hero = TeiloTypography.heroAmount;
      expect(hero.fontFamily, 'Archivo');
      expect(hero.fontSize, inInclusiveRange(62, 66));
      expect(hero.height, inInclusiveRange(0.90, 0.95));
      expect(hero.fontWeight, FontWeight.w800);
      expect(hasTabular(hero.fontFeatures), isTrue);

      const amountBig = TeiloTypography.amountBig;
      expect(amountBig.fontSize, 58);
      expect(amountBig.height, 1.05);
      expect(amountBig.letterSpacing, closeTo(-0.05 * 58, 1e-9));
      expect(hasVariation(amountBig.fontVariations, 'wdth', 106), isTrue);
      expect(hasTabular(amountBig.fontFeatures), isTrue);

      const amount = TeiloTypography.amount;
      expect(amount.fontSize, 48);
      expect(amount.height, 0.95);
      expect(amount.letterSpacing, closeTo(-0.04 * 48, 1e-9));
      expect(hasTabular(amount.fontFeatures), isTrue);

      const title = TeiloTypography.title;
      expect(title.fontSize, 42);
      expect(title.fontWeight, FontWeight.w800);
      expect(title.letterSpacing, closeTo(-0.035 * 42, 1e-9));

      const groupTitle = TeiloTypography.groupTitle;
      expect(groupTitle.fontSize, 34);
      expect(groupTitle.height, 0.95);
      expect(hasVariation(groupTitle.fontVariations, 'wdth', 84), isTrue);

      const greet = TeiloTypography.greet;
      expect(greet.fontSize, 31);
      expect(greet.height, 1);
      expect(greet.letterSpacing, closeTo(-0.03 * 31, 1e-9));

      const sectionHero = TeiloTypography.sectionHero;
      expect(sectionHero.fontSize, 28);
      expect(sectionHero.height, 0.98);
      expect(hasVariation(sectionHero.fontVariations, 'wdth', 90), isTrue);

      const bigNumber = TeiloTypography.bigNumber;
      expect(bigNumber.fontSize, inInclusiveRange(24, 26));
      expect(bigNumber.height, inInclusiveRange(1.0, 1.05));
      expect(hasTabular(bigNumber.fontFeatures), isTrue);

      const rowAmount = TeiloTypography.rowAmount;
      expect(rowAmount.fontSize, inInclusiveRange(15, 16));
      expect(rowAmount.height, 1);
      expect(rowAmount.letterSpacing, closeTo(-0.02 * 16, 1e-9));
      expect(hasTabular(rowAmount.fontFeatures), isTrue);

      const rowTitle = TeiloTypography.rowTitle;
      expect(rowTitle.fontSize, 15.5);
      expect(rowTitle.fontWeight, FontWeight.w800);

      const titleSheet = TeiloTypography.titleSheet;
      expect(titleSheet.fontSize, 19);
      expect(titleSheet.height, 1);
      expect(hasVariation(titleSheet.fontVariations, 'wdth', 90), isTrue);

      const titleExpense = TeiloTypography.titleExpense;
      expect(titleExpense.fontFamily, 'Inter Tight');
      expect(titleExpense.fontSize, 22);
      expect(titleExpense.height, 1.12);
      expect(titleExpense.fontWeight, FontWeight.w700);
      expect(titleExpense.letterSpacing, closeTo(-0.03 * 22, 1e-9));
    });

    test('body, mono labels and CTA styles match the ramp', () {
      const body = TeiloTypography.body;
      expect(body.fontFamily, 'Inter Tight');
      expect(body.fontSize, inInclusiveRange(13, 14.5));
      expect(body.height, inInclusiveRange(1.4, 1.5));
      expect(body.fontWeight, FontWeight.w400);

      const lede = TeiloTypography.bodyLede;
      expect(lede.fontSize, inInclusiveRange(13.5, 14.5));
      expect(lede.letterSpacing, 0);
      expect(lede.color, TeiloColors.muted);

      const tileTitle = TeiloTypography.bodyTileTitle;
      expect(tileTitle.fontSize, inInclusiveRange(13, 13.5));
      expect(tileTitle.fontWeight, FontWeight.w600);
      expect(tileTitle.height, 1.2);

      const groupName = TeiloTypography.bodyGroupName;
      expect(groupName.fontSize, 15);
      expect(groupName.fontWeight, FontWeight.w700);
      expect(groupName.letterSpacing, closeTo(-0.02 * 15, 1e-9));

      const mono = TeiloTypography.labelMono;
      expect(mono.fontFamily, 'JetBrains Mono');
      expect(mono.fontSize, inInclusiveRange(9, 10));
      expect(mono.height, 1.3);
      expect(mono.fontWeight, FontWeight.w600);
      expect(mono.letterSpacing, closeTo(0.08 * mono.fontSize!, 1e-9));
      expect(mono.color, TeiloColors.muted);

      const monoSmall = TeiloTypography.labelMonoSmall;
      expect(monoSmall.fontFamily, 'JetBrains Mono');
      expect(monoSmall.fontSize, inInclusiveRange(8, 8.5));
      expect(monoSmall.height, 1.2);
      expect(monoSmall.fontWeight, FontWeight.w700);
      expect(
        monoSmall.letterSpacing,
        closeTo(0.08 * monoSmall.fontSize!, 1e-9),
      );
      expect(monoSmall.color, TeiloColors.faint);

      const cta = TeiloTypography.labelCta;
      expect(cta.fontFamily, 'JetBrains Mono');
      expect(cta.fontSize, inInclusiveRange(11, 11.5));
      expect(cta.height, 1);
      expect(cta.fontWeight, FontWeight.w800);
      expect(cta.letterSpacing, closeTo(0.10 * cta.fontSize!, 1e-9));
      expect(cta.color, TeiloColors.ink);

      const chip = TeiloTypography.labelAmountChip;
      expect(chip.fontFamily, 'Archivo');
      expect(chip.fontSize, 13);
      expect(chip.fontWeight, FontWeight.w800);
      expect(chip.letterSpacing, closeTo(-0.01 * 13, 1e-9));
      expect(hasTabular(chip.fontFeatures), isTrue);

      const onPaper = TeiloTypography.inkOnPaper;
      expect(onPaper.fontFamily, 'JetBrains Mono');
      expect(onPaper.fontSize, inInclusiveRange(9, 10));
      expect(onPaper.color, TeiloColors.ink72);
      expect(onPaper.letterSpacing, closeTo(0.07 * onPaper.fontSize!, 1e-9));
    });

    test('text theme wires bundled families into the ramp slots', () {
      const theme = TeiloTypography.textTheme;

      expect(theme.displayLarge, TeiloTypography.authLogo);
      expect(theme.displayMedium, TeiloTypography.heroAmount);
      expect(theme.displaySmall, TeiloTypography.amountBig);
      expect(theme.headlineLarge, TeiloTypography.amount);
      expect(theme.headlineMedium, TeiloTypography.title);
      expect(theme.headlineSmall, TeiloTypography.groupTitle);
      expect(theme.titleLarge, TeiloTypography.greet);
      expect(theme.titleMedium, TeiloTypography.titleSheet);
      expect(theme.titleSmall, TeiloTypography.titleExpense);
      expect(theme.bodyLarge, TeiloTypography.body);
      expect(theme.bodyMedium, TeiloTypography.bodyLede);
      expect(theme.bodySmall, TeiloTypography.bodySmall);
      expect(theme.labelLarge, TeiloTypography.labelCta);
      expect(theme.labelMedium, TeiloTypography.labelMono);
      expect(theme.labelSmall, TeiloTypography.labelMonoSmall);

      expect(theme.displayLarge?.fontFamily, 'Archivo');
      expect(theme.bodyMedium?.fontFamily, 'Inter Tight');
      expect(theme.labelMedium?.fontFamily, 'JetBrains Mono');
    });

    test('provides and applies the tabular figures helper', () {
      expect(hasTabular(TeiloTypography.tabularFigures), isTrue);
      final style = TeiloTypography.withTabularFigures(const TextStyle());
      expect(hasTabular(style.fontFeatures), isTrue);
    });
  });

  group('TeiloSpacing', () {
    test('scale is the exact 2 px base steps', () {
      expect(
        <double>[
          TeiloSpacing.x1,
          TeiloSpacing.x2,
          TeiloSpacing.x3,
          TeiloSpacing.x4,
          TeiloSpacing.x5,
          TeiloSpacing.x6,
          TeiloSpacing.x7,
          TeiloSpacing.x8,
          TeiloSpacing.x9,
          TeiloSpacing.x10,
          TeiloSpacing.x11,
          TeiloSpacing.x12,
          TeiloSpacing.x14,
          TeiloSpacing.x16,
          TeiloSpacing.x20,
          TeiloSpacing.x23,
          TeiloSpacing.x27,
          TeiloSpacing.x31,
        ],
        <double>[
          2,
          4,
          6,
          8,
          10,
          12,
          14,
          16,
          18,
          20,
          22,
          24,
          28,
          32,
          40,
          46,
          54,
          62,
        ],
      );
    });

    test('layout constants match the design source', () {
      expect(TeiloSpacing.screenHorizontal, 18);
      expect(TeiloSpacing.authHorizontal, 22);
      expect(TeiloSpacing.sheetHorizontal, 18);
      expect(TeiloSpacing.compactSheetHorizontal, 20);
      expect(TeiloSpacing.tileGap, 10);
      expect(TeiloSpacing.sectionHeaderTop, 26);
      expect(TeiloSpacing.sectionHeaderBottom, 10);
      expect(TeiloSpacing.sheetSectionHeaderTop, 18);
      expect(TeiloSpacing.sheetSectionHeaderBottom, 8);
      expect(TeiloSpacing.listRowVertical, 13);
      expect(TeiloSpacing.listRowHorizontal, 14);
      expect(TeiloSpacing.cardPaddingMin, 14);
      expect(TeiloSpacing.cardPaddingMax, 18);
      expect(TeiloSpacing.grid, 28);
      expect(TeiloSpacing.focusRing, 2);
      expect(TeiloSpacing.focusOffset, 2);
    });
  });

  group('TeiloRadii', () {
    test('match theme-tokens radii exactly', () {
      expect(TeiloRadii.xs, 6);
      expect(TeiloRadii.sm, 8);
      expect(TeiloRadii.md, 12);
      expect(TeiloRadii.key, 14);
      expect(TeiloRadii.lg, 16);
      expect(TeiloRadii.xl, 22);
      expect(TeiloRadii.xxl, 26);
      expect(TeiloRadii.sheet, 32);
      expect(TeiloRadii.sheetCompact, 38);
      expect(TeiloRadii.androidCompactSheet, 30);
      expect(TeiloRadii.sheetAndroid, 0);
      expect(TeiloRadii.pill, 999);
      expect(TeiloRadii.navIos, 999);
      expect(TeiloRadii.navAndroid, 28);
      expect(TeiloRadii.cta, 19);
      expect(TeiloRadii.avatar, 13);
      expect(TeiloRadii.avatarSmall, 9);
      expect(TeiloRadii.avatarLarge, 20);
      expect(TeiloRadii.groupTile, 15);
      expect(TeiloRadii.groupTileSmall, 11);
      expect(TeiloRadii.groupTileLarge, 20);
      expect(TeiloRadii.groupTileXl, 26);
      expect(TeiloRadii.categoryTile, 12);
      expect(TeiloRadii.categoryTileSmall, 8);
    });
  });

  group('TeiloSizes', () {
    test('reference device, controls and chrome match the spec', () {
      expect(TeiloSizes.deviceWidth, 390);
      expect(TeiloSizes.deviceHeight, 844);
      expect(TeiloSizes.safeContentTopIos, 62);
      expect(TeiloSizes.safeContentTopAndroid, 46);
      expect(TeiloSizes.minTouchTarget, 48);
      expect(TeiloSizes.key, 44);
      expect(TeiloSizes.keySmall, 34);
      expect(TeiloSizes.tallKey, 54);
      expect(TeiloSizes.ctaHeight, 58);
      expect(TeiloSizes.iconKey, 44);
      expect(TeiloSizes.fabIos, 62);
      expect(TeiloSizes.fabAndroid, 64);
      expect(TeiloSizes.fabIosRight, 18);
      expect(TeiloSizes.fabIosBottom, 32);
      expect(TeiloSizes.fabAndroidRight, 18);
      expect(TeiloSizes.fabAndroidBottom, 28);

      expect(TeiloSizes.iconSmall, 17);
      expect(TeiloSizes.iconRow, 20);
      expect(TeiloSizes.iconTab, 20);
      expect(TeiloSizes.iconFab, 24);

      expect(TeiloSizes.navIosHeight, 66);
      expect(TeiloSizes.navIosCondensedWidth, 236);
      expect(TeiloSizes.navIosCondensedHeight, 54);
      expect(TeiloSizes.navIosInset, 18);
      expect(TeiloSizes.navIosBottom, 28);
      expect(TeiloSizes.navAndroidHeight, 76);
      expect(TeiloSizes.navAndroidInset, 12);
      expect(TeiloSizes.navAndroidBottom, 22);
      expect(TeiloSizes.navHideScrollDownThreshold, 70);
      expect(TeiloSizes.navHideDeltaThreshold, 3);
      expect(TeiloSizes.navShowScrollUpThreshold, 3);
      expect(TeiloSizes.navShowAtTopThreshold, 40);
      expect(TeiloSizes.navCondenseScrollThreshold, 34);

      expect(TeiloSizes.sheetTopIos, 54);
      expect(TeiloSizes.sheetTopAndroid, 0);
      expect(TeiloSizes.sheetMaxWidth, 640);
      expect(TeiloSizes.sheetGrabberWidth, 40);
      expect(TeiloSizes.sheetGrabberHeight, 5);
      expect(TeiloSizes.hsheetInset, 8);
      expect(TeiloSizes.androidSheetPaddingTop, 34);
      expect(TeiloSizes.androidCompactPaddingBottom, 34);

      expect(TeiloSizes.dynamicIslandWidth, 122);
      expect(TeiloSizes.dynamicIslandHeight, 35);
      expect(TeiloSizes.dynamicIslandTop, 11);
      expect(TeiloSizes.dynamicIslandRadius, 20);
      expect(TeiloSizes.homeIndicatorWidth, 136);
      expect(TeiloSizes.homeIndicatorHeight, 5);
      expect(TeiloSizes.homeIndicatorBottom, 8);
      expect(TeiloSizes.punchHoleDiameter, 12);
      expect(TeiloSizes.punchHoleTop, 14);
      expect(TeiloSizes.gestureBarWidth, 108);
      expect(TeiloSizes.gestureBarHeight, 4);
      expect(TeiloSizes.gestureBarBottom, 8);

      expect(TeiloSizes.grid, 28);
      expect(TeiloSizes.glowExtent, 420);
      expect(TeiloSizes.glowBlur, 70);
      expect(TeiloSizes.focusRing, 2);
      expect(TeiloSizes.focusOffset, 2);

      expect(TeiloSizes.categoryTile, 38);
      expect(TeiloSizes.categoryTileSmall, 24);
      expect(TeiloSizes.groupTile, 48);
      expect(TeiloSizes.groupTileSmall, 34);
      expect(TeiloSizes.groupTileLarge, 64);
      expect(TeiloSizes.groupTileXl, 84);
      expect(TeiloSizes.avatar, 38);
      expect(TeiloSizes.avatarSmall, 26);
      expect(TeiloSizes.avatarLarge, 62);
      expect(TeiloSizes.avatarStackOverlap, 7);
      expect(TeiloSizes.avatarRing, 2);

      expect(TeiloSizes.splitBarHeight, 10);
      expect(TeiloSizes.splitBarGap, 3);
      expect(TeiloSizes.statBarHeight, 8);
      expect(TeiloSizes.laneTrackHeight, 2);
      expect(TeiloSizes.laneDot, 6);
      expect(TeiloSizes.laneDotCompact, 9);
      expect(TeiloSizes.flashBarWidth, 3);
    });
  });

  group('TeiloMotion', () {
    test('durations match theme-tokens values exactly', () {
      const expected = <String, Duration>{
        'press': Duration(milliseconds: 140),
        'quick': Duration(milliseconds: 160),
        'standard': Duration(milliseconds: 240),
        'emphasized': Duration(milliseconds: 300),
        'exit': Duration(milliseconds: 220),
        'stagger': Duration(milliseconds: 30),
        'laneStagger': Duration(milliseconds: 70),
        'laneDot': Duration(milliseconds: 1900),
        'bar': Duration(milliseconds: 800),
        'barGrowX': Duration(milliseconds: 850),
        'progress': Duration(milliseconds: 1450),
        'pop': Duration(milliseconds: 550),
        'count': Duration(milliseconds: 640),
        'flash': Duration(milliseconds: 1700),
        'pulse': Duration(milliseconds: 750),
        'sweep': Duration(milliseconds: 1000),
        'boot': Duration(milliseconds: 1500),
        'bootWipe': Duration(milliseconds: 750),
        'sheet': Duration(milliseconds: 600),
        'sheetClose': Duration(milliseconds: 340),
        'hsheet': Duration(milliseconds: 600),
        'hsheetClose': Duration(milliseconds: 320),
        'banner': Duration(milliseconds: 650),
        'bannerOut': Duration(milliseconds: 360),
        'check': Duration(milliseconds: 500),
        'checkDelay': Duration(milliseconds: 80),
        'routeIos': Duration(milliseconds: 500),
        'routeAndroid': Duration(milliseconds: 340),
        'splitBar': Duration(milliseconds: 550),
        'contentIos': Duration(milliseconds: 600),
        'contentAndroid': Duration(milliseconds: 420),
        'scrim': Duration(milliseconds: 450),
        'sheetAndroid': Duration(milliseconds: 380),
        'sheetAndroidClose': Duration(milliseconds: 260),
        'hsheetAndroid': Duration(milliseconds: 400),
        'navHide': Duration(milliseconds: 400),
      };
      final actual = <String, Duration>{
        'press': TeiloMotion.press,
        'quick': TeiloMotion.quick,
        'standard': TeiloMotion.standard,
        'emphasized': TeiloMotion.emphasized,
        'exit': TeiloMotion.exit,
        'stagger': TeiloMotion.stagger,
        'laneStagger': TeiloMotion.laneStagger,
        'laneDot': TeiloMotion.laneDot,
        'bar': TeiloMotion.bar,
        'barGrowX': TeiloMotion.barGrowX,
        'progress': TeiloMotion.progress,
        'pop': TeiloMotion.pop,
        'count': TeiloMotion.count,
        'flash': TeiloMotion.flash,
        'pulse': TeiloMotion.pulse,
        'sweep': TeiloMotion.sweep,
        'boot': TeiloMotion.boot,
        'bootWipe': TeiloMotion.bootWipe,
        'sheet': TeiloMotion.sheet,
        'sheetClose': TeiloMotion.sheetClose,
        'hsheet': TeiloMotion.hsheet,
        'hsheetClose': TeiloMotion.hsheetClose,
        'banner': TeiloMotion.banner,
        'bannerOut': TeiloMotion.bannerOut,
        'check': TeiloMotion.check,
        'checkDelay': TeiloMotion.checkDelay,
        'routeIos': TeiloMotion.routeIos,
        'routeAndroid': TeiloMotion.routeAndroid,
        'splitBar': TeiloMotion.splitBar,
        'contentIos': TeiloMotion.contentIos,
        'contentAndroid': TeiloMotion.contentAndroid,
        'scrim': TeiloMotion.scrim,
        'sheetAndroid': TeiloMotion.sheetAndroid,
        'sheetAndroidClose': TeiloMotion.sheetAndroidClose,
        'hsheetAndroid': TeiloMotion.hsheetAndroid,
        'navHide': TeiloMotion.navHide,
      };

      expect(actual, expected);
      expect(actual.keys.toSet(), expected.keys.toSet());
      expect(TeiloMotion.maxStaggerIndex, 8);
    });

    test('curves match the cubic-bezier tokens', () {
      expect(
        TeiloMotion.easeStandard,
        isA<Cubic>()
            .having((cubic) => cubic.a, 'a', 0.22)
            .having((cubic) => cubic.b, 'b', 0.9)
            .having((cubic) => cubic.c, 'c', 0.24)
            .having((cubic) => cubic.d, 'd', 1),
      );
      expect(
        TeiloMotion.spring,
        isA<Cubic>()
            .having((cubic) => cubic.a, 'a', 0.34)
            .having((cubic) => cubic.b, 'b', 1.42)
            .having((cubic) => cubic.c, 'c', 0.5)
            .having((cubic) => cubic.d, 'd', 1),
      );
      expect(
        TeiloMotion.emphasizedCurve,
        isA<Cubic>()
            .having((cubic) => cubic.a, 'a', 0.2)
            .having((cubic) => cubic.b, 'b', 0)
            .having((cubic) => cubic.c, 'c', 0)
            .having((cubic) => cubic.d, 'd', 1),
      );
      expect(
        TeiloMotion.easeEnter,
        isA<Cubic>()
            .having((cubic) => cubic.a, 'a', 0.2)
            .having((cubic) => cubic.b, 'b', 0)
            .having((cubic) => cubic.c, 'c', 0)
            .having((cubic) => cubic.d, 'd', 1),
      );
      expect(TeiloMotion.countCurve, Curves.easeOutCubic);
    });

    test('spring description maps mass 1, stiffness 420, ratio 1.05', () {
      final spring = TeiloMotion.springDescription;
      expect(spring.mass, 1);
      expect(spring.stiffness, 420);
      expect(spring.damping, closeTo(2.1 * _sqrt(420), 1e-9));
      final ratio =
          spring.damping / (2 * _sqrt(spring.mass * spring.stiffness));
      expect(ratio, closeTo(1.05, 1e-9));
    });

    testWidgets('resolve returns full motion tokens by default', (
      tester,
    ) async {
      late TeiloMotionData resolved;
      await pumpTeilo(
        tester,
        Builder(
          builder: (context) {
            resolved = TeiloMotion.resolve(context);
            return const SizedBox.shrink();
          },
        ),
      );

      expect(resolved.routeIos, TeiloMotion.routeIos);
      expect(resolved.press, TeiloMotion.press);
      expect(resolved.barGrowX, TeiloMotion.barGrowX);
      expect(resolved.progress, TeiloMotion.progress);
      expect(resolved.springCurve, TeiloMotion.spring);
      expect(resolved.pageCurve, TeiloMotion.easeStandard);
      expect(resolved.reducedMotion, isFalse);
    });

    testWidgets('resolve collapses durations and curves under reduced motion', (
      tester,
    ) async {
      late TeiloMotionData resolved;
      await pumpTeilo(
        tester,
        Builder(
          builder: (context) {
            resolved = TeiloMotion.resolve(context);
            return const SizedBox.shrink();
          },
        ),
        reducedMotion: true,
      );

      expect(resolved.reducedMotion, isTrue);
      expect(resolved.routeIos, Duration.zero);
      expect(resolved.routeAndroid, Duration.zero);
      expect(resolved.press, Duration.zero);
      expect(resolved.stagger, Duration.zero);
      expect(resolved.sheet, Duration.zero);
      expect(resolved.barGrowX, Duration.zero);
      expect(resolved.progress, Duration.zero);
      expect(resolved.pageCurve, Curves.linear);
      expect(resolved.easeStandard, Curves.linear);
      expect(resolved.springCurve, Curves.linear);
      expect(resolved.emphasizedCurve, Curves.linear);
      expect(resolved.easeEnter, Curves.linear);
      expect(resolved.countCurve, Curves.linear);
    });
  });

  group('TeiloGlass', () {
    test('defines the four glass styles', () {
      expect(GlassStyle.values, <GlassStyle>[
        GlassStyle.liquid,
        GlassStyle.tinted,
        GlassStyle.solid,
        GlassStyle.contrast,
      ]);
    });

    test('liquid recipe matches gradients, blur and rims', () {
      expect(TeiloGlass.blurSigma, 24);
      expect(TeiloGlass.saturation, 1.9);
      expect(TeiloGlass.brightness, 1.06);

      const gradient = TeiloGlass.liquidGradient;
      expect(gradient.begin, Alignment.topCenter);
      expect(gradient.end, Alignment.bottomCenter);
      expect(gradient.colors, const <Color>[
        Color.fromRGBO(255, 255, 255, 0.25),
        Color.fromRGBO(255, 255, 255, 0.12),
        Color.fromRGBO(255, 255, 255, 0.08),
      ]);
      expect(gradient.stops, const <double>[0, 0.46, 1]);
      expect(
        TeiloGlass.liquidHighlight,
        const Color.fromRGBO(255, 255, 255, 0.58),
      );
      expect(TeiloGlass.liquidRimDark, const Color.fromRGBO(0, 0, 0, 0.52));
      expect(
        TeiloGlass.liquidRimLight,
        const Color.fromRGBO(255, 255, 255, 0.15),
      );
      expect(TeiloGlass.liquidSpecular.colors.first.a, closeTo(0.3, 1e-9));

      final decoration = TeiloGlass.liquidDecoration();
      expect(decoration.gradient, gradient);
      expect(decoration.boxShadow, TeiloGlass.liquidShadows);
      expect(decoration.boxShadow, hasLength(3));
    });

    test('tinted, solid and contrast recipes match the spec', () {
      expect(TeiloGlass.tintedColor, const Color.fromRGBO(30, 32, 38, 0.9));
      expect(TeiloGlass.solidColor, const Color(0xFF1E2128));
      expect(TeiloGlass.contrastColor, const Color(0xFF16181D));

      expect(
        TeiloGlass.decorationFor(GlassStyle.tinted).color,
        TeiloGlass.tintedColor,
      );
      expect(
        TeiloGlass.decorationFor(GlassStyle.solid).color,
        TeiloGlass.solidColor,
      );
      final contrast = TeiloGlass.decorationFor(GlassStyle.contrast);
      expect(contrast.color, TeiloGlass.contrastColor);
      expect((contrast.border! as Border).top.width, 1.5);
      expect((contrast.border! as Border).top.color, TeiloColors.paper);

      expect(TeiloGlass.blurSigmaFor(GlassStyle.liquid), 24);
      expect(TeiloGlass.blurSigmaFor(GlassStyle.tinted), 24);
      expect(TeiloGlass.blurSigmaFor(GlassStyle.solid), 0);
      expect(TeiloGlass.blurSigmaFor(GlassStyle.contrast), 0);
    });

    test('signal tint gradient and stage shades match the spec', () {
      const gradient = TeiloGlass.signalTintGradient;
      expect(gradient.begin, Alignment.topCenter);
      expect(gradient.end, Alignment.bottomCenter);
      expect(gradient.colors, const <Color>[
        Color.fromRGBO(255, 150, 96, 0.96),
        Color.fromRGBO(255, 106, 43, 0.86),
        Color.fromRGBO(236, 84, 22, 0.9),
      ]);
      expect(gradient.stops, const <double>[0, 0.5, 1]);
      expect(TeiloGlass.stageShadeIos, 0.6);
      expect(TeiloGlass.stageShadeAndroid, 0.62);
      expect(
        TeiloGlass.decorationFor(GlassStyle.liquid).gradient,
        TeiloGlass.liquidGradient,
      );
    });
  });

  group('TeiloShadows', () {
    test('CTA and sheet elevation shadows match the design source', () {
      const cta = TeiloShadows.cta;
      expect(cta.color, const Color.fromRGBO(255, 106, 43, 0.9));
      expect(cta.offset, const Offset(0, 16));
      expect(cta.blurRadius, 30);
      expect(cta.spreadRadius, -16);

      const full = TeiloShadows.sheetFull;
      expect(full.color, const Color.fromRGBO(0, 0, 0, 0.55));
      expect(full.offset, const Offset(0, -24));
      expect(full.blurRadius, 60);
      expect(full.spreadRadius, 0);

      const compact = TeiloShadows.sheetCompact;
      expect(compact.color, const Color.fromRGBO(0, 0, 0, 0.5));
      expect(compact.offset, const Offset(0, -20));
      expect(compact.blurRadius, 60);
      expect(compact.spreadRadius, 0);
    });
  });

  group('TeiloIcons', () {
    test('curated group glyphs resolve to non-null Lucide icons', () {
      const keys = <String>[
        'plane',
        'home',
        'food',
        'gift',
        'mountain',
        'briefcase',
        'heart',
        'sparkles',
      ];
      expect(TeiloIcons.groupGlyphs.keys.toSet(), keys.toSet());
      expect(TeiloIcons.groupGlyphKeys, keys);
      for (final key in keys) {
        final glyph = TeiloIcons.groupGlyphs[key];
        expect(glyph, isNotNull, reason: 'missing glyph $key');
        expect(glyph!.fontFamily, 'Lucide');
      }
    });

    test('category tone map covers the 12 fixed categories', () {
      expect(TeiloIcons.categoryTones, const <String, TeiloTone>{
        'GN': TeiloTone.code,
        'FD': TeiloTone.sig,
        'GR': TeiloTone.paper,
        'TR': TeiloTone.acid,
        'LD': TeiloTone.code,
        'EN': TeiloTone.rose,
        'SH': TeiloTone.paper,
        'UT': TeiloTone.acid,
        'HE': TeiloTone.rose,
        'TV': TeiloTone.sig,
        'FE': TeiloTone.rose,
        'OT': TeiloTone.code,
      });
      expect(TeiloIcons.categoryTones, hasLength(12));
      expect(TeiloIcons.categories, hasLength(12));
      expect(
        TeiloIcons.categories.map((category) => category.code).toSet(),
        TeiloIcons.categoryTones.keys.toSet(),
      );
      for (final category in TeiloIcons.categories) {
        expect(category.tone, TeiloIcons.categoryTones[category.code]);
        expect(category.icon, isNotNull);
        expect(category.icon.fontFamily, 'Lucide');
      }
    });

    test('avatar tones list the five deterministic tones', () {
      expect(TeiloIcons.avatarTones, const <TeiloTone>[
        TeiloTone.sig,
        TeiloTone.paper,
        TeiloTone.acid,
        TeiloTone.rose,
        TeiloTone.dim,
      ]);
    });
  });
}

double _sqrt(double value) {
  var guess = value / 2;
  for (var i = 0; i < 30; i++) {
    guess = (guess + value / guess) / 2;
  }
  return guess;
}
