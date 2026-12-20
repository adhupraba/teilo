import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/money/money.dart';
import 'package:teilo/core/money/money_formatter.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/motion/tween_number.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// One labelled stat row with a tabular amount, percentage and [TeiloStatBar].
///
/// The amount and percentage tween over 640 ms when their target values change
/// and render statically on first paint. Under reduced motion values settle
/// immediately. The whole row exposes a single text-alternative semantic label
/// containing the name, formatted amount, currency and percentage.
class GroupStatsBarRow extends StatelessWidget {
  /// Creates a stat bar row.
  const new({
    super.key,
    required this.leading,
    required this.label,
    required this.amountMinor,
    required this.currency,
    required this.percent,
    required this.barFraction,
    required this.leadingFill,
    required this.semanticLabel,
    this.amountKey,
    this.percentKey,
    this.barKey,
  });

  /// Leading code tile or avatar identifying the row.
  final Widget leading;

  /// Category or member display name.
  final String label;

  /// Target row amount in group minor units.
  final int amountMinor;

  /// Group currency metadata used to format [amountMinor].
  final Currency currency;

  /// Target rounded percentage of total spending.
  final int percent;

  /// Bar fill fraction relative to the leading item (`0..1`).
  final double barFraction;

  /// Whether this row is the leading item and uses the acid bar fill.
  final bool leadingFill;

  /// Accessibility label for the row and its chart bar text alternative.
  final String semanticLabel;

  /// Optional key applied to the tweened amount text.
  final Key? amountKey;

  /// Optional key applied to the tweened percentage text.
  final Key? percentKey;

  /// Optional key applied to the [TeiloStatBar].
  final Key? barKey;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    String formatAmount(int value) {
      return MoneyFormatter.format(
        Money(minorUnits: value.abs(), currency: currency),
        locale: 'en_US',
      );
    }

    return Semantics(
      container: true,
      label: semanticLabel,
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: TeiloSpacing.x4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              children: <Widget>[
                leading,
                const SizedBox(width: TeiloSpacing.x5),
                Expanded(
                  child: Row(
                    children: <Widget>[
                      Flexible(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TeiloTypography.bodyTileTitle,
                        ),
                      ),
                      const SizedBox(width: TeiloSpacing.x4),
                      TweenedNumber(
                        percent,
                        l10n.groupStatsPercent,
                        key: percentKey,
                        style: TeiloTypography.labelMonoSmall.copyWith(
                          color: TeiloColors.faint,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: TeiloSpacing.x4),
                TweenedNumber(
                  amountMinor,
                  formatAmount,
                  key: amountKey,
                  style: TeiloTypography.rowAmount,
                ),
              ],
            ),
            const SizedBox(height: TeiloSpacing.x4),
            TeiloStatBar(
              barFraction,
              key: barKey,
              leading: leadingFill,
              semanticLabel: semanticLabel,
            ),
          ],
        ),
      ),
    );
  }
}
