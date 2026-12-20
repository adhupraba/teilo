import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/placeholder_scaffold.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Activity tab root placeholder replaced by the real Activity screen later.
class ActivityPlaceholderScreen extends StatelessWidget {
  /// Creates the activity placeholder screen.
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return PlaceholderScaffold(
      key: const Key('activity-placeholder'),
      listKey: const Key('activity-scroll'),
      title: l10n.tabActivity,
      fillerCount: 16,
    );
  }
}
