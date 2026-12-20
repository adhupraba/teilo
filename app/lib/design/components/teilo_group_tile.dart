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
    final TextStyle monogramStyle;
    if (size == TeiloSizes.groupTileSmall) {
      radius = TeiloRadii.groupTileSmall;
      monogramStyle = TeiloTypography.groupTileMonogramSmall;
    } else if (size == TeiloSizes.groupTileLarge) {
      radius = TeiloRadii.groupTileLarge;
      monogramStyle = TeiloTypography.groupTileMonogramLarge;
    } else if (size == TeiloSizes.groupTileXl) {
      radius = TeiloRadii.groupTileXl;
      monogramStyle = TeiloTypography.groupTileMonogramXl;
    } else {
      radius = TeiloRadii.groupTile;
      monogramStyle = TeiloTypography.groupTileMonogram;
    }
    final iconSize = size >= TeiloSizes.groupTileLarge
        ? size * TeiloComponentMetrics.groupTileIconFactorLarge
        : size * TeiloComponentMetrics.groupTileIconFactor;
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
          style: monogramStyle.copyWith(color: foreground),
        ),
      );
    }
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * TeiloComponentMetrics.tileInsetFactor),
      decoration: BoxDecoration(
        color: TeiloToneColors.fill(tone),
        borderRadius: TeiloBorders.all(radius),
      ),
      alignment: Alignment.center,
      child: content,
    );
  }
}
