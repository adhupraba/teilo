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
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        color: value
            ? TeiloColors.signal
            : TeiloColors.paper.withValues(alpha: 0),
        borderRadius: TeiloBorders.all(7),
        border: Border.all(
          color: value ? TeiloColors.signal : TeiloColors.lineStrong,
          width: 1.5,
        ),
      ),
      child: AnimatedScale(
        duration: motion.standard,
        curve: motion.springCurve,
        scale: value ? 1 : 0.4,
        child: Opacity(
          opacity: value ? 1 : 0,
          child: const Center(
            child: Icon(LucideIcons.check, size: 12, color: TeiloColors.ink),
          ),
        ),
      ),
    );

    return TeiloInteractive(
      onTap: () => onChanged(!value),
      semanticLabel: semanticLabel,
      button: false,
      checked: value,
      pressedScale: 0.92,
      borderRadius: TeiloBorders.all(TeiloRadii.md),
      minWidth: TeiloSizes.minTouchTarget,
      minHeight: TeiloSizes.minTouchTarget,
      child: Center(child: box),
    );
  }
}
