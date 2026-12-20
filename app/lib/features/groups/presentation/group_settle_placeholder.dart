import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/placeholder_scaffold.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Settle up route placeholder replaced by the real screen later.
class GroupSettlePlaceholderScreen extends StatelessWidget {
  /// Creates the settle up placeholder for [groupId].
  const new({super.key, required this.groupId});

  /// Group identifier from the route path.
  final String groupId;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return PlaceholderScaffold(
      key: const Key('group-settle-placeholder'),
      title: l10n.settleUpTitle,
      details: <Widget>[
        PlaceholderDetail(
          value: groupId,
          valueKey: const Key('group-settle-group-id'),
        ),
      ],
    );
  }
}
