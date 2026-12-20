import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/placeholder_scaffold.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Invite expired/error placeholder replaced by the real invite error screen.
class JoinErrorPlaceholderScreen extends StatelessWidget {
  /// Creates the join error placeholder screen.
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return PlaceholderScaffold(
      key: const Key('join-error-placeholder'),
      title: l10n.inviteExpiredTitle,
    );
  }
}
