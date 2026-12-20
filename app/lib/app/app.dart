import 'package:material_ui/material_ui.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Root widget for the Teilo application.
class TeiloApp extends StatelessWidget {
  /// Creates the root Teilo application widget.
  const new({
    super.key,
    this.localizationsDelegates,
    this.supportedLocales = const [Locale('en')],
    this.home,
  });

  /// Overrides the localization delegates used by [MaterialApp].
  final Iterable<LocalizationsDelegate<dynamic>>? localizationsDelegates;

  /// Locales supported by the application; only English ships today.
  final Iterable<Locale> supportedLocales;

  /// Overrides the initial screen, primarily for tests and later routing.
  final Widget? home;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      onGenerateTitle: (context) => AppLocalizations.of(context)!.appTitle,
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.dark,
      theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
      localizationsDelegates:
          localizationsDelegates ?? AppLocalizations.localizationsDelegates,
      supportedLocales: supportedLocales,
      home: home ?? const _BootSurface(),
    );
  }
}

class _BootSurface extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      key: const Key('boot-surface'),
      body: SafeArea(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(l10n.appTitle, style: textTheme.displaySmall),
              Text(l10n.bootOpening, style: textTheme.bodyMedium),
            ],
          ),
        ),
      ),
    );
  }
}
