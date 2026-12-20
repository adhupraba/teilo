import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/router.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Builds Teilo's dark-only Kern Glass [ThemeData] from design tokens.
ThemeData teiloTheme() {
  const colorScheme = ColorScheme.dark(
    primary: TeiloColors.signal,
    onPrimary: TeiloColors.ink,
    secondary: TeiloColors.acid,
    onSecondary: TeiloColors.ink,
    error: TeiloColors.rose,
    onError: TeiloColors.ink,
    surface: TeiloColors.graphite,
    onSurface: TeiloColors.paper,
  );
  final transparent = TeiloColors.paper.withValues(alpha: TeiloAlphas.none);

  return ThemeData(
    brightness: Brightness.dark,
    useMaterial3: true,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: TeiloColors.graphite,
    canvasColor: TeiloColors.graphite,
    fontFamily: TeiloTypography.fontFamilyUi,
    textTheme: TeiloTypography.textTheme,
    extensions: const <ThemeExtension<dynamic>>[TeiloColors()],
    splashFactory: NoSplash.splashFactory,
    splashColor: transparent,
    highlightColor: transparent,
    hoverColor: transparent,
    focusColor: transparent,
  );
}

/// Root widget for the Teilo application.
class TeiloApp extends StatelessWidget {
  /// Creates the root Teilo application widget.
  const new({
    super.key,
    this.localizationsDelegates,
    this.supportedLocales = const <Locale>[Locale('en')],
    this.home,
    this.router,
  });

  /// Overrides the localization delegates used by [MaterialApp].
  final Iterable<LocalizationsDelegate<dynamic>>? localizationsDelegates;

  /// Locales supported by the application; only English ships today.
  final Iterable<Locale> supportedLocales;

  /// Overrides the initial screen, primarily for legacy widget tests.
  final Widget? home;

  /// Optional router override, primarily for focused widget tests.
  final GoRouter? router;

  @override
  Widget build(BuildContext context) {
    final delegates =
        localizationsDelegates ?? AppLocalizations.localizationsDelegates;
    final theme = teiloTheme();
    final legacyHome = home;
    if (legacyHome != null) {
      return MaterialApp(
        onGenerateTitle: (context) => AppLocalizations.of(context)!.appTitle,
        debugShowCheckedModeBanner: false,
        themeMode: ThemeMode.dark,
        theme: theme,
        darkTheme: theme,
        localizationsDelegates: delegates,
        supportedLocales: supportedLocales,
        home: legacyHome,
      );
    }
    final explicitRouter = router;
    if (explicitRouter != null) {
      return _buildRouterApp(
        explicitRouter,
        delegates: delegates,
        theme: theme,
      );
    }
    return Consumer(
      builder: (context, ref, _) {
        final appRouter = ref.watch(teiloRouterProvider);
        return _buildRouterApp(appRouter, delegates: delegates, theme: theme);
      },
    );
  }

  Widget _buildRouterApp(
    GoRouter appRouter, {
    required Iterable<LocalizationsDelegate<dynamic>> delegates,
    required ThemeData theme,
  }) {
    return MaterialApp.router(
      onGenerateTitle: (context) => AppLocalizations.of(context)!.appTitle,
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.dark,
      theme: theme,
      darkTheme: theme,
      localizationsDelegates: delegates,
      supportedLocales: supportedLocales,
      routerConfig: appRouter,
    );
  }
}
