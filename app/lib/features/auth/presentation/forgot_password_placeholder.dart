import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/placeholder_scaffold.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Forgot password route placeholder replaced by the real auth screen later.
class ForgotPasswordPlaceholderScreen extends StatelessWidget {
  /// Creates the forgot password placeholder screen.
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return PlaceholderScaffold(
      key: const Key('forgot-password-placeholder'),
      title: l10n.forgotPasswordTitle,
    );
  }
}
