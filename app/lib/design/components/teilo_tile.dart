import 'dart:ui' show ImageFilter;

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/motion/pressable.dart';
import 'package:teilo/design/tokens/tokens.dart';

/// Border radius helpers built from token radii without literal constructors.
abstract final class TeiloBorders {
  /// Circular border radius of [radius] on all four corners.
  static BorderRadius all(double radius) {
    return BorderRadius.all(Radius.elliptical(radius, radius));
  }

  /// Circular border radius of [radius] on the top two corners.
  static BorderRadius top(double radius) {
    return BorderRadius.only(
      topLeft: Radius.elliptical(radius, radius),
      topRight: Radius.elliptical(radius, radius),
    );
  }

  /// Circular border radius of [radius] on the bottom two corners.
  static BorderRadius bottom(double radius) {
    return BorderRadius.only(
      bottomLeft: Radius.elliptical(radius, radius),
      bottomRight: Radius.elliptical(radius, radius),
    );
  }
}

/// Maps semantic [TeiloTone] classes to token colours.
abstract final class TeiloToneColors {
  /// Solid fill colour for [tone].
  static Color fill(TeiloTone tone) {
    return switch (tone) {
      TeiloTone.sig => TeiloColors.signal,
      TeiloTone.paper => TeiloColors.paper,
      TeiloTone.acid => TeiloColors.acid,
      TeiloTone.rose => TeiloColors.rose,
      TeiloTone.dim => TeiloColors.dim,
      TeiloTone.code => TeiloColors.panel2,
    };
  }

  /// Foreground ink or paper colour for content on [tone].
  static Color foreground(TeiloTone tone) {
    return switch (tone) {
      TeiloTone.sig ||
      TeiloTone.paper ||
      TeiloTone.acid ||
      TeiloTone.rose => TeiloColors.ink,
      TeiloTone.dim || TeiloTone.code => TeiloColors.paper,
    };
  }

  /// Soft translucent tint fill for [tone].
  static Color tint(TeiloTone tone) {
    return switch (tone) {
      TeiloTone.sig => TeiloColors.signalTint12,
      TeiloTone.paper => TeiloColors.paper.withValues(
        alpha: TeiloAlphas.paperTint,
      ),
      TeiloTone.acid => TeiloColors.acidTint07,
      TeiloTone.rose => TeiloColors.roseTint08,
      TeiloTone.dim || TeiloTone.code => TeiloColors.panel2,
    };
  }

  /// Translucent border colour for [tone].
  static Color border(TeiloTone tone) {
    return switch (tone) {
      TeiloTone.sig => TeiloColors.signalBorder42,
      TeiloTone.paper => TeiloColors.paper.withValues(
        alpha: TeiloAlphas.paperBorder,
      ),
      TeiloTone.acid => TeiloColors.acidBorder30,
      TeiloTone.rose => TeiloColors.roseBorder35,
      TeiloTone.dim || TeiloTone.code => TeiloColors.lineHairline,
    };
  }
}

/// Shared Tile/Card surface: `bg.panel`, hairline border, radius 22, optional
/// paper variant, pressed scale and focus ring.
class TeiloTile extends StatelessWidget {
  /// Creates a [TeiloTile] instance.
  const new({
    super.key,
    required this.child,
    this.onTap,
    this.paper = false,
    this.padding = EdgeInsets.zero,
    this.borderRadius,
    this.semanticLabel,
  });

  /// Content inside the tile surface.
  final Widget child;

  /// Optional tap callback turning the tile into a button.
  final VoidCallback? onTap;

  /// Whether to use the paper surface (`fg.paper` fill, ink content).
  final bool paper;

  /// Padding applied inside the surface.
  final EdgeInsetsGeometry padding;

  /// Optional corner radius; defaults to [TeiloRadii.xl].
  final double? borderRadius;

  /// Optional semantics label for tappable tiles.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final radius = borderRadius ?? TeiloRadii.xl;
    final radiusShape = TeiloBorders.all(radius);
    final surface = DecoratedBox(
      decoration: BoxDecoration(
        color: paper ? TeiloColors.paper : TeiloColors.panel,
        borderRadius: radiusShape,
        border: paper ? null : Border.all(color: TeiloColors.lineHairline),
      ),
      child: Padding(padding: padding, child: child),
    );
    if (onTap == null) {
      return surface;
    }
    return TeiloInteractive(
      onTap: onTap,
      semanticLabel: semanticLabel,
      pressedScale: TeiloComponentMetrics.pressedScaleTile,
      borderRadius: radiusShape,
      child: surface,
    );
  }
}

/// Focusable, press-scaled interactive wrapper shared by components.
///
/// Renders a 2 px signal focus ring offset by 2 px when focused and forwards
/// taps; disabled controls ignore input and use the forbidden cursor.
class TeiloInteractive extends StatefulWidget {
  /// Creates a [TeiloInteractive] instance.
  const new({
    super.key,
    required this.child,
    this.onTap,
    this.enabled = true,
    this.semanticLabel,
    this.button = true,
    this.selected,
    this.toggled,
    this.checked,
    this.pressedScale = TeiloComponentMetrics.pressedScaleDefault,
    this.borderRadius,
    this.minWidth,
    this.minHeight,
    this.mouseCursor,
  });

  /// Visual child of the control.
  final Widget child;

  /// Tap callback; not invoked while disabled.
  final VoidCallback? onTap;

  /// Whether the control responds to taps and keyboard activation.
  final bool enabled;

  /// Optional semantics label overriding the child semantics.
  final String? semanticLabel;

  /// Whether the semantics node reports a button role.
  final bool button;

  /// Optional selected semantics state.
  final bool? selected;

  /// Optional toggled semantics state (switch role).
  final bool? toggled;

  /// Optional checked semantics state (checkbox role).
  final bool? checked;

  /// Scale applied while pressed.
  final double pressedScale;

  /// Radius used for the focus ring outline.
  final BorderRadius? borderRadius;

  /// Optional minimum hit target width.
  final double? minWidth;

  /// Optional minimum hit target height.
  final double? minHeight;

  /// Optional mouse cursor override.
  final MouseCursor? mouseCursor;

  @override
  State<TeiloInteractive> createState() => _TeiloInteractiveState();
}

class _TeiloInteractiveState extends State<TeiloInteractive> {
  late final FocusNode _focusNode;

  @override
  void initState() {
    super.initState();
    _focusNode = FocusNode(debugLabel: 'TeiloInteractive')
      ..addListener(_onFocus);
  }

  @override
  void dispose() {
    _focusNode
      ..removeListener(_onFocus)
      ..dispose();
    super.dispose();
  }

  void _onFocus() {
    if (mounted) {
      setState(() {});
    }
  }

  void _activate() {
    if (widget.enabled) {
      widget.onTap?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final radius = widget.borderRadius ?? TeiloBorders.all(TeiloRadii.key);
    var body = widget.child;
    if (widget.minWidth != null || widget.minHeight != null) {
      body = ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: widget.minWidth ?? 0,
          minHeight: widget.minHeight ?? 0,
        ),
        child: Align(widthFactor: 1, heightFactor: 1, child: body),
      );
    }
    final focused = _focusNode.hasFocus;
    final ring = Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        body,
        if (focused)
          Positioned(
            left: -TeiloSizes.focusOffset,
            top: -TeiloSizes.focusOffset,
            right: -TeiloSizes.focusOffset,
            bottom: -TeiloSizes.focusOffset,
            child: IgnorePointer(
              child: DecoratedBox(
                key: const Key('teilo-focus-ring'),
                decoration: BoxDecoration(
                  border: Border.all(
                    color: TeiloColors.signal,
                    width: TeiloSizes.focusRing,
                  ),
                  borderRadius: radius,
                ),
              ),
            ),
          ),
      ],
    );

    final cursor =
        widget.mouseCursor ??
        (widget.enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.forbidden);

    return FocusableActionDetector(
      focusNode: _focusNode,
      enabled: widget.enabled,
      mouseCursor: cursor,
      shortcuts: const <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
      },
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            _activate();
            return null;
          },
        ),
      },
      child: Semantics(
        container: true,
        button: widget.button,
        enabled: widget.enabled,
        selected: widget.selected,
        toggled: widget.toggled,
        checked: widget.checked,
        label: widget.semanticLabel,
        onTap: widget.enabled ? widget.onTap : null,
        excludeSemantics: widget.semanticLabel != null,
        child: Pressable(
          enabled: widget.enabled,
          onTap: widget.enabled ? widget.onTap : null,
          pressedScale: widget.pressedScale,
          child: ring,
        ),
      ),
    );
  }
}

/// Glass surface recipe wrapper from `theme-tokens.md` §1.5.
class TeiloGlassSurface extends StatelessWidget {
  /// Creates a [TeiloGlassSurface] instance.
  const new({
    super.key,
    required this.style,
    required this.borderRadius,
    required this.child,
    this.padding = EdgeInsets.zero,
  });

  /// Selected glass recipe.
  final GlassStyle style;

  /// Corner radius of the glass surface.
  final BorderRadius borderRadius;

  /// Content rendered above the glass.
  final Widget child;

  /// Padding applied inside [borderRadius].
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final sigma = TeiloGlass.blurSigmaFor(style);
    final decoration = TeiloGlass.decorationFor(
      style,
      borderRadius: borderRadius,
    );
    final content = Padding(padding: padding, child: child);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        if (sigma > 0)
          Positioned.fill(
            child: ClipRRect(
              borderRadius: borderRadius,
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
                child: const SizedBox.expand(),
              ),
            ),
          ),
        DecoratedBox(
          decoration: decoration,
          child: ClipRRect(
            borderRadius: borderRadius,
            child: Stack(
              children: [
                if (style == GlassStyle.liquid)
                  const Positioned.fill(
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: TeiloGlass.liquidSpecular,
                        ),
                      ),
                    ),
                  ),
                content,
              ],
            ),
          ),
        ),
      ],
    );
  }
}
