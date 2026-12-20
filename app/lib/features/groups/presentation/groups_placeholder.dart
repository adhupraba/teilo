import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/placeholder_scaffold.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Groups tab root placeholder replaced by the real Groups screen later.
class GroupsPlaceholderScreen extends StatelessWidget {
  /// Creates the groups placeholder screen.
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return PlaceholderScaffold(
      key: const Key('groups-placeholder'),
      listKey: const Key('groups-scroll'),
      title: l10n.tabGroups,
      fillerCount: 16,
    );
  }
}
