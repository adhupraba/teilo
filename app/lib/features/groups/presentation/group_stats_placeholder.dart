import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/placeholder_scaffold.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Group stats route placeholder replaced by the real screen later.
class GroupStatsPlaceholderScreen extends StatelessWidget {
  /// Creates the group stats placeholder for [groupId].
  const new({super.key, required this.groupId});

  /// Group identifier from the route path.
  final String groupId;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return PlaceholderScaffold(
      key: const Key('group-stats-placeholder'),
      title: l10n.groupStatsTitle,
      details: <Widget>[
        PlaceholderDetail(
          value: groupId,
          valueKey: const Key('group-stats-group-id'),
        ),
      ],
    );
  }
}
