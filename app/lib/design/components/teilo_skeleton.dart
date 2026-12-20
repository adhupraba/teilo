import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/components/teilo_tile.dart';
import 'package:teilo/design/tokens/tokens.dart';

/// Boot/bento skeleton tile with a linear shimmer sweep.
class TeiloSkeleton extends StatefulWidget {
  /// Creates a [TeiloSkeleton] instance.
  const new({
    super.key,
    this.width,
    this.height,
    this.borderRadius = TeiloRadii.xl,
    this.paper = false,
  });

  /// Optional tile width.
  final double? width;

  /// Optional tile height.
  final double? height;

  /// Corner radius, defaulting to [TeiloRadii.xl].
  final double borderRadius;

  /// Whether the skeleton uses the paper surface variant.
  final bool paper;

  @override
  State<TeiloSkeleton> createState() => _TeiloSkeletonState();
}

class _TeiloSkeletonState extends State<TeiloSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _started = false;
  bool _reduced = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final motion = TeiloMotion.resolve(context);
    if (motion.reducedMotion) {
      if (!_reduced || _controller.isAnimating) {
        _controller
          ..stop()
          ..value = TeiloAlphas.pulseOpacity;
      }
      _reduced = true;
      return;
    }
    _controller.duration = motion.sweep;
    if (!_started || _reduced) {
      _started = true;
      _reduced = false;
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = widget.paper ? TeiloColors.paper : TeiloColors.panel;
    final highlight = widget.paper
        ? TeiloColors.ink.withValues(alpha: TeiloAlphas.inkTint)
        : TeiloColors.paper.withValues(alpha: TeiloAlphas.inkTint);
    final transparent = base.withValues(alpha: TeiloAlphas.none);
    final radius = TeiloBorders.all(widget.borderRadius);
    final shimmer = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: <Color>[transparent, highlight, transparent],
          stops: TeiloComponentMetrics.skeletonShimmerStops,
        ),
      ),
    );
    final band = FractionallySizedBox(
      widthFactor: TeiloComponentMetrics.skeletonShimmerWidthFactor,
      heightFactor: 1,
      child: shimmer,
    );
    final reducedBand = FractionallySizedBox(
      widthFactor: TeiloComponentMetrics.skeletonReducedWidthFactor,
      heightFactor: 1,
      child: shimmer,
    );
    final reduced = MediaQuery.disableAnimationsOf(context);
    return SizedBox(
      width: widget.width,
      height: widget.height,
      child: ClipRRect(
        borderRadius: radius,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: base,
            borderRadius: radius,
            border: widget.paper
                ? null
                : Border.all(color: TeiloColors.lineHairline),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (reduced)
                Align(child: reducedBand)
              else
                AnimatedBuilder(
                  animation: _controller,
                  builder: (context, child) {
                    final x =
                        TeiloComponentMetrics.skeletonShimmerOrigin +
                        TeiloComponentMetrics.skeletonShimmerSpan *
                            _controller.value.clamp(0, 1);
                    return Align(alignment: Alignment(x, 0), child: child);
                  },
                  child: band,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
