import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/placeholder_scaffold.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Signed-in account server route placeholder replaced later.
class AccountServerPlaceholderScreen extends StatelessWidget {
  /// Creates the account server placeholder screen.
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return PlaceholderScaffold(
      key: const Key('account-server-placeholder'),
      title: l10n.serverAddressTitle,
    );
  }
}
