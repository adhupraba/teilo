import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/components/teilo_tile.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Inline −/value/+ pill stepper for percent, shares, exact and payer rows.
class TeiloStepper extends StatelessWidget {
  /// Creates a [TeiloStepper] instance.
  const new(
    this.display,
    this.onDec,
    this.onInc, {
    super.key,
    this.canDec = true,
    this.canInc = true,
    this.decSemanticLabel,
    this.incSemanticLabel,
  });

  /// Formatted current value shown between the buttons.
  final String display;

  /// Decrement callback.
  final VoidCallback onDec;

  /// Increment callback.
  final VoidCallback onInc;

  /// Whether decrement is enabled.
  final bool canDec;

  /// Whether increment is enabled.
  final bool canInc;

  /// Optional accessibility label for the decrement button.
  final String? decSemanticLabel;

  /// Optional accessibility label for the increment button.
  final String? incSemanticLabel;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final decLabel = decSemanticLabel ?? l10n?.stepperDecrease ?? '';
    final incLabel = incSemanticLabel ?? l10n?.stepperIncrease ?? '';
    Widget button({
      required Key key,
      required IconData icon,
      required bool enabled,
      required VoidCallback onTap,
      required String? semanticLabel,
    }) {
      final color = enabled ? TeiloColors.paper : TeiloColors.faint;
      return TeiloInteractive(
        key: key,
        onTap: enabled ? onTap : null,
        enabled: enabled,
        semanticLabel: semanticLabel,
        borderRadius: TeiloBorders.all(TeiloRadii.sm),
        pressedScale: TeiloComponentMetrics.pressedScaleStepper,
        minWidth: TeiloSizes.minTouchTarget,
        minHeight: TeiloSizes.minTouchTarget,
        child: SizedBox(
          width: TeiloSizes.keySmall,
          height: TeiloSizes.keySmall,
          child: Center(
            child: Icon(icon, size: TeiloSizes.iconSmall, color: color),
          ),
        ),
      );
    }

    const valueStyle = TeiloTypography.stepperValue;

    return Container(
      decoration: BoxDecoration(
        color: TeiloColors.graphite,
        borderRadius: TeiloBorders.all(TeiloRadii.step),
        border: Border.all(color: TeiloColors.lineHairline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          button(
            key: const Key('teilo-stepper-dec'),
            icon: LucideIcons.minus,
            enabled: canDec,
            onTap: onDec,
            semanticLabel: decLabel,
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: TeiloComponentMetrics.stepperValueMinWidth,
            ),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(display, maxLines: 1, style: valueStyle),
              ),
            ),
          ),
          button(
            key: const Key('teilo-stepper-inc'),
            icon: LucideIcons.plus,
            enabled: canInc,
            onTap: onInc,
            semanticLabel: incLabel,
          ),
        ],
      ),
    );
  }
}
