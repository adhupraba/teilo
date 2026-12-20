import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/placeholder_scaffold.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Members and invites route placeholder replaced by the real screen later.
class GroupMembersPlaceholderScreen extends StatelessWidget {
  /// Creates the group members placeholder for [groupId].
  const new({super.key, required this.groupId});

  /// Group identifier from the route path.
  final String groupId;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return PlaceholderScaffold(
      key: const Key('group-members-placeholder'),
      title: l10n.membersInvitesTitle,
      details: <Widget>[
        PlaceholderDetail(
          value: groupId,
          valueKey: const Key('group-members-group-id'),
        ),
      ],
    );
  }
}
