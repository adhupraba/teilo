import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/placeholder_scaffold.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Group settings route placeholder replaced by the real screen later.
class GroupSettingsPlaceholderScreen extends StatelessWidget {
  /// Creates the group settings placeholder for [groupId].
  const new({super.key, required this.groupId});

  /// Group identifier from the route path.
  final String groupId;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return PlaceholderScaffold(
      key: const Key('group-settings-placeholder'),
      title: l10n.groupSettingsTitle,
      details: <Widget>[
        PlaceholderDetail(
          value: groupId,
          valueKey: const Key('group-settings-group-id'),
        ),
      ],
    );
  }
}
