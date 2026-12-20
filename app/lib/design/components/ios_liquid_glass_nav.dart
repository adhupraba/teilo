import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/components/teilo_tile.dart';
import 'package:teilo/design/tokens/tokens.dart';

/// Tab definition for the platform navigation bars.
class TeiloNavTab {
  /// Creates a [TeiloNavTab] instance.
  const new({required this.icon, required this.label});

  /// Lucide glyph shown for the tab.
  final IconData icon;

  /// Caller-provided tab label rendered in mono uppercase.
  final String label;
}

/// Alias for [TeiloNavTab] used by navigation callers.
typedef TeiloTab = TeiloNavTab;

/// iOS 27 floating Liquid Glass tab capsule with lens and condensed state.
class IosLiquidGlassNav extends StatelessWidget {
  /// Creates a [IosLiquidGlassNav] instance.
  const new({
    super.key,
    required this.tabs,
    required this.currentIndex,
    required this.onTap,
    this.condensed = false,
    this.glassStyle = GlassStyle.liquid,
  });

  /// Four tab definitions in display order.
  final List<TeiloNavTab> tabs;

  /// Selected tab index.
  final int currentIndex;

  /// Called with the tapped tab index.
  final ValueChanged<int> onTap;

  /// Whether the capsule is condensed to 236×54 with icon-only tabs.
  final bool condensed;

  /// Glass recipe used for the capsule.
  final GlassStyle glassStyle;

  @override
  Widget build(BuildContext context) {
    if (tabs.isEmpty) {
      return const SizedBox.shrink();
    }
    final motion = TeiloMotion.resolve(context);
    final bottomSafe = MediaQuery.maybeOf(context)?.padding.bottom ?? 0;
    final selectedIndex = currentIndex.clamp(0, tabs.length - 1);
    final radius = TeiloBorders.all(TeiloRadii.navIos);
    final sigma = TeiloGlass.blurSigmaFor(glassStyle);
    final decoration = TeiloGlass.decorationFor(
      glassStyle,
      borderRadius: radius,
    );
    final isContrast = glassStyle == GlassStyle.contrast;
    final lensColor = isContrast
        ? TeiloColors.paper
        : TeiloColors.selectedLensFill;
    final activeColor = isContrast ? TeiloColors.ink : TeiloColors.paper;
    final inactiveColor = TeiloColors.paper.withValues(
      alpha: TeiloAlphas.paperNavInactive,
    );
    final height = condensed
        ? TeiloSizes.navIosCondensedHeight
        : TeiloSizes.navIosHeight;
    final inset = condensed
        ? TeiloComponentMetrics.iosNavCondensedInset
        : TeiloComponentMetrics.iosNavInset;

    return Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: EdgeInsets.only(
          left: TeiloSizes.navIosInset,
          right: TeiloSizes.navIosInset,
          bottom: TeiloSizes.navIosBottom + bottomSafe,
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final maxWidth = constraints.hasBoundedWidth
                ? constraints.maxWidth
                : TeiloSizes.deviceWidth -
                      TeiloSizes.navIosInset -
                      TeiloSizes.navIosInset;
            final normalWidth = maxWidth;
            const condensedWidth = TeiloSizes.navIosCondensedWidth;
            final targetWidth = condensed
                ? (condensedWidth > maxWidth ? maxWidth : condensedWidth)
                : normalWidth;

            return AnimatedContainer(
              key: const Key('teilo-ios-nav-capsule'),
              duration: motion.sheet,
              curve: motion.springCurve,
              width: targetWidth,
              height: height,
              decoration: decoration,
              child: LayoutBuilder(
                builder: (context, inner) {
                  final slotWidth =
                      (inner.maxWidth - inset - inset) / tabs.length;
                  final lensChild = AnimatedContainer(
                    key: const Key('teilo-ios-nav-lens'),
                    duration: motion.quick,
                    curve: motion.easeStandard,
                    decoration: BoxDecoration(
                      color: lensColor,
                      borderRadius: TeiloBorders.all(TeiloRadii.pill),
                      border: glassStyle == GlassStyle.liquid
                          ? Border.all(
                              color: TeiloColors.paper.withValues(
                                alpha: TeiloAlphas.lensBorder,
                              ),
                            )
                          : null,
                    ),
                  );
                  return Stack(
                    children: [
                      if (sigma > 0)
                        Positioned.fill(
                          child: ClipRRect(
                            borderRadius: radius,
                            child: BackdropFilter(
                              filter: ImageFilter.blur(
                                sigmaX: sigma,
                                sigmaY: sigma,
                              ),
                              child: const SizedBox.expand(),
                            ),
                          ),
                        ),
                      if (glassStyle == GlassStyle.liquid)
                        Positioned.fill(
                          child: IgnorePointer(
                            child: ClipRRect(
                              borderRadius: radius,
                              child: const DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: TeiloGlass.liquidSpecular,
                                ),
                                child: SizedBox.expand(),
                              ),
                            ),
                          ),
                        ),
                      AnimatedPositioned(
                        duration: motion.sheet,
                        curve: motion.springCurve,
                        top: inset,
                        bottom: inset,
                        left: inset + selectedIndex * slotWidth,
                        width: slotWidth,
                        child: lensChild,
                      ),
                      Row(
                        children: [
                          for (var i = 0; i < tabs.length; i++)
                            Expanded(
                              child: TeiloInteractive(
                                onTap: () => onTap(i),
                                semanticLabel: tabs[i].label,
                                selected: i == selectedIndex,
                                borderRadius: TeiloBorders.all(TeiloRadii.pill),
                                pressedScale:
                                    TeiloComponentMetrics.pressedScaleIosNav,
                                minHeight: TeiloSizes.minTouchTarget,
                                child: SizedBox(
                                  width: double.infinity,
                                  height: inner.maxHeight,
                                  child: Center(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          tabs[i].icon,
                                          size: TeiloSizes.iconTab,
                                          color: i == selectedIndex
                                              ? activeColor
                                              : inactiveColor,
                                        ),
                                        if (!condensed) ...[
                                          const SizedBox(
                                            height: TeiloComponentMetrics
                                                .iosNavLabelGap,
                                          ),
                                          FittedBox(
                                            fit: BoxFit.scaleDown,
                                            child: Text(
                                              tabs[i].label.toUpperCase(),
                                              maxLines: 1,
                                              softWrap: false,
                                              style: TeiloTypography.navIosLabel
                                                  .copyWith(
                                                    color: i == selectedIndex
                                                        ? activeColor
                                                        : inactiveColor,
                                                  ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }
}
