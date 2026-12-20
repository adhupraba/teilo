import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/tokens/motion.dart';

/// Wraps a key, tile or control with the press scale feedback.
///
/// While pressed the child scales toward [pressedScale] (0.96 by default,
/// 0.98 is also supported) over [TeiloMotion.press] with the standard ease.
/// When [onTap] is provided the wrapper also handles taps. Under reduced
/// motion the scale snaps between states with zero duration instead of
/// animating.
class Pressable extends StatefulWidget {
  /// Creates a pressable scale wrapper around [child].
  const new({
    super.key,
    required this.child,
    this.onTap,
    this.pressedScale = 0.96,
    this.enabled = true,
  });

  /// Content that receives press feedback.
  final Widget child;

  /// Optional tap callback handled by the wrapper.
  final VoidCallback? onTap;

  /// Scale applied while pressed.
  final double pressedScale;

  /// Whether press feedback and [onTap] are active.
  final bool enabled;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  TeiloMotionData _motion = TeiloMotion.full;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motion = TeiloMotion.resolve(context);
  }

  @override
  void didUpdateWidget(Pressable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled && oldWidget.enabled) {
      _animatePressed(0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _setPressed(bool pressed) {
    if (!widget.enabled) {
      return;
    }
    _animatePressed(pressed ? 1.0 : 0.0);
  }

  void _animatePressed(double target) {
    if (_motion.press.inMicroseconds <= 0) {
      _controller.value = target;
      return;
    }
    _controller.animateTo(
      target,
      duration: _motion.press,
      curve: _motion.easeStandard,
    );
  }

  @override
  Widget build(BuildContext context) {
    final pressedScale = widget.pressedScale;
    final scaled = AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final progress = _controller.value.clamp(0.0, 1.0);
        return Transform.scale(
          scale: 1 + (pressedScale - 1) * progress,
          child: child,
        );
      },
    );

    final feedback = Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: widget.enabled ? (_) => _setPressed(true) : null,
      onPointerUp: widget.enabled ? (_) => _setPressed(false) : null,
      onPointerCancel: widget.enabled ? (_) => _setPressed(false) : null,
      child: widget.onTap == null
          ? scaled
          : GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.enabled ? widget.onTap : null,
              child: scaled,
            ),
    );
    return feedback;
  }
}
