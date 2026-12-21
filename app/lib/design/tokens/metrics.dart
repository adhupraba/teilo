/// Derived component alpha/opacity tokens.
///
/// Every translucent colour derivation and opacity value used by shared
/// components comes from here instead of an inline numeric literal.
abstract final class TeiloAlphas {
  /// Fully transparent (`alpha = 0`).
  static const double none = 0;

  /// Fully opaque (`alpha = 1`).
  static const double full = 1;

  /// 10 % paper tint used on dark surfaces.
  static const double paperTint = 0.1;

  /// 30 % paper border used on dark surfaces.
  static const double paperBorder = 0.3;

  /// 12 % ink/paper tint used for shimmer highlights.
  static const double inkTint = 0.12;

  /// 76 % paper text for inactive iOS tabs.
  static const double paperNavInactive = 0.76;

  /// 78 % paper text for inactive Android tabs.
  static const double paperNavInactiveAndroid = 0.78;

  /// 16 % paper border on the iOS selected lens.
  static const double lensBorder = 0.16;

  /// 92 % paper body text in banners.
  static const double bannerBody = 0.92;

  /// Strong shadow tint (signal CTA and segment thumb).
  static const double shadowStrong = 0.9;

  /// Medium shadow tint (acid/rose CTA shadows).
  static const double shadowMedium = 0.8;

  /// 55 % signal border for syncing pills.
  static const double borderSyncing = 0.55;

  /// 45 % soft signal border for retrying pills.
  static const double borderSoft = 0.45;

  /// 45 % rose border for offline pills.
  static const double borderOffline = 0.45;

  /// 20 % halo around status dots.
  static const double halo = 0.2;

  /// Busy CTA label opacity.
  static const double busy = 0.72;

  /// Read-only field opacity.
  static const double readOnly = 0.72;

  /// Disabled row opacity (for example blocked danger actions).
  static const double disabledRow = 0.42;

  /// Midpoint opacity for pulsing dots.
  static const double pulseOpacity = 0.5;

  /// Opacity of a settled group's tile on Groups home.
  static const double settledTile = 0.55;

  /// Ink border opacity for inverted code tiles on the signal hero.
  static const double inkBorder = 0.25;

  /// Ink border opacity for the decorative ring on the signal hero.
  static const double heroRing = 0.22;

  /// Ink divider opacity on the signal hero.
  static const double heroDivider = 0.2;

  /// Graphite overlay opacity for full-screen recording confirmation.
  static const double overlayStrong = 0.9;
}

/// Geometry, transform and motion-shape tokens for shared components.
abstract final class TeiloComponentMetrics {
  /// Default interactive press scale.
  static const double pressedScaleDefault = 0.96;

  /// Tile press scale.
  static const double pressedScaleTile = 0.985;

  /// Search clear button press scale.
  static const double pressedScaleSearch = 0.92;

  /// Checkbox press scale.
  static const double pressedScaleCheckbox = 0.92;

  /// Segmented option press scale.
  static const double pressedScaleSegmented = 0.97;

  /// Keypad key press scale.
  static const double pressedScaleKeypad = 0.95;

  /// CTA press scale.
  static const double pressedScaleCta = 0.985;

  /// Text button press scale.
  static const double pressedScaleTextButton = 0.985;

  /// Banner press scale.
  static const double pressedScaleBanner = 0.98;

  /// Notice action press scale.
  static const double pressedScaleNotice = 0.95;

  /// iOS nav tab press scale.
  static const double pressedScaleIosNav = 0.93;

  /// Android Kern bar tab press scale.
  static const double pressedScaleAndroidNav = 0.95;

  /// Stepper button press scale.
  static const double pressedScaleStepper = 0.92;

  /// Toggle track width.
  static const double toggleTrackWidth = 50;

  /// Toggle track height.
  static const double toggleTrackHeight = 30;

  /// Toggle knob diameter.
  static const double toggleKnob = 22;

  /// Toggle knob travel distance when on.
  static const double toggleKnobTravel = 20;

  /// Toggle knob top/left inset.
  static const double toggleKnobInset = 3;

  /// Checkbox square extent.
  static const double checkboxSize = 22;

  /// Checkbox check icon extent.
  static const double checkboxCheckSize = 12;

  /// Checkbox border stroke width.
  static const double checkboxBorderWidth = 1.5;

  /// Checkbox unchecked inner scale.
  static const double checkboxUncheckedScale = 0.4;

  /// Status dot diameter.
  static const double dotSize = 7;

  /// Status dot halo spread radius.
  static const double dotHaloSpread = 3;

  /// Sync pill height.
  static const double pillHeight = 38;

  /// Sync pill horizontal padding.
  static const double pillPaddingHorizontal = 13;

  /// Pulse animation minimum scale.
  static const double pulseScale = 0.55;

  /// Balance chip height.
  static const double chipHeight = 24;

  /// Balance chip horizontal padding.
  static const double chipPaddingHorizontal = 9;

  /// Notice toast horizontal left padding.
  static const double noticePaddingLeft = 14;

  /// Notice toast top padding.
  static const double noticePaddingTop = 6;

  /// Notice toast right padding.
  static const double noticePaddingRight = 8;

  /// Notice toast bottom padding.
  static const double noticePaddingBottom = 6;

  /// Notice toast shadow vertical offset.
  static const double noticeShadowOffsetY = 18;

  /// Notice toast shadow blur radius.
  static const double noticeShadowBlur = 40;

  /// Notice toast shadow spread radius.
  static const double noticeShadowSpread = -18;

  /// Notice entrance vertical slide fraction.
  static const double noticeSlideOffset = -0.25;

  /// Notice entrance initial scale.
  static const double noticeScaleFrom = 0.94;

  /// Segmented thumb shadow vertical offset.
  static const double segmentedThumbShadowOffsetY = 8;

  /// Segmented thumb shadow blur radius.
  static const double segmentedThumbShadowBlur = 18;

  /// Segmented thumb shadow spread radius.
  static const double segmentedThumbShadowSpread = -10;

  /// Keypad key height.
  static const double keypadKeyHeight = 52;

  /// Keypad row gap.
  static const double keypadRowGap = 6;

  /// Keypad key horizontal separation.
  static const double keypadKeySeparation = 3;

  /// Keypad caret height.
  static const double keypadCaretHeight = 32;

  /// Keypad panel horizontal padding.
  static const double keypadPanelPaddingHorizontal = 8;

  /// Keypad panel top padding.
  static const double keypadPanelPaddingTop = 10;

  /// Keypad panel bottom padding.
  static const double keypadPanelPaddingBottom = 24;

  /// CTA saved-check icon extent.
  static const double ctaIconSize = 18;

  /// CTA saved-check stroke width.
  static const double ctaCheckStroke = 2.4;

  /// CTA horizontal padding.
  static const double ctaPaddingHorizontal = 16;

  /// CTA vertical padding.
  static const double ctaPaddingVertical = 8;

  /// Quiet text button visual height.
  static const double textButtonQuietHeight = 36;

  /// Standard text button visual height.
  static const double textButtonHeight = 44;

  /// Field horizontal padding.
  static const double fieldPaddingHorizontal = 14;

  /// Field top padding.
  static const double fieldPaddingTop = 10;

  /// Field bottom padding.
  static const double fieldPaddingBottom = 12;

  /// Avatar/tile inset factor of the square extent.
  static const double tileInsetFactor = 0.12;

  /// Group tile default icon factor.
  static const double groupTileIconFactor = 51 / 110;

  /// Group tile large icon factor.
  static const double groupTileIconFactorLarge = 0.5;

  /// Stepper value minimum width.
  static const double stepperValueMinWidth = 58;

  /// Banner horizontal padding.
  static const double bannerPaddingHorizontal = 14;

  /// Banner vertical padding.
  static const double bannerPaddingVertical = 12;

  /// Banner entrance vertical slide fraction.
  static const double bannerSlideOffset = -0.3;

  /// Banner entrance initial scale.
  static const double bannerScaleFrom = 0.9;

  /// Banner exit slide fraction.
  static const double bannerExitSlideOffset = -1.3;

  /// Banner exit initial scale target.
  static const double bannerExitScale = 0.92;

  /// Maximum height fraction of the screen used by compact sheets.
  static const double compactSheetMaxHeightFraction = 0.78;

  /// iOS nav normal capsule inner inset.
  static const double iosNavInset = 6;

  /// iOS nav condensed inner inset.
  static const double iosNavCondensedInset = 5;

  /// iOS nav label/icon gap.
  static const double iosNavLabelGap = 3;

  /// Android Kern bar inner padding.
  static const double androidBarPadding = 7;

  /// Android tab content height.
  static const double androidTabHeight = 62;

  /// Android selected pill width.
  static const double androidPillWidth = 64;

  /// Android selected pill height.
  static const double androidPillHeight = 32;

  /// Android selected pill scale when unselected.
  static const double androidPillUnselectedScale = 0.3;

  /// Android icon/label gap.
  static const double androidLabelGap = 5;

  /// Android hidden slide offset fraction.
  static const double androidHiddenSlide = 1.4;

  /// iOS sheet entrance slide fraction.
  static const double sheetIosSlideOffset = 1.05;

  /// Android full sheet entrance slide fraction.
  static const double sheetAndroidSlideOffset = 0.06;

  /// iOS compact sheet entrance slide fraction.
  static const double hsheetIosSlideOffset = 1.05;

  /// Android compact sheet entrance slide fraction.
  static const double hsheetAndroidSlideOffset = 0.08;

  /// Skeleton shimmer band width factor.
  static const double skeletonShimmerWidthFactor = 0.55;

  /// Skeleton reduced-motion static shimmer width factor.
  static const double skeletonReducedWidthFactor = 0.6;

  /// Skeleton shimmer alignment start.
  static const double skeletonShimmerOrigin = -1.6;

  /// Skeleton shimmer alignment span.
  static const double skeletonShimmerSpan = 3.2;

  /// Skeleton gradient color stops.
  static const List<double> skeletonShimmerStops = <double>[0.25, 0.5, 0.75];

  /// Colour swatch selected border stroke width.
  static const double colourSwatchBorderWidth = 2;

  /// Selected colour swatch scale.
  static const double colourSwatchSelectedScale = 1.07;
}
