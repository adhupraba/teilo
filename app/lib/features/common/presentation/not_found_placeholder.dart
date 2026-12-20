import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/placeholder_scaffold.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Fallback screen rendered when a route cannot be resolved.
class NotFoundPlaceholderScreen extends StatelessWidget {
  /// Creates the not found placeholder screen.
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return PlaceholderScaffold(
      key: const Key('not-found-placeholder'),
      title: l10n.pageNotFoundTitle,
      subtitle: l10n.pageNotFoundBody,
    );
  }
}
