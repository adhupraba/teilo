import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/placeholder_scaffold.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Sign in route placeholder replaced by the real auth screen later.
class SignInPlaceholderScreen extends StatelessWidget {
  /// Creates the sign in placeholder screen.
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return PlaceholderScaffold(
      key: const Key('sign-in-placeholder'),
      title: l10n.signIn,
      subtitle: l10n.welcomeBack,
    );
  }
}
