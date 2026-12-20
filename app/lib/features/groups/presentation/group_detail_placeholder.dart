import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/placeholder_scaffold.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Group detail route placeholder replaced by the real Group screen later.
class GroupDetailPlaceholderScreen extends StatelessWidget {
  /// Creates the group detail placeholder for [groupId].
  const new({super.key, required this.groupId, this.tab});

  /// Group identifier from the route path.
  final String groupId;

  /// Initial group tab from the route query or payments alias.
  final String? tab;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return PlaceholderScaffold(
      key: const Key('group-detail-placeholder'),
      title: l10n.groupDetailTitle,
      details: <Widget>[
        PlaceholderDetail(
          value: groupId,
          valueKey: const Key('group-detail-group-id'),
        ),
        if (tab != null)
          PlaceholderDetail(
            value: tab!,
            valueKey: const Key('group-detail-tab'),
          ),
      ],
    );
  }
}
