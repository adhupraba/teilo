import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/placeholder_scaffold.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Reset password route placeholder replaced by the real auth screen later.
class ResetPasswordPlaceholderScreen extends StatelessWidget {
  /// Creates the reset password placeholder screen.
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return PlaceholderScaffold(
      key: const Key('reset-password-placeholder'),
      title: l10n.resetPasswordTitle,
    );
  }
}
