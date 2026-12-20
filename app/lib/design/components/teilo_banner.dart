import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/components/teilo_avatar.dart';
import 'package:teilo/design/components/teilo_tile.dart';
import 'package:teilo/design/tokens/tokens.dart';

/// Glass in-app foreground notification banner with spring entrance.
class TeiloBanner extends StatefulWidget {
  /// Creates a [TeiloBanner] instance.
  const new({
    super.key,
    required this.title,
    required this.body,
    this.time,
    this.initials = '',
    this.tone = TeiloTone.paper,
    this.onTap,
    this.glassStyle = GlassStyle.liquid,
  });

  /// Bold title (for example actor and group) passed by the caller.
  final String title;

  /// Supporting body text passed by the caller.
  final String body;

  /// Optional timestamp label such as "now".
  final String? time;

  /// Actor avatar initials.
  final String initials;

  /// Actor avatar tone.
  final TeiloTone tone;

  /// Optional tap callback to open the target item.
  final VoidCallback? onTap;

  /// Glass recipe used for the banner surface.
  final GlassStyle glassStyle;

  @override
  State<TeiloBanner> createState() => _TeiloBannerState();
}

class _TeiloBannerState extends State<TeiloBanner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  Animation<double> _animation = const AlwaysStoppedAnimation<double>(1);
  bool _configured = false;
  bool _reduced = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, value: 1);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final motion = TeiloMotion.resolve(context);
    _reduced = motion.reducedMotion;
    if (_reduced) {
      _controller
        ..stop()
        ..value = 1;
      _configured = true;
      return;
    }
    if (_configured) {
      return;
    }
    _configured = true;
    _controller.duration = motion.banner;
    _animation = _controller.drive(CurveTween(curve: motion.springCurve));
    _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isIos = defaultTargetPlatform == TargetPlatform.iOS;
    final radius = isIos ? TeiloRadii.xxl : TeiloRadii.xl;
    final borderRadius = TeiloBorders.all(radius);
    final card = TeiloGlassSurface(
      style: widget.glassStyle,
      borderRadius: borderRadius,
      padding: const EdgeInsets.symmetric(
        horizontal: TeiloComponentMetrics.bannerPaddingHorizontal,
        vertical: TeiloComponentMetrics.bannerPaddingVertical,
      ),
      child: Row(
        children: [
          TeiloAvatar(widget.initials, widget.tone),
          const SizedBox(width: TeiloSpacing.x6),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TeiloTypography.bannerTitle,
                      ),
                    ),
                    if (widget.time != null)
                      Padding(
                        padding: const EdgeInsets.only(left: TeiloSpacing.x2),
                        child: Text(
                          widget.time!,
                          style: TeiloTypography.labelMonoSmall.copyWith(
                            color: TeiloColors.faint,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: TeiloSpacing.x1),
                Text(
                  widget.body,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TeiloTypography.bannerBody.copyWith(
                    color: TeiloColors.paper.withValues(
                      alpha: TeiloAlphas.bannerBody,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    final fullLabel = <String>[
      widget.title,
      widget.body,
      if (widget.time != null) widget.time!,
    ].join(', ');
    final Widget interactive;
    if (widget.onTap == null) {
      interactive = Semantics(
        container: true,
        label: fullLabel,
        excludeSemantics: true,
        child: card,
      );
    } else {
      interactive = TeiloInteractive(
        onTap: widget.onTap,
        semanticLabel: fullLabel,
        borderRadius: borderRadius,
        pressedScale: TeiloComponentMetrics.pressedScaleBanner,
        child: card,
      );
    }

    if (_reduced) {
      return interactive;
    }

    return FadeTransition(
      opacity: _animation,
      child: SlideTransition(
        position: _animation.drive(
          Tween<Offset>(
            begin: const Offset(0, TeiloComponentMetrics.bannerSlideOffset),
            end: Offset.zero,
          ),
        ),
        child: ScaleTransition(
          scale: _animation.drive(
            Tween<double>(begin: TeiloComponentMetrics.bannerScaleFrom, end: 1),
          ),
          child: interactive,
        ),
      ),
    );
  }
}
