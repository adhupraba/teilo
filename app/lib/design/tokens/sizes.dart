/// Kern Glass layout, control and device-chrome sizes.
abstract final class TeiloSizes {
  /// Reference frame width in logical pixels.
  static const double deviceWidth = 390;

  /// Reference frame height in logical pixels.
  static const double deviceHeight = 844;

  /// Top safe content start on iOS (status bar/system chrome included).
  static const double safeContentTopIos = 62;

  /// Top safe content start on Android (status bar/system chrome included).
  static const double safeContentTopAndroid = 46;

  /// Minimum touch target in dp.
  static const double minTouchTarget = 48;

  /// Default visual key size.
  static const double key = 44;

  /// Compact visual key size.
  static const double keySmall = 34;

  /// Tall key size.
  static const double tallKey = 54;

  /// Primary CTA height.
  static const double ctaHeight = 58;

  /// System back / icon key hit area.
  static const double iconKey = 44;

  /// iOS FAB diameter.
  static const double fabIos = 62;

  /// iOS FAB right inset.
  static const double fabIosRight = 18;

  /// iOS FAB bottom inset.
  static const double fabIosBottom = 32;

  /// Android FAB size.
  static const double fabAndroid = 64;

  /// Android FAB right inset.
  static const double fabAndroidRight = 18;

  /// Android FAB bottom inset.
  static const double fabAndroidBottom = 28;

  /// Small key icon size.
  static const double iconSmall = 17;

  /// Row and list icon size.
  static const double iconRow = 20;

  /// Tab icon size.
  static const double iconTab = 20;

  /// FAB and keypad delete icon size.
  static const double iconFab = 24;

  /// iOS floating nav capsule height.
  static const double navIosHeight = 66;

  /// Condensed iOS nav capsule width.
  static const double navIosCondensedWidth = 236;

  /// Condensed iOS nav capsule height.
  static const double navIosCondensedHeight = 54;

  /// Bottom nav horizontal inset.
  static const double navIosInset = 18;

  /// iOS bottom nav bottom inset.
  static const double navIosBottom = 28;

  /// Android Kern bar height.
  static const double navAndroidHeight = 76;

  /// Android Kern bar horizontal inset.
  static const double navAndroidInset = 12;

  /// Android Kern bar bottom inset.
  static const double navAndroidBottom = 22;

  /// iOS foreground in-app banner top offset below the status bar.
  static const double bannerTopIos = 56;

  /// Android foreground in-app banner top offset below the status bar.
  static const double bannerTopAndroid = 42;

  /// Android nav hide scroll-down distance threshold.
  static const double navHideScrollDownThreshold = 70;

  /// Android nav hide scroll delta threshold.
  static const double navHideDeltaThreshold = 3;

  /// Android nav show scroll-up delta threshold.
  static const double navShowScrollUpThreshold = 3;

  /// Android nav show at-top threshold.
  static const double navShowAtTopThreshold = 40;

  /// iOS nav condense scroll-down threshold.
  static const double navCondenseScrollThreshold = 34;

  /// iOS full sheet top inset.
  static const double sheetTopIos = 54;

  /// Android full sheet top inset (full height).
  static const double sheetTopAndroid = 0;

  /// Maximum sheet width on wider screens.
  static const double sheetMaxWidth = 640;

  /// Sheet grabber width.
  static const double sheetGrabberWidth = 40;

  /// Sheet grabber height.
  static const double sheetGrabberHeight = 5;

  /// Compact sheet inset on iOS.
  static const double hsheetInset = 8;

  /// Android full sheet top padding.
  static const double androidSheetPaddingTop = 34;

  /// Android compact sheet bottom padding.
  static const double androidCompactPaddingBottom = 34;

  /// Dynamic Island width.
  static const double dynamicIslandWidth = 122;

  /// Dynamic Island height.
  static const double dynamicIslandHeight = 35;

  /// Dynamic Island top inset.
  static const double dynamicIslandTop = 11;

  /// Dynamic Island corner radius.
  static const double dynamicIslandRadius = 20;

  /// Home indicator width.
  static const double homeIndicatorWidth = 136;

  /// Home indicator height.
  static const double homeIndicatorHeight = 5;

  /// Home indicator bottom inset.
  static const double homeIndicatorBottom = 8;

  /// Android punch-hole diameter.
  static const double punchHoleDiameter = 12;

  /// Android punch-hole top inset.
  static const double punchHoleTop = 14;

  /// Android gesture bar width.
  static const double gestureBarWidth = 108;

  /// Android gesture bar height.
  static const double gestureBarHeight = 4;

  /// Android gesture bar bottom inset.
  static const double gestureBarBottom = 8;

  /// Blueprint grid cell size behind content.
  static const double grid = 28;

  /// Ambient glow extent.
  static const double glowExtent = 420;

  /// Ambient glow blur radius.
  static const double glowBlur = 70;

  /// Focus ring stroke width.
  static const double focusRing = 2;

  /// Focus ring offset.
  static const double focusOffset = 2;

  /// Category code tile size.
  static const double categoryTile = 38;

  /// Small category code tile size.
  static const double categoryTileSmall = 24;

  /// Default group tile size.
  static const double groupTile = 48;

  /// Small group tile size.
  static const double groupTileSmall = 34;

  /// Large group tile size.
  static const double groupTileLarge = 64;

  /// Extra-large group tile size.
  static const double groupTileXl = 84;

  /// Default avatar size.
  static const double avatar = 38;

  /// Small avatar size.
  static const double avatarSmall = 26;

  /// Large avatar size.
  static const double avatarLarge = 62;

  /// Avatar stack overlap.
  static const double avatarStackOverlap = 7;

  /// Avatar stack ring width.
  static const double avatarRing = 2;

  /// Bottom body padding added while the add-expense keypad is open.
  static const double keypadOpenBodyPadding = 330;

  /// Minimum height of a payer or split participant row.
  static const double expenseListRowMinHeight = 56;

  /// Right-hand allocated amount column width on split participant rows.
  static const double expenseAllocatedWidth = 66;

  /// Split bar height.
  static const double splitBarHeight = 10;

  /// Split bar segment gap.
  static const double splitBarGap = 3;

  /// Stat bar height.
  static const double statBarHeight = 8;

  /// Group stats your-share badge height.
  static const double shareBadgeHeight = 24;

  /// Payment lane track height.
  static const double laneTrackHeight = 2;

  /// Payment lane dot diameter.
  static const double laneDot = 6;

  /// Payment lane dot diameter in the compact sheet flow.
  static const double laneDotCompact = 9;

  /// Flash accent bar inset width.
  static const double flashBarWidth = 3;

  /// Auth brandmark square size on Welcome.
  static const double authBrandMark = 28;

  /// Auth centered icon tile size on Check email, Forgot and Reset success.
  static const double authIconTile = 92;

  /// Auth centered icon glyph size inside the paper tile.
  static const double authIconGlyph = 42;

  /// Welcome bento paper card height.
  static const double authBentoLargeHeight = 150;

  /// Welcome bento mini tile height.
  static const double authBentoSmallHeight = 92;

  /// Boot progress track height.
  static const double bootProgressHeight = 4;

  /// Currency picker key height.
  static const double currencyKeyHeight = 58;

  /// Expense detail hero decorative ring extent.
  static const double expenseHeroRingSize = 170;

  /// Expense detail hero decorative ring right offset.
  static const double expenseHeroRingOffsetRight = -50;

  /// Expense detail hero decorative ring top offset.
  static const double expenseHeroRingOffsetTop = -60;

  /// Expense detail hero category dot extent.
  static const double expenseHeroDotSize = 6;

  /// Comment composer and inline edit field minimum touch height.
  static const double commentInputHeight = 48;

  /// Icon picker option height.
  static const double iconOptionHeight = 48;

  /// Colour picker swatch extent.
  static const double colourSwatchSize = 44;
}
