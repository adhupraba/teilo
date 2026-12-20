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
  bool _configured = false;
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
    _reduced = motion.reducedMotion;
    if (_reduced) {
      _controller
        ..stop()
        ..value = 0.5;
      _configured = true;
      return;
    }
    if (_configured) {
      return;
    }
    _configured = true;
    _controller
      ..duration = motion.sweep
      ..repeat();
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
        ? TeiloColors.ink.withValues(alpha: 0.12)
        : TeiloColors.paper.withValues(alpha: 0.12);
    final transparent = base.withValues(alpha: 0);
    final radius = TeiloBorders.all(widget.borderRadius);
    final shimmer = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: <Color>[transparent, highlight, transparent],
          stops: const <double>[0.25, 0.5, 0.75],
        ),
      ),
    );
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
          child: _reduced
              ? Center(
                  child: FractionallySizedBox(widthFactor: 0.6, child: shimmer),
                )
              : AnimatedBuilder(
                  animation: _controller,
                  builder: (context, child) {
                    final alignment = Alignment(
                      -1.6 + 3.2 * _controller.value.clamp(0.0, 1.0),
                      0,
                    );
                    return Align(alignment: alignment, child: child);
                  },
                  child: FractionallySizedBox(
                    widthFactor: 0.55,
                    child: shimmer,
                  ),
                ),
        ),
      ),
    );
  }
}
