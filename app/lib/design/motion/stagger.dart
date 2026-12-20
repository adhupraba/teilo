import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/tokens/motion.dart';

/// Staggered rise-and-fade entrance for headers, sections and list rows.
///
/// Each child rises [StaggeredEntrance.riseDistance] logical pixels while
/// fading in over the platform content-entrance duration. [index] delays the
/// start by [TeiloMotion.stagger] per step, capped at [maxDelayIndex] (8 by
/// default).
/// The entrance plays once per mount and is never replayed by rebuilds.
/// Under reduced motion the child is returned without animation.
class StaggeredEntrance extends StatefulWidget {
  /// Creates a staggered entrance for [index] around [child].
  const new(
    this.index,
    this.child, {
    super.key,
    this.maxDelayIndex = TeiloMotion.maxStaggerIndex,
  });

  /// Logical rise distance from below in logical pixels.
  static const double riseDistance = 18;

  /// Zero-based position of this child in the entrance stagger.
  final int index;

  /// Child revealed by the entrance.
  final Widget child;

  /// Maximum index that contributes to the per-child delay.
  final int maxDelayIndex;

  @override
  State<StaggeredEntrance> createState() => _StaggeredEntranceState();
}

class _StaggeredEntranceState extends State<StaggeredEntrance>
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
        _controller.stop();
      }
      _wasReduced = true;
      _configured = false;
      return;
    }
    if (_configured && !_wasReduced) {
      return;
    }

    final isIos = defaultTargetPlatform == TargetPlatform.iOS;
    final delay =
        TeiloMotion.stagger * widget.index.clamp(0, widget.maxDelayIndex);
    final entranceDuration = isIos ? motion.contentIos : motion.contentAndroid;
    final curve = isIos ? motion.easeStandard : motion.emphasizedCurve;
    final total = delay + entranceDuration;
    final delayFraction = total.inMicroseconds == 0
        ? 0.0
        : delay.inMicroseconds / total.inMicroseconds;
    _controller.duration = total;
    _animation = _controller.drive(
      CurveTween(
        curve: Interval(delayFraction.clamp(0.0, 1.0), 1, curve: curve),
      ),
    );
    _configured = true;
    _wasReduced = false;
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
    return FadeTransition(
      opacity: _animation,
      child: AnimatedBuilder(
        animation: _animation,
        child: widget.child,
        builder: (context, child) {
          final progress = _animation.value.clamp(0.0, 1.0);
          return Transform.translate(
            offset: Offset(0, StaggeredEntrance.riseDistance * (1 - progress)),
            child: child,
          );
        },
      ),
    );
  }
}
