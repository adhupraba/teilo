import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/components/teilo_tile.dart';
import 'package:teilo/design/tokens/tokens.dart';

/// One participant segment in a [TeiloSplitBar].
class TeiloSplitSegment {
  /// Creates a [TeiloSplitSegment] instance.
  const new({required this.tone, required this.value, this.label});

  /// Participant tone colour.
  final TeiloTone tone;

  /// Relative share or fraction (non-negative); normalized to the bar width.
  final double value;

  /// Optional semantic label for this segment.
  final String? label;
}

/// Alias for [TeiloSplitSegment] used by split bar callers.
typedef TeiloSplitBarSegment = TeiloSplitSegment;

/// 10 px pill split bar with 3 px gaps and a 550 ms spring width tween.
class TeiloSplitBar extends StatefulWidget {
  /// Creates a [TeiloSplitBar] instance.
  const new(this.segments, {super.key, this.semanticLabel});

  /// Participant segments; non-positive segments are omitted.
  final List<TeiloSplitSegment> segments;

  /// Optional semantic overview label overriding the segment summary.
  final String? semanticLabel;

  @override
  State<TeiloSplitBar> createState() => _TeiloSplitBarState();
}

class _TeiloSplitBarState extends State<TeiloSplitBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  List<TeiloSplitSegment> _target = const <TeiloSplitSegment>[];
  List<double> _from = const <double>[];
  List<double> _to = const <double>[];
  bool _configured = false;
  bool _reduced = false;
  Curve _curve = TeiloMotion.full.easeStandard;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this);
    _setTargets(widget.segments, initial: true);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final motion = TeiloMotion.resolve(context);
    _curve = motion.springCurve;
    _controller.duration = motion.splitBar;
    final reduced = motion.reducedMotion;
    if (!_configured) {
      _configured = true;
      _reduced = reduced;
      if (reduced) {
        _controller.value = 1;
      } else {
        _controller
          ..value = 0
          ..forward(from: 0);
      }
      return;
    }
    if (reduced == _reduced) {
      return;
    }
    _reduced = reduced;
    if (reduced) {
      _controller
        ..stop()
        ..value = 1;
    }
  }

  @override
  void didUpdateWidget(TeiloSplitBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_sameSegments(oldWidget.segments, widget.segments)) {
      final motion = TeiloMotion.resolve(context);
      final current = _currentFractions();
      _setTargets(widget.segments, from: current);
      if (motion.reducedMotion || motion.splitBar.inMicroseconds <= 0) {
        _controller.value = 1;
      } else {
        _controller
          ..duration = motion.splitBar
          ..forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool _sameSegments(List<TeiloSplitSegment> a, List<TeiloSplitSegment> b) {
    if (a.length != b.length) {
      return false;
    }
    for (var i = 0; i < a.length; i++) {
      if (a[i].tone != b[i].tone ||
          a[i].value != b[i].value ||
          a[i].label != b[i].label) {
        return false;
      }
    }
    return true;
  }

  List<TeiloSplitSegment> _normalized(List<TeiloSplitSegment> segments) {
    final positive = segments.where((s) => s.value > 0).toList();
    if (positive.isEmpty) {
      return const <TeiloSplitSegment>[];
    }
    return positive;
  }

  List<double> _fractions(List<TeiloSplitSegment> positive) {
    if (positive.isEmpty) {
      return const <double>[];
    }
    final total = positive.fold<double>(0, (sum, s) => sum + s.value);
    if (total <= 0) {
      return List<double>.filled(positive.length, 0);
    }
    return positive.map((s) => s.value / total).toList();
  }

  void _setTargets(
    List<TeiloSplitSegment> segments, {
    bool initial = false,
    List<double>? from,
  }) {
    _target = _normalized(segments);
    _to = _fractions(_target);
    if (initial) {
      _from = List<double>.filled(_to.length, 0);
    } else {
      final resolved = from ?? List<double>.filled(_to.length, 0);
      _from = List<double>.generate(_to.length, (i) {
        return i < resolved.length ? resolved[i] : 0;
      });
    }
  }

  List<double> _currentFractions() {
    if (_to.isEmpty) {
      return const <double>[];
    }
    final t = _curve.transform(_controller.value.clamp(0, 1));
    return List<double>.generate(_to.length, (i) {
      final start = i < _from.length ? _from[i] : 0;
      return start + (_to[i] - start) * t;
    });
  }

  @override
  Widget build(BuildContext context) {
    final motion = TeiloMotion.resolve(context);
    final curve = motion.springCurve;
    final segments = _target;
    final total = segments.fold<double>(0, (sum, item) => sum + item.value);
    final label =
        widget.semanticLabel ??
        segments
            .map((s) {
              final percent = total <= 0 ? 0 : (s.value / total * 100).round();
              return s.label ?? '$percent%';
            })
            .join(', ');
    return Semantics(
      container: true,
      label: label,
      excludeSemantics: true,
      child: SizedBox(
        height: TeiloSizes.splitBarHeight,
        child: ClipRRect(
          borderRadius: TeiloBorders.all(TeiloRadii.pill),
          child: ColoredBox(
            key: const Key('teilo-split-bar-track'),
            color: TeiloColors.chartTrack,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.hasBoundedWidth
                    ? constraints.maxWidth
                    : 0.0;
                final count = segments.length;
                final gap = count > 1 ? TeiloSizes.splitBarGap : 0.0;
                final available = width - gap * (count - 1);
                return AnimatedBuilder(
                  animation: _controller,
                  builder: (context, _) {
                    final t = curve
                        .transform(_controller.value.clamp(0.0, 1.0))
                        .clamp(0.0, 1.0);
                    final children = <Widget>[];
                    for (var i = 0; i < count; i++) {
                      final start = i < _from.length ? _from[i] : 0;
                      final fraction = start + (_to[i] - start) * t;
                      final segmentWidth = available * fraction;
                      final tone = count == 1
                          ? TeiloTone.sig
                          : segments[i].tone;
                      children.add(
                        SizedBox(
                          width: segmentWidth < 0 ? 0 : segmentWidth,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: TeiloToneColors.fill(tone),
                            ),
                          ),
                        ),
                      );
                      if (i < count - 1) {
                        children.add(
                          const SizedBox(width: TeiloSizes.splitBarGap),
                        );
                      }
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: children,
                    );
                  },
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
