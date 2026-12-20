import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/tokens/motion.dart';
import 'package:teilo/design/tokens/sizes.dart';
import 'package:teilo/design/tokens/teilo_colors.dart';

/// Flashes its child with the acid new/updated highlight and an inset bar.
///
/// A flash plays when [highlight] is true on mount, when [highlight] changes
/// from false to true, or when [trigger] changes between updates. It uses
/// [TeiloMotion.flash] (1.7 s) with the standard ease and fades both the
/// `acid.flash28` background and the inset [TeiloSizes.flashBarWidth] acid bar.
/// Under reduced motion the child is rendered without a flash animation.
class FlashOnChange extends StatefulWidget {
  /// Creates a flashing wrapper around [child].
  const new({
    super.key,
    required this.child,
    this.trigger,
    this.highlight = false,
    this.borderRadius,
  });

  /// Row or content to highlight.
  final Widget child;

  /// Optional value whose change triggers a flash.
  final Object? trigger;

  /// When true on mount or when toggled to true, plays a flash.
  final bool highlight;

  /// Optional corner radius for the flash background.
  final BorderRadiusGeometry? borderRadius;

  @override
  State<FlashOnChange> createState() => _FlashOnChangeState();
}

class _FlashOnChangeState extends State<FlashOnChange>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  Animation<double> _animation = const AlwaysStoppedAnimation<double>(1);
  bool _configured = false;
  bool _wasReduced = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, value: 1);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final motion = TeiloMotion.resolve(context);
    if (motion.reducedMotion) {
      if (!_wasReduced) {
        _controller
          ..stop()
          ..value = 1;
      }
      _wasReduced = true;
      _configured = false;
      return;
    }
    if (_configured && !_wasReduced) {
      return;
    }
    _controller.duration = motion.flash;
    _animation = _controller.drive(CurveTween(curve: motion.easeStandard));
    _controller.value = 1;
    _configured = true;
    _wasReduced = false;
    if (widget.highlight) {
      _startFlash();
    }
  }

  @override
  void didUpdateWidget(FlashOnChange oldWidget) {
    super.didUpdateWidget(oldWidget);
    final triggerChanged = widget.trigger != oldWidget.trigger;
    final highlightBecameTrue = widget.highlight && !oldWidget.highlight;
    if (triggerChanged || highlightBecameTrue) {
      _startFlash();
    }
  }

  void _startFlash() {
    if (_wasReduced || _controller.duration == null) {
      return;
    }
    if (_controller.duration!.inMicroseconds <= 0) {
      _controller.value = 1;
      return;
    }
    _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final motion = TeiloMotion.resolve(context);
    if (motion.reducedMotion) {
      return widget.child;
    }
    return AnimatedBuilder(
      animation: _animation,
      child: widget.child,
      builder: (context, child) {
        final progress = _animation.value.clamp(0.0, 1.0);
        if (progress >= 1.0) {
          return child!;
        }
        final background = TeiloColors.acidFlash28.withValues(
          alpha: TeiloColors.acidFlash28.a * (1 - progress),
        );
        final barColor = TeiloColors.acid.withValues(alpha: 1 - progress);
        final content = Stack(
          children: [
            child!,
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: TeiloSizes.flashBarWidth,
              child: IgnorePointer(child: ColoredBox(color: barColor)),
            ),
          ],
        );
        final shaped = widget.borderRadius == null
            ? content
            : ClipRRect(borderRadius: widget.borderRadius!, child: content);
        return DecoratedBox(
          decoration: BoxDecoration(
            color: background,
            borderRadius: widget.borderRadius,
          ),
          child: shaped,
        );
      },
    );
  }
}
