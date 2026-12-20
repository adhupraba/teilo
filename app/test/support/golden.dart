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

/// Bundled font families loaded before golden tests execute.
const List<String> goldenFontFamilies = <String>[
  'Archivo',
  'Inter Tight',
  'JetBrains Mono',
];

const Map<String, String> _fontAssets = <String, String>{
  'Archivo': 'assets/fonts/Archivo-Variable.ttf',
  'Inter Tight': 'assets/fonts/InterTight-Variable.ttf',
  'JetBrains Mono': 'assets/fonts/JetBrainsMono-Variable.ttf',
};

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

Future<void>? _fontsLoading;

/// Loads the bundled Archivo, Inter Tight and JetBrains Mono fonts once per
/// test process so golden images use the real shipped typography.
Future<void> ensureTeiloTestFontsLoaded() {
  return _fontsLoading ??= _loadTeiloTestFonts();
}

Future<void> _loadTeiloTestFonts() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final bundle = rootBundle;
  for (final entry in _fontAssets.entries) {
    final loader = FontLoader(entry.key)..addFont(bundle.load(entry.value));
    await loader.load();
  }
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
/// If [builder] reads a golden animation phase (through [goldenPhases] or
/// [goldenPhaseOf]) one golden frame is captured per entry in [phases], named
/// `<name>_<platform>_t<phase>.png`. Otherwise a single `<name>_<platform>.png`
/// golden is captured. [name] must not end in `.png`.
void goldenTest(
  String name,
  WidgetBuilder builder, {
  Size size = goldenSurfaceSize,
  List<TargetPlatform> platforms = const <TargetPlatform>[TargetPlatform.iOS],
  double textScale = 1,
  bool reducedMotion = false,
  List<double> phases = goldenDefaultPhases,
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
}) async {
  await tester.runAsync(ensureTeiloTestFontsLoaded);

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

  final firstFrame = await _pumpGoldenPhase(
    tester: tester,
    builder: builder,
    phase: phases.first,
    size: size,
    platform: platform,
    textScale: textScale,
    reducedMotion: reducedMotion,
  );

  if (!firstFrame.usedPhase) {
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
