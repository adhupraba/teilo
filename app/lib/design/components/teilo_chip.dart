import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/components/teilo_tile.dart';
import 'package:teilo/design/tokens/tokens.dart';

/// 24 px friend balance chip (`label.amountChip`) with semantic money tint.
class TeiloBalanceChip extends StatelessWidget {
  /// Creates a [TeiloBalanceChip] instance.
  const new(this.text, this.tone, {super.key});

  /// Formatted signed amount text.
  final String text;

  /// Tone class: `acid` positive, `rose` negative, others neutral.
  final TeiloTone tone;

  @override
  Widget build(BuildContext context) {
    final Color foreground;
    final Color fill;
    final Color border;
    switch (tone) {
      case TeiloTone.acid:
        foreground = TeiloColors.acid;
        fill = TeiloColors.acidTint07;
        border = TeiloColors.acidBorder30;
      case TeiloTone.rose:
        foreground = TeiloColors.rose;
        fill = TeiloColors.roseTint08;
        border = TeiloColors.roseBorder35;
      case TeiloTone.sig:
      case TeiloTone.paper:
      case TeiloTone.dim:
      case TeiloTone.code:
        foreground = TeiloColors.faint;
        fill = TeiloColors.panel2;
        border = TeiloColors.lineHairline;
    }
    return Container(
      height: TeiloComponentMetrics.chipHeight,
      padding: const EdgeInsets.symmetric(
        horizontal: TeiloComponentMetrics.chipPaddingHorizontal,
      ),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: TeiloBorders.all(TeiloRadii.sm),
        border: Border.all(color: border),
      ),
      alignment: Alignment.center,
      child: Text(
        text,
        maxLines: 1,
        softWrap: false,
        style: TeiloTypography.labelAmountChip.copyWith(color: foreground),
      ),
    );
  }
}
