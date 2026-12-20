import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/components/teilo_tile.dart';
import 'package:teilo/design/tokens/tokens.dart';

/// Group tile with a tone fill and either a curated glyph or monogram.
class TeiloGroupTile extends StatelessWidget {
  /// Creates a [TeiloGroupTile] instance.
  const new({
    super.key,
    this.code = '',
    this.tone = TeiloTone.paper,
    this.icon,
    this.size = TeiloSizes.groupTile,
  });

  /// Monogram (1–2 initials) shown when [icon] is null.
  final String code;

  /// Fill tone class.
  final TeiloTone tone;

  /// Optional curated group glyph.
  final IconData? icon;

  /// Square extent from [TeiloSizes.groupTile] family.
  final double size;

  @override
  Widget build(BuildContext context) {
    final double radius;
    final double fontSize;
    if (size == TeiloSizes.groupTileSmall) {
      radius = TeiloRadii.groupTileSmall;
      fontSize = 11;
    } else if (size == TeiloSizes.groupTileLarge) {
      radius = TeiloRadii.groupTileLarge;
      fontSize = 21;
    } else if (size == TeiloSizes.groupTileXl) {
      radius = TeiloRadii.groupTileXl;
      fontSize = 28;
    } else {
      radius = TeiloRadii.groupTile;
      fontSize = 15;
    }
    final iconSize = size >= TeiloSizes.groupTileLarge
        ? size * 0.5
        : size * 51 / 110;
    final foreground = TeiloToneColors.foreground(tone);
    final Widget content;
    if (icon != null) {
      content = Icon(icon, size: iconSize, color: foreground);
    } else {
      content = FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          code.toUpperCase(),
          maxLines: 1,
          style: TextStyle(
            fontFamily: TeiloTypography.fontFamilyDisplay,
            fontVariations: const <FontVariation>[FontVariation('wdth', 90)],
            fontWeight: FontWeight.w800,
            fontSize: fontSize,
            letterSpacing: -0.02 * fontSize,
            height: 1,
            color: foreground,
          ),
        ),
      );
    }
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.12),
      decoration: BoxDecoration(
        color: TeiloToneColors.fill(tone),
        borderRadius: TeiloBorders.all(radius),
      ),
      alignment: Alignment.center,
      child: content,
    );
  }
}
