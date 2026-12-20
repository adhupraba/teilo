import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/placeholder_scaffold.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Check email route placeholder replaced by the real auth screen later.
class CheckEmailPlaceholderScreen extends StatelessWidget {
  /// Creates the check email placeholder screen.
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return PlaceholderScaffold(
      key: const Key('check-email-placeholder'),
      title: l10n.checkEmailTitle,
    );
  }
}
