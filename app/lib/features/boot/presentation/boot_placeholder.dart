import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Branded boot surface shown while config, session and bootstrap settle.
class BootPlaceholderScreen extends StatelessWidget {
  /// Creates the boot placeholder screen.
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      key: const Key('boot-surface'),
      backgroundColor: TeiloColors.graphite,
      body: SafeArea(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(l10n.appTitle, style: textTheme.displaySmall),
              const SizedBox(height: TeiloSpacing.x4),
              Text(l10n.bootOpening, style: textTheme.bodyMedium),
            ],
          ),
        ),
      ),
    );
  }
}
