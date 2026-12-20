import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/placeholder_scaffold.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Auth callback route placeholder replaced by real callback handling later.
class AuthCallbackPlaceholderScreen extends StatelessWidget {
  /// Creates the auth callback placeholder screen.
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return PlaceholderScaffold(
      key: const Key('auth-callback-placeholder'),
      title: l10n.authCallbackTitle,
    );
  }
}
