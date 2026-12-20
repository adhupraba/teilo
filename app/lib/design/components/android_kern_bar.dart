import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/components/ios_liquid_glass_nav.dart';
import 'package:teilo/design/components/teilo_tile.dart';
import 'package:teilo/design/tokens/tokens.dart';

/// Android custom Kern glass navigation bar with selected pill and hide/show.
class AndroidKernBar extends StatelessWidget {
  /// Creates a [AndroidKernBar] instance.
  const new({
    super.key,
    required this.tabs,
    required this.currentIndex,
    required this.onTap,
    this.hidden = false,
    this.glassStyle = GlassStyle.liquid,
  });

  /// Four tab definitions in display order.
  final List<TeiloNavTab> tabs;

  /// Selected tab index.
  final int currentIndex;

  /// Called with the tapped tab index.
  final ValueChanged<int> onTap;

  /// Whether the bar is hidden with translateY(140%) and fade.
  final bool hidden;

  /// Glass recipe used for the bar surface.
  final GlassStyle glassStyle;

  /// Returns the hidden state for a scroll position delta using token triggers.
  ///
  /// Hides when scrolling down past [TeiloSizes.navHideScrollDownThreshold] by
  /// more than [TeiloSizes.navHideDeltaThreshold]; shows when scrolling up by
  /// more than [TeiloSizes.navShowScrollUpThreshold] or near the top.
  static bool shouldHide({
    required double previousOffset,
    required double currentOffset,
    required bool hidden,
  }) {
    if (currentOffset < TeiloSizes.navShowAtTopThreshold) {
      return false;
    }
    final delta = currentOffset - previousOffset;
    if (currentOffset > TeiloSizes.navHideScrollDownThreshold &&
        delta > TeiloSizes.navHideDeltaThreshold) {
      return true;
    }
    if (delta < -TeiloSizes.navShowScrollUpThreshold) {
      return false;
    }
    return hidden;
  }

  @override
  Widget build(BuildContext context) {
    if (tabs.isEmpty) {
      return const SizedBox.shrink();
    }
    final motion = TeiloMotion.resolve(context);
    final bottomSafe = MediaQuery.maybeOf(context)?.padding.bottom ?? 0;
    final selectedIndex = currentIndex.clamp(0, tabs.length - 1);
    final radius = TeiloBorders.all(TeiloRadii.navAndroid);
    final sigma = TeiloGlass.blurSigmaFor(glassStyle);
    final decoration = TeiloGlass.decorationFor(
      glassStyle,
      borderRadius: radius,
    );
    const activeColor = TeiloColors.paper;
    final inactiveColor = TeiloColors.paper.withValues(
      alpha: TeiloAlphas.paperNavInactiveAndroid,
    );

    final bar = Container(
      key: const Key('teilo-android-bar'),
      height: TeiloSizes.navAndroidHeight,
      decoration: decoration,
      child: ClipRRect(
        borderRadius: radius,
        child: Stack(
          children: [
            if (sigma > 0)
              Positioned.fill(
                child: ClipRRect(
                  borderRadius: radius,
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            if (glassStyle == GlassStyle.liquid)
              const Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: TeiloGlass.liquidSpecular,
                    ),
                    child: SizedBox.expand(),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(
                TeiloComponentMetrics.androidBarPadding,
              ),
              child: Row(
                children: [
                  for (var i = 0; i < tabs.length; i++)
                    Expanded(
                      child: TeiloInteractive(
                        onTap: () => onTap(i),
                        semanticLabel: tabs[i].label,
                        selected: i == selectedIndex,
                        borderRadius: TeiloBorders.all(TeiloRadii.lg),
                        pressedScale:
                            TeiloComponentMetrics.pressedScaleAndroidNav,
                        minHeight: TeiloSizes.minTouchTarget,
                        child: SizedBox(
                          width: double.infinity,
                          height: TeiloComponentMetrics.androidTabHeight,
                          child: Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                AnimatedScale(
                                  scale: i == selectedIndex
                                      ? TeiloAlphas.full
                                      : TeiloComponentMetrics
                                            .androidPillUnselectedScale,
                                  duration: motion.quick,
                                  curve: motion.springCurve,
                                  child: AnimatedContainer(
                                    key: ValueKey('teilo-android-pill-$i'),
                                    duration: motion.quick,
                                    curve: motion.easeStandard,
                                    width:
                                        TeiloComponentMetrics.androidPillWidth,
                                    height:
                                        TeiloComponentMetrics.androidPillHeight,
                                    decoration: BoxDecoration(
                                      color: i == selectedIndex
                                          ? TeiloColors.signalTint26
                                          : null,
                                      borderRadius: TeiloBorders.all(
                                        TeiloRadii.pill,
                                      ),
                                      border: Border.all(
                                        color: i == selectedIndex
                                            ? TeiloColors.signalBorder42
                                            : TeiloColors.signalBorder42
                                                  .withValues(
                                                    alpha: TeiloAlphas.none,
                                                  ),
                                      ),
                                    ),
                                    alignment: Alignment.center,
                                    child: Icon(
                                      tabs[i].icon,
                                      size: TeiloSizes.iconTab,
                                      color: i == selectedIndex
                                          ? TeiloColors.signal
                                          : inactiveColor,
                                    ),
                                  ),
                                ),
                                const SizedBox(
                                  height: TeiloComponentMetrics.androidLabelGap,
                                ),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    tabs[i].label.toUpperCase(),
                                    maxLines: 1,
                                    softWrap: false,
                                    style: TeiloTypography.navAndroidLabel
                                        .copyWith(
                                          color: i == selectedIndex
                                              ? activeColor
                                              : inactiveColor,
                                        ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    return Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: EdgeInsets.only(
          left: TeiloSizes.navAndroidInset,
          right: TeiloSizes.navAndroidInset,
          bottom: TeiloSizes.navAndroidBottom + bottomSafe,
        ),
        child: AnimatedSlide(
          key: const Key('teilo-android-slide'),
          offset: hidden
              ? const Offset(0, TeiloComponentMetrics.androidHiddenSlide)
              : Offset.zero,
          duration: motion.navHide,
          curve: motion.emphasizedCurve,
          child: AnimatedOpacity(
            key: const Key('teilo-android-opacity'),
            opacity: hidden ? 0 : 1,
            duration: motion.navHide,
            curve: motion.easeStandard,
            child: SizedBox(width: double.infinity, child: bar),
          ),
        ),
      ),
    );
  }
}
