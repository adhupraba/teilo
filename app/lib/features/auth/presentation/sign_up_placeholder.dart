import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/placeholder_scaffold.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Sign up route placeholder replaced by the real auth screen later.
class SignUpPlaceholderScreen extends StatelessWidget {
  /// Creates the sign up placeholder screen.
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return PlaceholderScaffold(
      key: const Key('sign-up-placeholder'),
      title: l10n.signUpTitle,
    );
  }
}
