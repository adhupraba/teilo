import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/placeholder_scaffold.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Friends tab root placeholder replaced by the real Friends screen later.
class FriendsPlaceholderScreen extends StatelessWidget {
  /// Creates the friends placeholder screen.
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return PlaceholderScaffold(
      key: const Key('friends-placeholder'),
      listKey: const Key('friends-scroll'),
      title: l10n.tabFriends,
      fillerCount: 16,
    );
  }
}
