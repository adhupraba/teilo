import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/components/teilo_tile.dart';
import 'package:teilo/design/tokens/tokens.dart';

/// Empty-state card with a mono kicker, muted body copy and optional action.
class TeiloEmptyCard extends StatelessWidget {
  /// Creates a [TeiloEmptyCard] instance.
  const new(this.kicker, this.body, {super.key, this.action});

  /// Short kicker heading rendered uppercase mono.
  final String kicker;

  /// Supporting copy explaining the next action.
  final String body;

  /// Optional call-to-action widget, usually a signal TeiloKey.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return TeiloTile(
      padding: const EdgeInsets.all(TeiloSpacing.x9),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(kicker.toUpperCase(), style: TeiloTypography.labelMono),
          const SizedBox(height: TeiloSpacing.x5),
          Text(
            body,
            style: TeiloTypography.bodySmall.copyWith(
              fontSize: 13.5,
              height: 1.45,
              color: TeiloColors.muted,
            ),
          ),
          if (action != null) ...[
            const SizedBox(height: TeiloSpacing.x5),
            action!,
          ],
        ],
      ),
    );
  }
}
