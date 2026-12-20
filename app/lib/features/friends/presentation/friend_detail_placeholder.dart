import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/placeholder_scaffold.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Friend detail route placeholder replaced by the real screen later.
class FriendDetailPlaceholderScreen extends StatelessWidget {
  /// Creates the friend detail placeholder for [userId].
  const new({super.key, required this.userId});

  /// Friend user identifier from the route path.
  final String userId;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return PlaceholderScaffold(
      key: const Key('friend-detail-placeholder'),
      title: l10n.friendDetailTitle,
      details: <Widget>[
        PlaceholderDetail(
          value: userId,
          valueKey: const Key('friend-detail-user-id'),
        ),
      ],
    );
  }
}
