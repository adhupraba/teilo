import 'package:flutter/widgets.dart';

/// Kern Glass motion tokens: durations, curves, springs and the reduced-motion
/// resolver.
abstract final class TeiloMotion {
  /// Press scale feedback duration.
  static const Duration press = Duration(milliseconds: 140);

  /// Hover, border and colour change duration.
  static const Duration quick = Duration(milliseconds: 160);

  /// Panel, content fade and tab transition duration.
  static const Duration standard = Duration(milliseconds: 240);

  /// Shared-axis page transition duration.
  static const Duration emphasized = Duration(milliseconds: 300);

  /// Sheet exit duration.
  static const Duration exit = Duration(milliseconds: 220);

  /// Per-child list entrance stagger.
  static const Duration stagger = Duration(milliseconds: 30);

  /// Settlement lane row stagger.
  static const Duration laneStagger = Duration(milliseconds: 70);

  /// Travelling dot on payment lanes loop.
  static const Duration laneDot = Duration(milliseconds: 1900);

  /// Chart and stat bar reveal duration.
  static const Duration bar = Duration(milliseconds: 800);

  /// Category/paid-by bar growX reveal duration from §7 (mapped from [bar]).
  static const Duration barGrowX = Duration(milliseconds: 850);

  /// Signal progress bar scaleX 0→1 duration from §7 (boot total is [boot]).
  static const Duration progress = Duration(milliseconds: 1450);

  /// Success check pop and FAB entrance spring duration.
  static const Duration pop = Duration(milliseconds: 550);

  /// Balance count-up tween duration.
  static const Duration count = Duration(milliseconds: 640);

  /// New or updated row flash duration.
  static const Duration flash = Duration(milliseconds: 1700);

  /// Pending and syncing dot pulse loop.
  static const Duration pulse = Duration(milliseconds: 750);

  /// Shimmer sweep loop duration.
  static const Duration sweep = Duration(milliseconds: 1000);

  /// Boot progress duration.
  static const Duration boot = Duration(milliseconds: 1500);

  /// Boot clip wipe duration.
  static const Duration bootWipe = Duration(milliseconds: 750);

  /// Full sheet enter spring duration.
  static const Duration sheet = Duration(milliseconds: 600);

  /// Full sheet close duration.
  static const Duration sheetClose = Duration(milliseconds: 340);

  /// Compact sheet enter spring duration.
  static const Duration hsheet = Duration(milliseconds: 600);

  /// Compact sheet close duration.
  static const Duration hsheetClose = Duration(milliseconds: 320);

  /// In-app banner enter duration.
  static const Duration banner = Duration(milliseconds: 650);

  /// In-app banner exit duration.
  static const Duration bannerOut = Duration(milliseconds: 360);

  /// Drawn success check duration.
  static const Duration check = Duration(milliseconds: 500);

  /// Delay before the success check starts drawing.
  static const Duration checkDelay = Duration(milliseconds: 80);

  /// iOS route transition duration.
  static const Duration routeIos = Duration(milliseconds: 500);

  /// Android route transition duration.
  static const Duration routeAndroid = Duration(milliseconds: 340);

  /// Split bar width transition.
  static const Duration splitBar = Duration(milliseconds: 550);

  /// Content entrance duration on iOS.
  static const Duration contentIos = Duration(milliseconds: 600);

  /// Content entrance duration on Android.
  static const Duration contentAndroid = Duration(milliseconds: 420);

  /// Sheet scrim fade duration.
  static const Duration scrim = Duration(milliseconds: 450);

  /// Android full sheet enter duration.
  static const Duration sheetAndroid = Duration(milliseconds: 380);

  /// Android full sheet close duration.
  static const Duration sheetAndroidClose = Duration(milliseconds: 260);

  /// Android compact sheet enter duration.
  static const Duration hsheetAndroid = Duration(milliseconds: 400);

  /// Android nav hide duration.
  static const Duration navHide = Duration(milliseconds: 400);

  /// Default decelerating confident ease (`ease.standard`).
  static const Cubic easeStandard = Cubic(0.22, 0.9, 0.24, 1);

  /// Slight overshoot for toggles, lenses and sheets (`ease.spring`).
  static const Cubic spring = Cubic(0.34, 1.42, 0.5, 1);

  /// Emphasized route, sheet and bar ease (`ease.emphasized`).
  static const Cubic emphasizedCurve = Cubic(0.2, 0, 0, 1);

  /// Entry and emphasized ease (`ease.enter`).
  static const Cubic easeEnter = Cubic(0.2, 0, 0, 1);

  /// Count-up cubic ease-out curve.
  static const Curve countCurve = Curves.easeOutCubic;

  /// Spring description for sheet and banner motion tokens.
  static final SpringDescription springDescription =
      SpringDescription.withDampingRatio(mass: 1, stiffness: 420, ratio: 1.05);

  /// Maximum staggered child index.
  static const int maxStaggerIndex = 8;

  /// Full-motion token set.
  static final TeiloMotionData full = TeiloMotionData(
    press: press,
    quick: quick,
    standard: standard,
    emphasized: emphasized,
    exit: exit,
    stagger: stagger,
    laneStagger: laneStagger,
    laneDot: laneDot,
    bar: bar,
    barGrowX: barGrowX,
    progress: progress,
    pop: pop,
    count: count,
    flash: flash,
    pulse: pulse,
    sweep: sweep,
    boot: boot,
    bootWipe: bootWipe,
    sheet: sheet,
    sheetClose: sheetClose,
    hsheet: hsheet,
    hsheetClose: hsheetClose,
    banner: banner,
    bannerOut: bannerOut,
    check: check,
    checkDelay: checkDelay,
    routeIos: routeIos,
    routeAndroid: routeAndroid,
    splitBar: splitBar,
    contentIos: contentIos,
    contentAndroid: contentAndroid,
    scrim: scrim,
    sheetAndroid: sheetAndroid,
    sheetAndroidClose: sheetAndroidClose,
    hsheetAndroid: hsheetAndroid,
    navHide: navHide,
    easeStandard: easeStandard,
    springCurve: spring,
    emphasizedCurve: emphasizedCurve,
    easeEnter: easeEnter,
    countCurve: countCurve,
    springDescription: springDescription,
    pageCurve: easeStandard,
  );

  /// Reduced-motion token set: zero durations and linear instant cuts.
  static final TeiloMotionData reduced = TeiloMotionData(
    press: Duration.zero,
    quick: Duration.zero,
    standard: Duration.zero,
    emphasized: Duration.zero,
    exit: Duration.zero,
    stagger: Duration.zero,
    laneStagger: Duration.zero,
    laneDot: Duration.zero,
    bar: Duration.zero,
    barGrowX: Duration.zero,
    progress: Duration.zero,
    pop: Duration.zero,
    count: Duration.zero,
    flash: Duration.zero,
    pulse: Duration.zero,
    sweep: Duration.zero,
    boot: Duration.zero,
    bootWipe: Duration.zero,
    sheet: Duration.zero,
    sheetClose: Duration.zero,
    hsheet: Duration.zero,
    hsheetClose: Duration.zero,
    banner: Duration.zero,
    bannerOut: Duration.zero,
    check: Duration.zero,
    checkDelay: Duration.zero,
    routeIos: Duration.zero,
    routeAndroid: Duration.zero,
    splitBar: Duration.zero,
    contentIos: Duration.zero,
    contentAndroid: Duration.zero,
    scrim: Duration.zero,
    sheetAndroid: Duration.zero,
    sheetAndroidClose: Duration.zero,
    hsheetAndroid: Duration.zero,
    navHide: Duration.zero,
    easeStandard: Curves.linear,
    springCurve: Curves.linear,
    emphasizedCurve: Curves.linear,
    easeEnter: Curves.linear,
    countCurve: Curves.linear,
    springDescription: springDescription,
    pageCurve: Curves.linear,
    reducedMotion: true,
  );

  /// Resolves the motion tokens for [context], collapsing to zero durations
  /// and linear cuts when reduced motion is enabled.
  static TeiloMotionData resolve(BuildContext context) {
    return MediaQuery.disableAnimationsOf(context) ? reduced : full;
  }
}

/// Resolved motion values for a widget subtree.
class TeiloMotionData {
  /// Creates a resolved motion token set.
  const new({
    required this.press,
    required this.quick,
    required this.standard,
    required this.emphasized,
    required this.exit,
    required this.stagger,
    required this.laneStagger,
    required this.laneDot,
    required this.bar,
    required this.barGrowX,
    required this.progress,
    required this.pop,
    required this.count,
    required this.flash,
    required this.pulse,
    required this.sweep,
    required this.boot,
    required this.bootWipe,
    required this.sheet,
    required this.sheetClose,
    required this.hsheet,
    required this.hsheetClose,
    required this.banner,
    required this.bannerOut,
    required this.check,
    required this.checkDelay,
    required this.routeIos,
    required this.routeAndroid,
    required this.splitBar,
    required this.contentIos,
    required this.contentAndroid,
    required this.scrim,
    required this.sheetAndroid,
    required this.sheetAndroidClose,
    required this.hsheetAndroid,
    required this.navHide,
    required this.easeStandard,
    required this.springCurve,
    required this.emphasizedCurve,
    required this.easeEnter,
    required this.countCurve,
    required this.springDescription,
    required this.pageCurve,
    this.reducedMotion = false,
  });

  /// Resolved press duration.
  final Duration press;

  /// Resolved quick duration.
  final Duration quick;

  /// Resolved standard duration.
  final Duration standard;

  /// Resolved emphasized duration.
  final Duration emphasized;

  /// Resolved exit duration.
  final Duration exit;

  /// Resolved stagger duration.
  final Duration stagger;

  /// Resolved lane stagger duration.
  final Duration laneStagger;

  /// Resolved lane dot loop duration.
  final Duration laneDot;

  /// Resolved bar reveal duration.
  final Duration bar;

  /// Resolved growX stat bar reveal duration.
  final Duration barGrowX;

  /// Resolved signal progress bar duration.
  final Duration progress;

  /// Resolved pop spring duration.
  final Duration pop;

  /// Resolved count-up duration.
  final Duration count;

  /// Resolved flash duration.
  final Duration flash;

  /// Resolved pulse loop duration.
  final Duration pulse;

  /// Resolved sweep loop duration.
  final Duration sweep;

  /// Resolved boot duration.
  final Duration boot;

  /// Resolved boot wipe duration.
  final Duration bootWipe;

  /// Resolved full sheet duration.
  final Duration sheet;

  /// Resolved full sheet close duration.
  final Duration sheetClose;

  /// Resolved compact sheet duration.
  final Duration hsheet;

  /// Resolved compact sheet close duration.
  final Duration hsheetClose;

  /// Resolved banner enter duration.
  final Duration banner;

  /// Resolved banner exit duration.
  final Duration bannerOut;

  /// Resolved check draw duration.
  final Duration check;

  /// Resolved check draw delay.
  final Duration checkDelay;

  /// Resolved iOS route duration.
  final Duration routeIos;

  /// Resolved Android route duration.
  final Duration routeAndroid;

  /// Resolved split bar duration.
  final Duration splitBar;

  /// Resolved iOS content entrance duration.
  final Duration contentIos;

  /// Resolved Android content entrance duration.
  final Duration contentAndroid;

  /// Resolved sheet scrim duration.
  final Duration scrim;

  /// Resolved Android sheet entry duration.
  final Duration sheetAndroid;

  /// Resolved Android sheet close duration.
  final Duration sheetAndroidClose;

  /// Resolved Android compact sheet entry duration.
  final Duration hsheetAndroid;

  /// Resolved Android nav hide duration.
  final Duration navHide;

  /// Resolved standard ease.
  final Curve easeStandard;

  /// Resolved spring curve.
  final Curve springCurve;

  /// Resolved emphasized curve.
  final Curve emphasizedCurve;

  /// Resolved entry curve.
  final Curve easeEnter;

  /// Resolved count-up curve.
  final Curve countCurve;

  /// Resolved spring description.
  final SpringDescription springDescription;

  /// Resolved route page curve.
  final Curve pageCurve;

  /// Whether reduced motion is active.
  final bool reducedMotion;
}
