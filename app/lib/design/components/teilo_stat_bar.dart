import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/components/teilo_tile.dart';
import 'package:teilo/design/tokens/tokens.dart';

/// 8 px stat track with a scaleX reveal; leading fills use acid.
class TeiloStatBar extends StatefulWidget {
  /// Creates a [TeiloStatBar] instance.
  const new(this.value, {super.key, this.leading = false, this.semanticLabel});

  /// Fraction of the track to fill (`0..1`).
  final double value;

  /// Whether this is the leading item (acid fill instead of signal).
  final bool leading;

  /// Optional semantic label for the bar.
  final String? semanticLabel;

  @override
  State<TeiloStatBar> createState() => _TeiloStatBarState();
}

class _TeiloStatBarState extends State<TeiloStatBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late Animation<double> _animation;
  bool _configured = false;
  bool _reduced = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this);
    _animation = const AlwaysStoppedAnimation<double>(0);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final motion = TeiloMotion.resolve(context);
    _reduced = motion.reducedMotion;
    _controller.duration = motion.barGrowX;
    _animation = _controller.drive(CurveTween(curve: motion.easeStandard));
    if (_reduced) {
      _controller.value = 1;
      return;
    }
    if (!_configured) {
      _configured = true;
      _controller.forward(from: 0);
    }
  }

  @override
  void didUpdateWidget(TeiloStatBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value && !_reduced) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final value = widget.value.clamp(0.0, 1.0);
    final fill = widget.leading ? TeiloColors.acid : TeiloColors.signal;
    return Semantics(
      container: true,
      label: widget.semanticLabel ?? '${(value * 100).round()}%',
      excludeSemantics: true,
      child: SizedBox(
        height: TeiloSizes.statBarHeight,
        width: double.infinity,
        child: ClipRRect(
          borderRadius: TeiloBorders.all(TeiloRadii.pill),
          child: ColoredBox(
            key: const Key('teilo-stat-bar-track'),
            color: TeiloColors.chartTrack,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.hasBoundedWidth
                    ? constraints.maxWidth
                    : 0.0;
                return Stack(
                  children: [
                    AnimatedBuilder(
                      animation: _animation,
                      builder: (context, child) {
                        final progress =
                            value * _animation.value.clamp(0.0, 1.0);
                        return Transform.scale(
                          scaleX: progress,
                          alignment: Alignment.centerLeft,
                          child: child,
                        );
                      },
                      child: SizedBox(
                        width: width,
                        height: TeiloSizes.statBarHeight,
                        child: DecoratedBox(
                          decoration: BoxDecoration(color: fill),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
