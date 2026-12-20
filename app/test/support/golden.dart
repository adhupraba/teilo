import 'dart:convert';

import 'package:alchemist/alchemist.dart' as alchemist;
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'pump.dart';

/// Reference logical surface size used by Teilo golden tests.
const Size goldenSurfaceSize = Size(390, 844);

/// Reference device pixel ratio used by Teilo golden tests.
const double goldenDevicePixelRatio = 2;

/// Default animation phase samples captured for phase-aware golden widgets.
const List<double> goldenDefaultPhases = <double>[0, 0.5, 1];

/// Bundled text font families loaded before golden tests execute.
///
/// [ensureTeiloTestFontsLoaded] also loads every other family in
/// `FontManifest.json`, including `MaterialIcons` and the Lucide icon fonts.
const List<String> goldenFontFamilies = <String>[
  'Archivo',
  'Inter Tight',
  'JetBrains Mono',
];

/// Alchemist configuration used by Teilo golden tests.
///
/// The platform configuration renders real bundled text (`obscureText: false`)
/// rather than Ahem/blocked glyph boxes. The CI blocked-text variant is
/// disabled because Linux is the authoritative golden host in this repository
/// and readable bundled-font goldens are committed directly.
///
/// [goldenTest] uses this configuration for golden paths/environment names but
/// captures through its own 2x RepaintBoundary runner because Alchemist's
/// default runner forces a 1x surface and a single frame per test.
final alchemist.AlchemistConfig teiloAlchemistConfig =
    alchemist.AlchemistConfig(
      theme: teiloTestTheme(),
      platformGoldensConfig: alchemist.PlatformGoldensConfig(
        theme: teiloTestTheme(),
      ),
      ciGoldensConfig: alchemist.CiGoldensConfig(
        enabled: false,
        obscureText: false,
        renderShadows: true,
        theme: teiloTestTheme(),
      ),
    );

Future<Set<String>>? _fontsLoading;

/// Loads every font family declared in `FontManifest.json` once per test
/// process so golden images render the real shipped typography, Material icons
/// and Lucide icons instead of missing-font boxes.
///
/// Returns the loaded family names, including package-prefixed families such
/// as `packages/lucide_icons_flutter/Lucide`. Repeated calls share the same
/// completed load.
Future<Set<String>> ensureTeiloTestFontsLoaded() {
  return _fontsLoading ??= _loadTeiloTestFonts();
}

Future<Set<String>> _loadTeiloTestFonts() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final bundle = rootBundle;
  final manifestSource = await bundle.loadString('FontManifest.json');
  final manifest = (jsonDecode(manifestSource) as List<dynamic>)
      .cast<Map<String, dynamic>>();
  final loadedFamilies = <String>{};
  for (final entry in manifest) {
    final family = entry['family'] as String;
    final fonts = (entry['fonts'] as List<dynamic>)
        .cast<Map<String, dynamic>>();
    final loader = FontLoader(family);
    for (final font in fonts) {
      loader.addFont(bundle.load(font['asset'] as String));
    }
    await loader.load();
    loadedFamilies.add(family);
  }
  return loadedFamilies;
}

/// Controller factory used by [goldenPhases] to build a phase-driven
/// animation.
typedef GoldenControllerFactory = AnimationController Function(
  TickerProvider vsync,
);

/// Builds a widget from a build context and the active animation.
typedef GoldenAnimationWidgetBuilder = Widget Function(
  BuildContext context,
  Animation<double> animation,
);

/// Optional per-phase callback invoked after the widget is pumped and its
/// fake-time timeline has advanced.
typedef GoldenPhaseAction = Future<void> Function(
  WidgetTester tester,
  double phase,
);

/// Returns the current golden phase fraction (`0..1`) inside a [goldenTest].
///
/// Calling this marks the widget tree as phase-aware so [goldenTest] captures
/// one frame per requested phase. Use [goldenPhases] when possible instead of
/// calling this directly.
double goldenPhaseOf(BuildContext context) {
  final scope = context.dependOnInheritedWidgetOfExactType<_GoldenPhaseScope>();
  if (scope == null) {
    return 0;
  }
  scope.tracker.used = true;
  return scope.phase;
}

/// Wraps an animated widget so [goldenTest] renders it deterministically at
/// each requested phase.
///
/// Pass exactly one of [controllerFactory] or [animationFactory]:
/// - [controllerFactory] creates an [AnimationController] whose value is set
///   to the current phase; it is disposed with the widget.
/// - [animationFactory] maps a phase fraction (`0..1`) to an
///   [Animation<double>] directly.
Widget goldenPhases({
  required GoldenAnimationWidgetBuilder builder,
  GoldenControllerFactory? controllerFactory,
  Animation<double> Function(double phase)? animationFactory,
  Key? key,
}) {
  final hasController = controllerFactory != null;
  final hasAnimation = animationFactory != null;
  if (hasController == hasAnimation) {
    throw ArgumentError(
      'Provide exactly one of controllerFactory or animationFactory.',
    );
  }
  if (animationFactory != null) {
    return _GoldenAnimationPhases(
      key: key,
      animationFactory: animationFactory,
      builder: builder,
    );
  }
  return _GoldenControllerPhases(
    key: key,
    controllerFactory: controllerFactory!,
    builder: builder,
  );
}

/// Registers golden tests for [builder] on each requested platform.
///
/// Each test renders at [size] logical pixels and [goldenDevicePixelRatio]
/// with the bundled fonts, dark test theme, [textScale] and [reducedMotion]
/// MediaQuery settings, and the selected platform as the target platform.
///
/// Animation frames are captured per entry in [phases] and named
/// `<name>_<platform>_t<phase>.png`:
/// - Injected animation: wrap the widget in [goldenPhases] (or read
///   [goldenPhaseOf]). The phase drives the injected controller/animation.
/// - Self-animating widgets: pass [phaseDuration], the widget's full animation
///   timeline. Each phase mounts a fresh tree and advances fake time with
///   `tester.pump(phaseDuration * phase)` before capture. [phaseAction] may be
///   used for extra interactions or pumps after that advance.
/// - Static widgets: pass `phases: const [0]` for a single
///   `<name>_<platform>.png` golden.
///
/// If a builder is neither phase-aware nor given a [phaseDuration]/
/// [phaseAction] while more than one phase is requested, the test fails loudly
/// instead of silently capturing a single frame. [name] must not end in
/// `.png`.
void goldenTest(
  String name,
  WidgetBuilder builder, {
  Size size = goldenSurfaceSize,
  List<TargetPlatform> platforms = const <TargetPlatform>[TargetPlatform.iOS],
  double textScale = 1,
  bool reducedMotion = false,
  List<double> phases = goldenDefaultPhases,
  Duration? phaseDuration,
  GoldenPhaseAction? phaseAction,
}) {
  if (name.isEmpty || name.endsWith('.png')) {
    throw ArgumentError.value(
      name,
      'name',
      'must be non-empty and must not include a .png extension',
    );
  }
  if (platforms.isEmpty) {
    throw ArgumentError.value(platforms, 'platforms', 'must not be empty');
  }
  if (phases.isEmpty) {
    throw ArgumentError.value(phases, 'phases', 'must not be empty');
  }
  for (final phase in phases) {
    if (phase < 0 || phase > 1) {
      throw ArgumentError.value(
        phases,
        'phases',
        'values must be between 0 and 1 inclusive',
      );
    }
  }
  if (phaseDuration != null && phaseDuration.isNegative) {
    throw ArgumentError.value(
      phaseDuration,
      'phaseDuration',
      'must not be negative',
    );
  }

  for (final platform in platforms) {
    testWidgets(
      'golden $name ${_platformLabel(platform)}',
      (tester) => _runGoldenTest(
        tester: tester,
        name: name,
        builder: builder,
        size: size,
        platform: platform,
        textScale: textScale,
        reducedMotion: reducedMotion,
        phases: phases,
        phaseDuration: phaseDuration,
        phaseAction: phaseAction,
      ),
    );
  }
}

Future<void> _runGoldenTest({
  required WidgetTester tester,
  required String name,
  required WidgetBuilder builder,
  required Size size,
  required TargetPlatform platform,
  required double textScale,
  required bool reducedMotion,
  required List<double> phases,
  required Duration? phaseDuration,
  required GoldenPhaseAction? phaseAction,
}) async {
  await tester.runAsync(ensureTeiloTestFontsLoaded);

  final config = teiloAlchemistConfig;
  final platformConfig = config.platformGoldensConfig;
  if (platformConfig.obscureText) {
    throw UnsupportedError(
      'Teilo goldens render real bundled fonts; set obscureText to false.',
    );
  }
  final goldenTheme = platformConfig.theme ?? config.theme ?? teiloTestTheme();
  final previousDisableShadows = debugDisableShadows;
  debugDisableShadows = !platformConfig.renderShadows;
  addTearDown(() {
    debugDisableShadows = previousDisableShadows;
  });

  debugDefaultTargetPlatformOverride = platform;
  addTearDown(() {
    debugDefaultTargetPlatformOverride = null;
  });

  tester.view.devicePixelRatio = goldenDevicePixelRatio;
  tester.view.physicalSize = size * goldenDevicePixelRatio;
  await tester.binding.setSurfaceSize(size);
  addTearDown(() async {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    await tester.binding.setSurfaceSize(null);
  });

  final hasExplicitTimeline = phaseDuration != null || phaseAction != null;
  Duration? elapsedFor(double phase) =>
      phaseDuration == null ? null : phaseDuration * phase;

  final firstFrame = await _pumpGoldenPhase(
    tester: tester,
    builder: builder,
    phase: phases.first,
    size: size,
    platform: platform,
    textScale: textScale,
    reducedMotion: reducedMotion,
    theme: goldenTheme,
    elapsed: elapsedFor(phases.first),
    phaseAction: phaseAction,
  );

  final bool phased;
  if (hasExplicitTimeline || firstFrame.usedPhase) {
    phased = true;
  } else if (phases.length == 1) {
    phased = false;
  } else {
    throw StateError(
      'goldenTest "$name" requested phases $phases but its builder did not '
      'read goldenPhaseOf (use goldenPhases) and no phaseDuration/phaseAction '
      'was provided. For a self-animating widget pass phaseDuration; for a '
      'static golden pass phases: const [0].',
    );
  }

  if (!phased) {
    await _captureGolden(
      tester: tester,
      boundaryKey: firstFrame.boundaryKey,
      fileName: _goldenFileName(name: name, platform: platform),
    );
    return;
  }

  await _captureGolden(
    tester: tester,
    boundaryKey: firstFrame.boundaryKey,
    fileName: _goldenFileName(
      name: name,
      platform: platform,
      phase: phases.first,
    ),
  );

  for (final phase in phases.skip(1)) {
    final frame = await _pumpGoldenPhase(
      tester: tester,
      builder: builder,
      phase: phase,
      size: size,
      platform: platform,
      textScale: textScale,
      reducedMotion: reducedMotion,
      theme: goldenTheme,
      elapsed: elapsedFor(phase),
      phaseAction: phaseAction,
    );
    await _captureGolden(
      tester: tester,
      boundaryKey: frame.boundaryKey,
      fileName: _goldenFileName(name: name, platform: platform, phase: phase),
    );
  }
}

Future<({Key boundaryKey, bool usedPhase})> _pumpGoldenPhase({
  required WidgetTester tester,
  required WidgetBuilder builder,
  required double phase,
  required Size size,
  required TargetPlatform platform,
  required double textScale,
  required bool reducedMotion,
  required ThemeData theme,
  required Duration? elapsed,
  required GoldenPhaseAction? phaseAction,
}) async {
  final tracker = _GoldenPhaseTracker();
  final boundaryKey = UniqueKey();
  await tester.pumpWidget(
    RepaintBoundary(
      key: boundaryKey,
      child: SizedBox.fromSize(
        size: size,
        child: TeiloTestHost(
          platform: platform,
          textScale: textScale,
          reducedMotion: reducedMotion,
          theme: theme,
          child: _GoldenPhaseScope(
            phase: phase,
            tracker: tracker,
            child: Builder(builder: builder),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  if (elapsed != null && elapsed > Duration.zero) {
    await tester.pump(elapsed);
  }
  if (phaseAction != null) {
    await phaseAction(tester, phase);
  }
  return (boundaryKey: boundaryKey, usedPhase: tracker.used);
}

Future<void> _captureGolden({
  required WidgetTester tester,
  required Key boundaryKey,
  required String fileName,
}) async {
  final platformConfig = teiloAlchemistConfig.platformGoldensConfig;
  final goldenPath = await platformConfig.filePathResolver(
    fileName,
    platformConfig.environmentName,
  );
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(boundaryKey),
  );
  if (boundary.debugNeedsPaint) {
    throw StateError('Golden boundary $fileName was not painted.');
  }
  final image = await tester.runAsync(
    () => boundary.toImage(pixelRatio: goldenDevicePixelRatio),
  );
  if (image == null) {
    throw StateError('Failed to rasterize golden $fileName.');
  }
  try {
    await expectLater(image, matchesGoldenFile(goldenPath));
  } finally {
    image.dispose();
  }
}

String _goldenFileName({
  required String name,
  required TargetPlatform platform,
  double? phase,
}) {
  final base = '${name}_${_platformLabel(platform)}';
  if (phase == null) {
    return base;
  }
  return '${base}_t${_formatPhase(phase)}';
}

String _platformLabel(TargetPlatform platform) {
  return switch (platform) {
    TargetPlatform.iOS => 'ios',
    TargetPlatform.android => 'android',
    _ => platform.name.toLowerCase(),
  };
}

String _formatPhase(double phase) {
  return phase.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');
}

class _GoldenPhaseTracker {
  bool used = false;
}

class _GoldenPhaseScope extends InheritedWidget {
  const new({required this.phase, required this.tracker, required super.child});

  final double phase;
  final _GoldenPhaseTracker tracker;

  @override
  bool updateShouldNotify(_GoldenPhaseScope oldWidget) {
    return oldWidget.phase != phase || oldWidget.tracker != tracker;
  }
}

class _GoldenAnimationPhases extends StatelessWidget {
  const new({required this.animationFactory, required this.builder, super.key});

  final Animation<double> Function(double phase) animationFactory;
  final GoldenAnimationWidgetBuilder builder;

  @override
  Widget build(BuildContext context) {
    final phase = goldenPhaseOf(context);
    return builder(context, animationFactory(phase));
  }
}

class _GoldenControllerPhases extends StatefulWidget {
  const new({
    required this.controllerFactory,
    required this.builder,
    super.key,
  });

  final GoldenControllerFactory controllerFactory;
  final GoldenAnimationWidgetBuilder builder;

  @override
  State<_GoldenControllerPhases> createState() =>
      _GoldenControllerPhasesState();
}

class _GoldenControllerPhasesState extends State<_GoldenControllerPhases>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  double? _phase;

  @override
  void initState() {
    super.initState();
    _controller = widget.controllerFactory(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final phase = goldenPhaseOf(context).clamp(0.0, 1.0);
    if (_phase == phase) {
      return;
    }
    _phase = phase;
    _controller.value =
        _controller.lowerBound +
        (_controller.upperBound - _controller.lowerBound) * phase;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return widget.builder(context, _controller);
  }
}
