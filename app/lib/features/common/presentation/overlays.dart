import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/tokens/tokens.dart';

/// Additional bottom clearance (above the safe-area bottom) reserved by the
/// active shell for root-hosted notices and banners.
///
/// A value of `0` means the shell is not mounted (auth/boot routes) and the
/// overlay uses its default bottom inset.
class OverlayBottomInsetController extends Notifier<double> {
  @override
  double build() => 0;

  /// Updates the shell bottom clearance.
  void set(double value) {
    if (state != value) {
      state = value;
    }
  }

  /// Clears the shell clearance when the shell unmounts.
  void clear() {
    set(0);
  }
}

/// Provides the shell-owned bottom clearance consumed by root overlays.
final overlayBottomInsetProvider =
    NotifierProvider<OverlayBottomInsetController, double>(
      OverlayBottomInsetController.new,
    );

/// Number of modal popup routes (sheets/dialogs) currently presented.
///
/// Root notices stay visible above routes, but ignore pointers while a sheet
/// or dialog is open so the sheet's own controls stay reachable.
class ModalRouteDepthController extends Notifier<int> {
  @override
  int build() => 0;

  /// Adjusts the presented modal depth by [delta].
  void add(int delta) {
    final next = state + delta;
    state = next < 0 ? 0 : next;
  }

  /// Clears the tracked modal depth.
  void reset() {
    state = 0;
  }
}

/// Provides the presented modal popup route depth.
final modalRouteDepthProvider =
    NotifierProvider<ModalRouteDepthController, int>(
      ModalRouteDepthController.new,
    );

/// Returns the bottom clearance needed to keep a notice/banner above the
/// floating navigation and/or FAB for the current route.
double teiloOverlayBottomClearance({
  required bool isIos,
  required bool hasNav,
  required bool hasFab,
}) {
  final navClearance = isIos
      ? TeiloSizes.navIosBottom + TeiloSizes.navIosHeight + TeiloSpacing.x2
      : TeiloSizes.navAndroidBottom + TeiloSizes.navAndroidHeight;
  final fabClearance = isIos
      ? TeiloSizes.fabIosBottom + TeiloSizes.fabIos + TeiloSpacing.x2
      : TeiloSizes.fabAndroidBottom + TeiloSizes.fabAndroid + TeiloSpacing.x2;
  final clearance = <double>[
    if (hasNav) navClearance,
    if (hasFab) fabClearance,
  ];
  if (clearance.isEmpty) {
    return TeiloSpacing.x20;
  }
  return clearance.reduce((a, b) => a > b ? a : b);
}

/// Returns the platform top offset for the foreground in-app banner.
double teiloBannerTopOffset({required bool isIos}) {
  return isIos ? TeiloSizes.bannerTopIos : TeiloSizes.bannerTopAndroid;
}

/// Non-blocking overlay layer rendered inside the tab shell.
///
/// Only the positioned interactive children receive pointer events; the rest
/// of the stage remains interactive because the underlying [Stack] has no
/// opaque hit-test surface of its own.
class TeiloOverlayLayer extends StatelessWidget {
  /// Creates an overlay layer with positioned [children].
  const new({super.key, required this.children});

  /// Positioned overlay children (for example the in-app banner).
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: Stack(clipBehavior: Clip.none, children: children),
    );
  }
}

/// Shared framed host for a root notice with bottom inset handling.
///
/// The layer never intercepts pointers outside its finite toast card.
class TeiloOverlayHost extends StatelessWidget {
  /// Creates an overlay host around [child] with [overlay].
  const new({super.key, required this.child, this.overlay});

  /// Normal page content below the overlay.
  final Widget child;

  /// Optional positioned overlay child.
  final Widget? overlay;

  @override
  Widget build(BuildContext context) {
    final positioned = overlay;
    if (positioned == null) {
      return child;
    }
    return Stack(fit: StackFit.expand, children: <Widget>[child, positioned]);
  }
}
