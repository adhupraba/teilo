import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/placeholder_scaffold.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Left group read-only detail placeholder replaced by the real screen later.
class LeftGroupDetailPlaceholderScreen extends StatelessWidget {
  /// Creates the left group detail placeholder for [groupId].
  const new({super.key, required this.groupId});

  /// Group identifier from the route path.
  final String groupId;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return PlaceholderScaffold(
      key: const Key('left-group-detail-placeholder'),
      title: l10n.leftGroupsTitle,
      details: <Widget>[
        PlaceholderDetail(
          value: groupId,
          valueKey: const Key('left-group-detail-group-id'),
        ),
      ],
    );
  }
}
