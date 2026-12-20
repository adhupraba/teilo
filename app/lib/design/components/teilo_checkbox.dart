import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/components/teilo_tile.dart';
import 'package:teilo/design/tokens/tokens.dart';

/// 22 px rounded checkbox used in split participant rows.
class TeiloCheckbox extends StatelessWidget {
  /// Creates a [TeiloCheckbox] instance.
  const new(this.value, this.onChanged, {super.key, this.semanticLabel});

  /// Whether the checkbox is checked.
  final bool value;

  /// Called with the inverted value on tap.
  final ValueChanged<bool> onChanged;

  /// Optional accessibility label describing the checkbox.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final motion = TeiloMotion.resolve(context);
    final box = AnimatedContainer(
      duration: motion.standard,
      curve: motion.springCurve,
      width: TeiloComponentMetrics.checkboxSize,
      height: TeiloComponentMetrics.checkboxSize,
      decoration: BoxDecoration(
        color: value
            ? TeiloColors.signal
            : TeiloColors.paper.withValues(alpha: TeiloAlphas.none),
        borderRadius: TeiloBorders.all(TeiloRadii.checkbox),
        border: Border.all(
          color: value ? TeiloColors.signal : TeiloColors.lineStrong,
          width: TeiloComponentMetrics.checkboxBorderWidth,
        ),
      ),
      child: AnimatedScale(
        duration: motion.standard,
        curve: motion.springCurve,
        scale: value ? 1 : TeiloComponentMetrics.checkboxUncheckedScale,
        child: Opacity(
          opacity: value ? TeiloAlphas.full : TeiloAlphas.none,
          child: const Center(
            child: Icon(
              LucideIcons.check,
              size: TeiloComponentMetrics.checkboxCheckSize,
              color: TeiloColors.ink,
            ),
          ),
        ),
      ),
    );

    return TeiloInteractive(
      onTap: () => onChanged(!value),
      semanticLabel: semanticLabel,
      button: false,
      checked: value,
      pressedScale: TeiloComponentMetrics.pressedScaleCheckbox,
      borderRadius: TeiloBorders.all(TeiloRadii.checkbox),
      minWidth: TeiloSizes.minTouchTarget,
      minHeight: TeiloSizes.minTouchTarget,
      child: Center(child: box),
    );
  }
}
