import 'dart:math' as math;
import 'dart:ui' show PathMetrics;

import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/tokens/motion.dart';
import 'package:teilo/design/tokens/teilo_colors.dart';

/// Success check that draws its tick after a short delay via [PathMetrics].
///
/// The optional acid circle is painted immediately; the ink check draws over
/// [TeiloMotion.check] (500 ms) after [TeiloMotion.checkDelay] (80 ms) with
/// the standard ease. Under reduced motion the check is rendered complete and
/// static.
class DrawCheck extends StatefulWidget {
  /// Creates a drawn success check.
  const new({
    super.key,
    this.size = defaultSize,
    this.color = TeiloColors.ink,
    this.circleColor = TeiloColors.acid,
    this.strokeWidth,
    this.semanticLabel,
  });

  /// Default rendered extent in logical pixels.
  static const double defaultSize = 84;

  /// Rendered square extent in logical pixels.
  final double size;

  /// Stroke colour of the check mark.
  final Color color;

  /// Fill colour of the success circle, or null to omit the circle.
  final Color? circleColor;

  /// Optional check stroke width in logical pixels; defaults proportionally
  /// to [size].
  final double? strokeWidth;

  /// Optional semantics label for the check.
  final String? semanticLabel;

  @override
  State<DrawCheck> createState() => _DrawCheckState();
}

class _DrawCheckState extends State<DrawCheck>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  Animation<double> _animation = const AlwaysStoppedAnimation<double>(0);
  bool _configured = false;
  bool _wasReduced = false;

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
    final total = motion.checkDelay + motion.check;
    final delayFraction = total.inMicroseconds == 0
        ? 0.0
        : motion.checkDelay.inMicroseconds / total.inMicroseconds;
    _controller.duration = total;
    _animation = _controller.drive(
      CurveTween(
        curve: Interval(
          delayFraction.clamp(0.0, 1.0),
          1,
          curve: motion.easeStandard,
        ),
      ),
    );
    _configured = true;
    _wasReduced = false;
    if (total.inMicroseconds <= 0) {
      _controller.value = 1;
    } else {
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
    final motion = TeiloMotion.resolve(context);
    final strokeWidth = widget.strokeWidth ?? widget.size * (4.5 / 64);
    if (motion.reducedMotion) {
      return _buildPaint(1, strokeWidth);
    }
    return AnimatedBuilder(
      animation: _animation,
      builder: (context, child) =>
          _buildPaint(_animation.value.clamp(0.0, 1.0), strokeWidth),
    );
  }

  Widget _buildPaint(double progress, double strokeWidth) {
    final paint = CustomPaint(
      painter: DrawCheckPainter(
        progress: progress,
        size: widget.size,
        color: widget.color,
        circleColor: widget.circleColor,
        strokeWidth: strokeWidth,
      ),
    );
    final sized = SizedBox.square(dimension: widget.size, child: paint);
    if (widget.semanticLabel == null) {
      return sized;
    }
    return Semantics(label: widget.semanticLabel, child: sized);
  }
}

/// Custom painter that draws the success check using [PathMetrics].
class DrawCheckPainter extends CustomPainter {
  /// Creates a check painter at [progress] (`0..1`).
  const new({
    required this.progress,
    required this.size,
    required this.color,
    required this.circleColor,
    required this.strokeWidth,
  });

  /// Draw progress of the check path (`0` hidden, `1` complete).
  final double progress;

  /// Intended square extent in logical pixels.
  final double size;

  /// Stroke colour of the check mark.
  final Color color;

  /// Fill colour of the success circle, or null to omit it.
  final Color? circleColor;

  /// Logical stroke width for [size].
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size canvasSize) {
    final extent = math.min(canvasSize.width, canvasSize.height);
    if (extent <= 0) {
      return;
    }
    final scale = extent / 64;
    final center = Offset(extent / 2, extent / 2);
    if (circleColor != null) {
      canvas.drawCircle(
        center,
        30 * scale,
        Paint()
          ..color = circleColor!
          ..style = PaintingStyle.fill,
      );
    }

    final drawProgress = progress.clamp(0.0, 1.0);
    if (drawProgress <= 0) {
      return;
    }
    final path = Path()
      ..moveTo(20 * scale, 33 * scale)
      ..lineTo(28 * scale, 41 * scale)
      ..lineTo(44 * scale, 24 * scale);
    final metric = path.computeMetrics().firstOrNull;
    if (metric == null) {
      return;
    }
    final extracted = metric.extractPath(0, metric.length * drawProgress);
    final strokeScale = size > 0 ? extent / size : 1.0;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth * strokeScale
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(extracted, stroke);
  }

  @override
  bool shouldRepaint(covariant DrawCheckPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.size != size ||
        oldDelegate.color != color ||
        oldDelegate.circleColor != circleColor ||
        oldDelegate.strokeWidth != strokeWidth;
  }
}
