import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/placeholder_scaffold.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// About route placeholder replaced by the real screen later.
class AboutPlaceholderScreen extends StatelessWidget {
  /// Creates the about placeholder screen.
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return PlaceholderScaffold(
      key: const Key('account-about-placeholder'),
      title: l10n.aboutTitle,
    );
  }
}
