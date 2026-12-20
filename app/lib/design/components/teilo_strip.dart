import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/components/teilo_tile.dart';
import 'package:teilo/design/tokens/tokens.dart';

/// Full-width offline/retry strip card shown under a screen header.
class TeiloOfflineStrip extends StatelessWidget {
  /// Creates a [TeiloOfflineStrip] instance.
  const new(this.text, {super.key, this.error = false});

  /// Plain-language sync message passed by the caller.
  final String text;

  /// Whether this strip represents a retry/error condition. Per `ui-spec.md`
  /// §4, both offline and retrying strips use the signal-tinted treatment.
  final bool error;

  @override
  Widget build(BuildContext context) {
    const accent = TeiloColors.signal;
    const border = TeiloColors.signalBorder42;
    const fill = TeiloColors.signalTint12;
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
              width: TeiloComponentMetrics.dotSize,
              height: TeiloComponentMetrics.dotSize,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: accent,
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: accent.withValues(alpha: TeiloAlphas.halo),
                    spreadRadius: TeiloComponentMetrics.dotHaloSpread,
                  ),
                ],
              ),
            ),
            const SizedBox(width: TeiloSpacing.x4),
            Expanded(
              child: Text(
                text.toUpperCase(),
                style: TeiloTypography.stripLabel,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
