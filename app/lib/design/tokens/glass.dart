import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/tokens/radii.dart';
import 'package:teilo/design/tokens/teilo_colors.dart';

/// Glass recipes from `theme-tokens.md` §1.5.
enum GlassStyle {
  /// Default Liquid Glass chrome.
  liquid,

  /// System transparency-slider tinted position.
  tinted,

  /// Reduce Transparency / fallback solid surface.
  solid,

  /// Increase Contrast surface with a paper outline.
  contrast,
}

/// Kern Glass recipe builders and constants.
abstract final class TeiloGlass {
  /// Backdrop blur sigma for liquid glass.
  static const double blurSigma = 24;

  /// Backdrop saturation multiplier for liquid glass.
  static const double saturation = 1.9;

  /// Backdrop brightness multiplier for liquid glass.
  static const double brightness = 1.06;

  /// Liquid glass vertical tint gradient.
  static const LinearGradient liquidGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: <Color>[
      Color.fromRGBO(255, 255, 255, 0.25),
      Color.fromRGBO(255, 255, 255, 0.12),
      Color.fromRGBO(255, 255, 255, 0.08),
    ],
    stops: <double>[0, 0.46, 1],
  );

  /// Inset top highlight on liquid glass.
  static const Color liquidHighlight = Color.fromRGBO(255, 255, 255, 0.58);

  /// Dark outer rim on liquid glass.
  static const Color liquidRimDark = Color.fromRGBO(0, 0, 0, 0.52);

  /// Light inner rim on liquid glass.
  static const Color liquidRimLight = Color.fromRGBO(255, 255, 255, 0.15);

  /// Radial top-left specular highlight on liquid glass.
  static const RadialGradient liquidSpecular = RadialGradient(
    center: Alignment(-0.7, -0.8),
    radius: 0.9,
    colors: <Color>[
      Color.fromRGBO(255, 255, 255, 0.3),
      Color.fromRGBO(255, 255, 255, 0),
    ],
  );

  /// Liquid glass drop shadow.
  static const Color liquidDropShadow = Color.fromRGBO(0, 0, 0, 0.8);

  /// Liquid glass outlines and soft drop shadow.
  static const List<BoxShadow> liquidShadows = <BoxShadow>[
    BoxShadow(color: liquidRimDark, spreadRadius: 1),
    BoxShadow(color: liquidRimLight, spreadRadius: 1.6),
    BoxShadow(
      color: liquidDropShadow,
      offset: Offset(0, 24),
      blurRadius: 46,
      spreadRadius: -18,
    ),
  ];

  /// Tinted glass surface fill.
  static const Color tintedColor = Color.fromRGBO(30, 32, 38, 0.9);

  /// Solid fallback surface fill.
  static const Color solidColor = Color(0xFF1E2128);

  /// Increase Contrast surface fill.
  static const Color contrastColor = Color(0xFF16181D);

  /// Increase Contrast outline colour.
  static const Color contrastOutline = TeiloColors.paper;

  /// Increase Contrast outline width.
  static const double contrastOutlineWidth = 1.5;

  /// Signal tint gradient for the FAB and primary glass keys.
  static const LinearGradient signalTintGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: <Color>[
      Color.fromRGBO(255, 150, 96, 0.96),
      Color.fromRGBO(255, 106, 43, 0.86),
      Color.fromRGBO(236, 84, 22, 0.9),
    ],
    stops: <double>[0, 0.5, 1],
  );

  /// iOS stage dim factor behind a modal sheet.
  static const double stageShadeIos = 0.6;

  /// Android stage dim factor behind a modal sheet.
  static const double stageShadeAndroid = 0.62;

  /// Returns the backdrop blur sigma for [style].
  ///
  /// Liquid and tinted glass blur the backdrop; solid and contrast do not.
  static double blurSigmaFor(GlassStyle style) {
    return switch (style) {
      GlassStyle.liquid || GlassStyle.tinted => blurSigma,
      GlassStyle.solid || GlassStyle.contrast => 0,
    };
  }

  /// Builds the decoration for [style], optionally with [borderRadius].
  static BoxDecoration decorationFor(
    GlassStyle style, {
    BorderRadius borderRadius = const BorderRadius.all(
      Radius.circular(TeiloRadii.xl),
    ),
  }) {
    return switch (style) {
      GlassStyle.liquid => liquidDecoration(borderRadius: borderRadius),
      GlassStyle.tinted => tintedDecoration(borderRadius: borderRadius),
      GlassStyle.solid => solidDecoration(borderRadius: borderRadius),
      GlassStyle.contrast => contrastDecoration(borderRadius: borderRadius),
    };
  }

  /// Liquid Glass decoration: gradient, dark/light rims and soft drop shadow.
  static BoxDecoration liquidDecoration({
    BorderRadius borderRadius = const BorderRadius.all(
      Radius.circular(TeiloRadii.xl),
    ),
  }) {
    return BoxDecoration(
      borderRadius: borderRadius,
      gradient: liquidGradient,
      border: Border.all(color: liquidRimDark),
      boxShadow: liquidShadows,
    );
  }

  /// Tinted glass decoration.
  static BoxDecoration tintedDecoration({
    BorderRadius borderRadius = const BorderRadius.all(
      Radius.circular(TeiloRadii.xl),
    ),
  }) {
    return BoxDecoration(borderRadius: borderRadius, color: tintedColor);
  }

  /// Solid fallback decoration without blur or specular highlight.
  static BoxDecoration solidDecoration({
    BorderRadius borderRadius = const BorderRadius.all(
      Radius.circular(TeiloRadii.xl),
    ),
  }) {
    return BoxDecoration(borderRadius: borderRadius, color: solidColor);
  }

  /// Increase Contrast decoration with a 1.5 px paper outline.
  static BoxDecoration contrastDecoration({
    BorderRadius borderRadius = const BorderRadius.all(
      Radius.circular(TeiloRadii.xl),
    ),
  }) {
    return BoxDecoration(
      borderRadius: borderRadius,
      color: contrastColor,
      border: Border.all(color: contrastOutline, width: contrastOutlineWidth),
    );
  }

  /// Signal tint decoration for FAB and primary glass keys.
  static BoxDecoration signalTintDecoration({
    BorderRadius borderRadius = const BorderRadius.all(
      Radius.circular(TeiloRadii.xl),
    ),
  }) {
    return BoxDecoration(
      borderRadius: borderRadius,
      gradient: signalTintGradient,
    );
  }
}

/// Elevation shadow tokens for the primary CTA and modal sheets.
abstract final class TeiloShadows {
  /// Primary CTA shadow: `0 16px 30px -16px rgba(255,106,43,.9)`.
  static const BoxShadow cta = BoxShadow(
    color: TeiloColors.ctaShadow,
    offset: Offset(0, 16),
    blurRadius: 30,
    spreadRadius: -16,
  );

  /// Full modal sheet elevation: `0 -24px 60px rgba(0,0,0,.55)`.
  static const BoxShadow sheetFull = BoxShadow(
    color: TeiloColors.sheetShadow,
    offset: Offset(0, -24),
    blurRadius: 60,
  );

  /// Compact bottom sheet elevation: `0 -20px 60px rgba(0,0,0,.5)`.
  static const BoxShadow sheetCompact = BoxShadow(
    color: TeiloColors.sheetShadowCompact,
    offset: Offset(0, -20),
    blurRadius: 60,
  );
}
