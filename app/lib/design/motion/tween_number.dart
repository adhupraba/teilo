import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/tokens/motion.dart';

/// Animates an integer from its previous value to [value] with [IntTween].
///
/// First paint renders [value] statically without counting up from zero. When
/// [value] changes the tween retargets from the currently displayed integer
/// rather than restarting from zero. Under reduced motion the final value is
/// rendered immediately.
class TweenedNumber extends StatefulWidget {
  /// Creates a tweened integer display.
  const new(
    this.value,
    this.formatter, {
    super.key,
    this.duration,
    this.style,
    this.textAlign,
  });

  /// Target integer value.
  final int value;

  /// Formats the currently displayed integer for rendering.
  final String Function(int value) formatter;

  /// Optional override for the count-up duration; defaults to
  /// [TeiloMotion.count].
  final Duration? duration;

  /// Optional text style for the rendered number.
  final TextStyle? style;

  /// Optional alignment of the rendered number.
  final TextAlign? textAlign;

  @override
  State<TweenedNumber> createState() => _TweenedNumberState();
}

class _TweenedNumberState extends State<TweenedNumber>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late IntTween _tween;
  Curve _curve = TeiloMotion.countCurve;
  bool _reducedMotion = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, value: 1);
    _tween = IntTween(begin: widget.value, end: widget.value);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final motion = TeiloMotion.resolve(context);
    _curve = motion.countCurve;
    final reduced = motion.reducedMotion;
    if (reduced && !_reducedMotion) {
      _snapTo(widget.value);
    }
    _reducedMotion = reduced;
  }

  @override
  void didUpdateWidget(TweenedNumber oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value == oldWidget.value) {
      return;
    }
    final targetDuration = widget.duration ?? TeiloMotion.count;
    final current = _reducedMotion
        ? oldWidget.value
        : _tween.transform(_curve.transform(_controller.value.clamp(0.0, 1.0)));
    if (_reducedMotion ||
        targetDuration.inMicroseconds <= 0 ||
        current == widget.value) {
      _snapTo(widget.value);
      return;
    }
    _tween = IntTween(begin: current, end: widget.value);
    _controller.duration = targetDuration;
    _controller.forward(from: 0);
  }

  void _snapTo(int value) {
    _controller
      ..stop()
      ..value = 1;
    _tween = IntTween(begin: value, end: value);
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
      return Text(
        widget.formatter(widget.value),
        style: widget.style,
        textAlign: widget.textAlign,
      );
    }
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final progress = motion.countCurve.transform(
          _controller.value.clamp(0.0, 1.0),
        );
        final displayed = _tween.transform(progress);
        return Text(
          widget.formatter(displayed),
          style: widget.style,
          textAlign: widget.textAlign,
        );
      },
    );
  }
}
