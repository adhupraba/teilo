import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/components/teilo_tile.dart';
import 'package:teilo/design/tokens/tokens.dart';

/// Two-letter category code tile tinted by [TeiloTone].
class TeiloCategoryTile extends StatelessWidget {
  /// Creates a [TeiloCategoryTile] instance.
  const new(
    this.code,
    this.tone, {
    super.key,
    this.size = TeiloSizes.categoryTile,
  });

  /// Two-letter category or payment code (e.g. `FD`, `LINK`).
  final String code;

  /// Tone class used for the tinted background, border and text.
  final TeiloTone tone;

  /// Square extent; 38 px default, 24 px small.
  final double size;

  @override
  Widget build(BuildContext context) {
    final small = size <= TeiloSizes.categoryTileSmall;
    final radius = small
        ? TeiloRadii.categoryTileSmall
        : TeiloRadii.categoryTile;
    final fontSize = small ? 8.0 : size * 10 / 38;
    final Color textColor;
    final Color fill;
    final Color border;
    if (tone == TeiloTone.code) {
      fill = TeiloColors.panel2;
      border = TeiloColors.lineHairline;
      textColor = TeiloColors.muted;
    } else {
      fill = TeiloToneColors.tint(tone);
      border = TeiloToneColors.border(tone);
      textColor = TeiloToneColors.fill(tone);
    }
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.12),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: TeiloBorders.all(radius),
        border: Border.all(color: border),
      ),
      alignment: Alignment.center,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          code.toUpperCase(),
          maxLines: 1,
          style: TeiloTypography.labelMono.copyWith(
            fontSize: fontSize,
            fontWeight: FontWeight.w700,
            letterSpacing: fontSize * 0.04,
            height: 1,
            color: textColor,
          ),
        ),
      ),
    );
  }
}
