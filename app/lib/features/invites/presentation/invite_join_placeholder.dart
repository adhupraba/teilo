import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/placeholder_scaffold.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Join group preview placeholder replaced by the real invite flow later.
class InviteJoinPlaceholderScreen extends StatelessWidget {
  /// Creates the invite join placeholder for [token].
  const new({super.key, required this.token});

  /// Invite token from the route path.
  final String token;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return PlaceholderScaffold(
      key: const Key('invite-join-placeholder'),
      title: l10n.joinInvitedTitle,
      details: <Widget>[
        PlaceholderDetail(
          value: token,
          valueKey: const Key('invite-join-token'),
        ),
      ],
    );
  }
}
