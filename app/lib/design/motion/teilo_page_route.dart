import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/tokens/motion.dart';
import 'package:teilo/design/tokens/sizes.dart';

/// Route transition family used by [teiloPage].
enum TeiloTransitionKind {
  /// A deeper screen pushed onto the navigation stack.
  push,

  /// A tab or root screen switched horizontally.
  root,
}

/// Page-transition geometry shared by the platform motion specifications.
abstract final class TeiloPageMotion {
  /// iOS push origin offset in logical pixels (`translateX(72px)`).
  static const double iosPushOffset = 72;

  /// iOS pop-under offset in logical pixels (`translateX(-56px)`).
  static const double iosPopOffset = -56;

  /// Android push origin offset in logical pixels (`translateX(30px)`).
  static const double androidPushOffset = 30;

  /// Android pop-under offset in logical pixels (`translateX(-30px)`).
  static const double androidPopOffset = -30;

  /// iOS tab/root initial scale (`scale(.985)`).
  static const double iosRootScale = 0.985;

  /// iOS tab/root initial blur sigma in logical pixels (`blur(8px)`).
  static const double iosRootBlurSigma = 8;

  /// Android tab/root initial scale (`scale(.94)`).
  static const double androidRootScale = 0.94;
}

/// Creates a GoRouter page with Teilo's platform motion transitions.
///
/// The returned page uses `ValueKey(path)` as its page key. [kind] selects the
/// route family (`push` for deeper screens, `root` for tab roots). Pop motion
/// is derived from the route's [Animation]s: the primary animation reverses
/// for the outgoing page and the secondary animation drives the revealed
/// previous page, so no manual forward/pop flag is required.
///
/// When reduced motion is active in the surrounding [MediaQuery] or platform
/// accessibility settings, the created route keeps this page as its settings
/// with zero transition durations and renders its child directly (instant cut).
Page<T> teiloPage<T>({
  required Widget child,
  required String path,
  required TeiloTransitionKind kind,
}) {
  return _TeiloPage<T>(
    key: ValueKey<String>(path),
    child: child,
    path: path,
    kind: kind,
  );
}

class _TeiloPage<T> extends Page<T> {
  const new({
    required this.child,
    required this.path,
    required this.kind,
    super.key,
  });

  final Widget child;
  final String path;
  final TeiloTransitionKind kind;

  @override
  Route<T> createRoute(BuildContext context) {
    final mediaReduced =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final platformReduced = WidgetsBinding
        .instance
        .platformDispatcher
        .accessibilityFeatures
        .disableAnimations;
    final reduced = mediaReduced || platformReduced;
    return _TeiloPageRoute<T>(
      this,
      platform: defaultTargetPlatform,
      reducedMotion: reduced,
    );
  }
}

class _TeiloPageRoute<T> extends PageRoute<T> {
  new(_TeiloPage<T> page, {required this.platform, required this.reducedMotion})
    : super(settings: page);

  _TeiloPage<T> get _page => settings as _TeiloPage<T>;
  final TargetPlatform platform;
  final bool reducedMotion;

  bool get _isIos => platform == TargetPlatform.iOS;

  @override
  Duration get transitionDuration => reducedMotion
      ? Duration.zero
      : (_isIos ? TeiloMotion.routeIos : TeiloMotion.routeAndroid);

  @override
  Duration get reverseTransitionDuration => transitionDuration;

  @override
  bool get barrierDismissible => false;

  @override
  Color? get barrierColor => null;

  @override
  String? get barrierLabel => null;

  @override
  bool get maintainState => true;

  @override
  bool get fullscreenDialog => false;

  @override
  bool get opaque => true;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return Semantics(
      scopesRoute: true,
      explicitChildNodes: true,
      child: _page.child,
    );
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (reducedMotion) {
      return child;
    }
    return _TeiloPageTransition(
      animation: animation,
      secondaryAnimation: secondaryAnimation,
      kind: _page.kind,
      platform: platform,
      child: child,
    );
  }
}

class _TeiloPageTransition extends StatelessWidget {
  const new({
    required this.animation,
    required this.secondaryAnimation,
    required this.kind,
    required this.platform,
    required this.child,
  });

  final Animation<double> animation;
  final Animation<double> secondaryAnimation;
  final TeiloTransitionKind kind;
  final TargetPlatform platform;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final motion = TeiloMotion.resolve(context);
    if (motion.reducedMotion) {
      return child;
    }

    final isIos = platform == TargetPlatform.iOS;
    final curve = isIos ? motion.pageCurve : motion.emphasizedCurve;
    final primary = animation.drive(CurveTween(curve: curve));
    final secondary = secondaryAnimation.drive(CurveTween(curve: curve));

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.hasBoundedWidth && constraints.maxWidth > 0
            ? constraints.maxWidth
            : TeiloSizes.deviceWidth;

        var page = child;
        switch (kind) {
          case TeiloTransitionKind.push:
            final pushOffset = isIos
                ? TeiloPageMotion.iosPushOffset
                : TeiloPageMotion.androidPushOffset;
            final slide = primary.drive(
              Tween<Offset>(
                begin: Offset(pushOffset / width, 0),
                end: Offset.zero,
              ),
            );
            page = SlideTransition(position: slide, child: page);
          case TeiloTransitionKind.root:
            final scale = isIos
                ? TeiloPageMotion.iosRootScale
                : TeiloPageMotion.androidRootScale;
            if (isIos) {
              page = _IosRootBlur(animation: primary, child: page);
            }
            page = ScaleTransition(
              scale: primary.drive(Tween<double>(begin: scale, end: 1)),
              child: page,
            );
        }
        page = FadeTransition(opacity: primary, child: page);

        final popOffset = isIos
            ? TeiloPageMotion.iosPopOffset
            : TeiloPageMotion.androidPopOffset;
        final secondarySlide = secondary.drive(
          Tween<Offset>(begin: Offset.zero, end: Offset(popOffset / width, 0)),
        );
        final secondaryFade = secondary.drive(Tween<double>(begin: 1, end: 0));
        return SlideTransition(
          position: secondarySlide,
          child: FadeTransition(opacity: secondaryFade, child: page),
        );
      },
    );
  }
}

class _IosRootBlur extends AnimatedWidget {
  const new({required Animation<double> animation, required this.child})
    : super(listenable: animation);

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final progress = (listenable as Animation<double>).value.clamp(0.0, 1.0);
    final sigma = TeiloPageMotion.iosRootBlurSigma * (1 - progress);
    if (sigma <= 0) {
      return child;
    }
    return ImageFiltered(
      imageFilter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
      child: child,
    );
  }
}
