import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Builds the dark Material 3 placeholder theme used by test harnesses until
/// the production token theme replaces it.
ThemeData teiloTestTheme({TargetPlatform platform = TargetPlatform.iOS}) {
  return ThemeData(
    brightness: Brightness.dark,
    useMaterial3: true,
    platform: platform,
    fontFamily: 'Inter Tight',
  );
}

/// Wraps a widget under test with Teilo's localization delegates, test theme
/// and MediaQuery settings.
class TeiloTestHost extends StatelessWidget {
  /// Creates a host around [child].
  const new({
    required this.child,
    this.platform = TargetPlatform.iOS,
    this.textScale = 1,
    this.reducedMotion = false,
    this.theme,
    super.key,
  });

  /// Widget rendered as the app home.
  final Widget child;

  /// Optional theme override; defaults to [teiloTestTheme] for [platform].
  final ThemeData? theme;

  /// Target platform applied through the theme.
  final TargetPlatform platform;

  /// Linear text scale applied through [MediaQueryData.textScaler].
  final double textScale;

  /// Whether animations are disabled through
  /// [MediaQueryData.disableAnimations].
  final bool reducedMotion;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.dark,
      theme: (theme ?? teiloTestTheme(platform: platform)).copyWith(
        platform: platform,
      ),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: const <Locale>[Locale('en')],
      locale: const Locale('en'),
      builder: (context, child) {
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: reducedMotion,
            platformBrightness: Brightness.dark,
          ),
          child: child!,
        );
      },
      home: child,
    );
  }
}

/// Pumps [child] inside a [ProviderScope] and [TeiloTestHost].
///
/// [platform] also overrides [defaultTargetPlatform] for the test and resets
/// it during teardown. [overrides] are applied to the [ProviderScope].
Future<void> pumpTeilo(
  WidgetTester tester,
  Widget child, {
  List<Override> overrides = const <Override>[],
  TargetPlatform platform = TargetPlatform.iOS,
  double textScale = 1,
  bool reducedMotion = false,
}) async {
  debugDefaultTargetPlatformOverride = platform;
  addTearDown(() {
    debugDefaultTargetPlatformOverride = null;
  });

  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: TeiloTestHost(
        platform: platform,
        textScale: textScale,
        reducedMotion: reducedMotion,
        child: child,
      ),
    ),
  );
}
