import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/placeholder_scaffold.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Signed-out server address route placeholder.
class ServerAddressPlaceholderScreen extends StatelessWidget {
  /// Creates the server address placeholder screen.
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return PlaceholderScaffold(
      key: const Key('server-address-placeholder'),
      title: l10n.serverAddressTitle,
    );
  }
}
