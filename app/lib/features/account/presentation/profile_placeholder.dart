import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/placeholder_scaffold.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Account profile route placeholder replaced by the real screen later.
class ProfilePlaceholderScreen extends StatelessWidget {
  /// Creates the profile placeholder screen.
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return PlaceholderScaffold(
      key: const Key('account-profile-placeholder'),
      title: l10n.profileTitle,
    );
  }
}
