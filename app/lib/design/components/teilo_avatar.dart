import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/components/teilo_tile.dart';
import 'package:teilo/design/tokens/tokens.dart';

/// Initials-only avatar tile with deterministic tone and token sizes.
class TeiloAvatar extends StatelessWidget {
  /// Creates a [TeiloAvatar] instance.
  const new(
    this.initials,
    this.tone, {
    super.key,
    this.size = TeiloSizes.avatar,
  });

  /// Initials shown uppercase inside the tile.
  final String initials;

  /// Deterministic tone class (`sig`, `paper`, `acid`, `rose`, `dim`).
  final TeiloTone tone;

  /// Rendered square extent; defaults to 38 px ([TeiloSizes.avatar]).
  final double size;

  @override
  Widget build(BuildContext context) {
    final radius = switch (size) {
      TeiloSizes.avatarSmall => TeiloRadii.avatarSmall,
      TeiloSizes.avatarLarge => TeiloRadii.avatarLarge,
      _ => TeiloRadii.avatar,
    };
    final fontSize = switch (size) {
      TeiloSizes.avatarSmall => 9.0,
      TeiloSizes.avatarLarge => 18.0,
      _ => 12.0,
    };
    final foreground = TeiloToneColors.foreground(tone);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: TeiloToneColors.fill(tone),
        borderRadius: TeiloBorders.all(radius),
      ),
      alignment: Alignment.center,
      child: Padding(
        padding: EdgeInsets.all(size * 0.12),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            initials.toUpperCase(),
            maxLines: 1,
            style: TextStyle(
              fontFamily: TeiloTypography.fontFamilyDisplay,
              fontSize: fontSize,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.01 * fontSize,
              height: 1,
              color: foreground,
            ),
          ),
        ),
      ),
    );
  }
}
