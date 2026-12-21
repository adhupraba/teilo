import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint, kDebugMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/router.dart';
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/core/push/notification_router.dart';
import 'package:teilo/core/sync/sync_controller.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/common/presentation/notice_toast_overlay.dart';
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
class TeiloApp extends ConsumerStatefulWidget {
  /// Creates the root Teilo application widget.
  const new({
    super.key,
    this.localizationsDelegates,
    this.supportedLocales = const <Locale>[Locale('en')],
    this.home,
    this.router,
    this.autoBoot = true,
  });

  /// Overrides the localization delegates used by [MaterialApp].
  final Iterable<LocalizationsDelegate<dynamic>>? localizationsDelegates;

  /// Locales supported by the application; only English ships today.
  final Iterable<Locale> supportedLocales;

  /// Overrides the initial screen, primarily for legacy widget tests.
  final Widget? home;

  /// Optional router override, primarily for focused widget tests.
  final GoRouter? router;

  /// Whether this widget starts [BootController.boot] in `initState`.
  ///
  /// Production leaves this enabled; focused router/widget tests that drive
  /// auth and boot controllers directly pass `false`.
  final bool autoBoot;

  @override
  ConsumerState<TeiloApp> createState() => _TeiloAppState();
}

class _TeiloAppState extends ConsumerState<TeiloApp> {
  AppLifecycleListener? _lifecycleListener;

  @override
  void initState() {
    super.initState();
    _lifecycleListener = AppLifecycleListener(onStateChange: _onLifecycleState);
    if (widget.autoBoot && widget.home == null && widget.router == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          return;
        }
        unawaited(ref.read(bootControllerProvider.notifier).boot());
      });
    }
  }

  @override
  void dispose() {
    _lifecycleListener?.dispose();
    _lifecycleListener = null;
    super.dispose();
  }

  void _onLifecycleState(AppLifecycleState state) {
    if (ref.read(authControllerProvider) is! AuthSignedIn) {
      return;
    }
    try {
      ref.read(syncControllerProvider.notifier).handleAppLifecycleState(state);
    } on Object catch (error) {
      if (kDebugMode) {
        debugPrint('app: lifecycle hook failed (${error.runtimeType})');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final delegates =
        widget.localizationsDelegates ??
        AppLocalizations.localizationsDelegates;
    final theme = teiloTheme();
    final legacyHome = widget.home;
    if (legacyHome != null) {
      return MaterialApp(
        onGenerateTitle: (context) => AppLocalizations.of(context)!.appTitle,
        debugShowCheckedModeBanner: false,
        themeMode: ThemeMode.dark,
        theme: theme,
        darkTheme: theme,
        localizationsDelegates: delegates,
        supportedLocales: widget.supportedLocales,
        builder: (context, child) => _PushLifecycleHost(
          child: NoticeToastOverlay(child: child ?? const SizedBox.shrink()),
        ),
        home: legacyHome,
      );
    }
    final explicitRouter = widget.router;
    if (explicitRouter != null) {
      return _buildRouterApp(
        explicitRouter,
        delegates: delegates,
        theme: theme,
        supportedLocales: widget.supportedLocales,
      );
    }
    return Consumer(
      builder: (context, ref, _) {
        final appRouter = ref.watch(teiloRouterProvider);
        return _buildRouterApp(
          appRouter,
          delegates: delegates,
          theme: theme,
          supportedLocales: widget.supportedLocales,
        );
      },
    );
  }

  Widget _buildRouterApp(
    GoRouter appRouter, {
    required Iterable<LocalizationsDelegate<dynamic>> delegates,
    required ThemeData theme,
    required Iterable<Locale> supportedLocales,
  }) {
    return MaterialApp.router(
      onGenerateTitle: (context) => AppLocalizations.of(context)!.appTitle,
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.dark,
      theme: theme,
      darkTheme: theme,
      localizationsDelegates: delegates,
      supportedLocales: supportedLocales,
      builder: (context, child) => _PushLifecycleHost(
        child: NoticeToastOverlay(child: child ?? const SizedBox.shrink()),
      ),
      routerConfig: appRouter,
    );
  }
}

/// Starts the notification router and device registration once signed in.
class _PushLifecycleHost extends ConsumerWidget {
  const new({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    if (auth is AuthSignedIn) {
      ref.watch(notificationRouterProvider);
    }
    return child;
  }
}
