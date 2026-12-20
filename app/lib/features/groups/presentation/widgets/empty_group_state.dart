import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/components/components.dart';

/// Empty-state card used by the Group detail Expenses tab.
class EmptyGroupState extends StatelessWidget {
  /// Creates an empty state card.
  const new({
    super.key,
    required this.title,
    required this.body,
    this.actionLabel,
    this.actionKey,
    this.onAction,
  });

  /// Mono kicker heading.
  final String title;

  /// Supporting body copy.
  final String body;

  /// Optional signal key label.
  final String? actionLabel;

  /// Optional key applied to the action key.
  final Key? actionKey;

  /// Optional action invoked when the signal key is tapped.
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final label = actionLabel;
    final action = label == null || onAction == null
        ? null
        : Align(
            alignment: Alignment.centerLeft,
            child: IntrinsicWidth(
              child: TeiloKey(
                label,
                key: actionKey,
                variant: TeiloKeyVariant.signal,
                onTap: onAction,
              ),
            ),
          );
    return TeiloEmptyCard(title, body, action: action);
  }
}
