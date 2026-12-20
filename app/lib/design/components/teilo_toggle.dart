import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/components/teilo_tile.dart';
import 'package:teilo/design/tokens/tokens.dart';

/// 50×30 switch with a 22 px knob springing 20 px to the right when on.
class TeiloToggle extends StatelessWidget {
  /// Creates a [TeiloToggle] instance.
  const new(this.value, this.onChanged, {super.key, this.semanticLabel});

  /// Current on/off value.
  final bool value;

  /// Called with the inverted value on tap.
  final ValueChanged<bool> onChanged;

  /// Optional accessibility label describing the switch.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final motion = TeiloMotion.resolve(context);
    final track = AnimatedContainer(
      duration: motion.quick,
      curve: motion.easeStandard,
      width: TeiloComponentMetrics.toggleTrackWidth,
      height: TeiloComponentMetrics.toggleTrackHeight,
      decoration: BoxDecoration(
        color: value ? TeiloColors.signal : TeiloColors.panel2,
        borderRadius: TeiloBorders.all(TeiloRadii.pill),
        border: Border.all(
          color: value ? TeiloColors.signal : TeiloColors.lineStrong,
        ),
      ),
      child: Stack(
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween<double>(
              end: value ? TeiloComponentMetrics.toggleKnobTravel : 0,
            ),
            duration: motion.pop,
            curve: motion.springCurve,
            builder: (context, translation, child) {
              return Transform.translate(
                offset: Offset(translation, 0),
                child: child,
              );
            },
            child: Padding(
              padding: const EdgeInsets.only(
                left: TeiloComponentMetrics.toggleKnobInset,
                top: TeiloComponentMetrics.toggleKnobInset,
              ),
              child: AnimatedContainer(
                duration: motion.quick,
                curve: motion.easeStandard,
                width: TeiloComponentMetrics.toggleKnob,
                height: TeiloComponentMetrics.toggleKnob,
                decoration: BoxDecoration(
                  color: value ? TeiloColors.ink : TeiloColors.paper,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
        ],
      ),
    );

    return TeiloInteractive(
      onTap: () => onChanged(!value),
      semanticLabel: semanticLabel,
      button: false,
      toggled: value,
      borderRadius: TeiloBorders.all(TeiloRadii.pill),
      minWidth: TeiloSizes.minTouchTarget,
      minHeight: TeiloSizes.minTouchTarget,
      child: SizedBox(
        width: TeiloComponentMetrics.toggleTrackWidth,
        child: Center(child: track),
      ),
    );
  }
}
