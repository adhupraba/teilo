import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/components/teilo_tile.dart';
import 'package:teilo/design/tokens/tokens.dart';

/// Full-width offline/retry strip card shown under a screen header.
class TeiloOfflineStrip extends StatelessWidget {
  /// Creates a [TeiloOfflineStrip] instance.
  const new(this.text, {super.key, this.error = false});

  /// Plain-language sync message passed by the caller.
  final String text;

  /// Whether this strip represents a retry/error condition.
  final bool error;

  @override
  Widget build(BuildContext context) {
    final accent = error ? TeiloColors.rose : TeiloColors.signal;
    final border = error
        ? TeiloColors.roseBorder35
        : TeiloColors.signalBorder42;
    final fill = error ? TeiloColors.roseTint08 : TeiloColors.signalTint12;
    return Semantics(
      container: true,
      liveRegion: true,
      label: text,
      excludeSemantics: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(
          horizontal: TeiloSpacing.x6,
          vertical: TeiloSpacing.x5,
        ),
        decoration: BoxDecoration(
          color: fill,
          borderRadius: TeiloBorders.all(TeiloRadii.key),
          border: Border.all(color: border),
        ),
        child: Row(
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: accent,
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: accent.withValues(alpha: 0.2),
                    spreadRadius: 3,
                  ),
                ],
              ),
            ),
            const SizedBox(width: TeiloSpacing.x4),
            Expanded(
              child: Text(
                text.toUpperCase(),
                style: TeiloTypography.labelMono.copyWith(
                  fontSize: 9,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 9 * 0.05,
                  height: 1.3,
                  color: TeiloColors.muted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
