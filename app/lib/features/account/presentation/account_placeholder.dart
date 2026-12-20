import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/placeholder_scaffold.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Account tab root placeholder replaced by the real Account screen later.
class AccountPlaceholderScreen extends StatelessWidget {
  /// Creates the account placeholder screen.
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return PlaceholderScaffold(
      key: const Key('account-placeholder'),
      listKey: const Key('account-scroll'),
      title: l10n.tabAccount,
      fillerCount: 16,
    );
  }
}
