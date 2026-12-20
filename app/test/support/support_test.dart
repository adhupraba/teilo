import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

import 'fake_clock.dart';
import 'fake_timers.dart';
import 'fixtures.dart';
import 'golden.dart';
import 'pump.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('fixtures', () {
    test('loads split vectors as typed raw maps', () async {
      final doc = await loadSplitVectorsFixture();

      expect(doc['version'], 1);
      final members = (doc['members'] as List<dynamic>).cast<String>();
      expect(members, isNotEmpty);
      final cases = (doc['cases'] as List<dynamic>)
          .cast<Map<String, dynamic>>();
      expect(cases, isNotEmpty);
      expect(cases.first['name'], isA<String>());
      expect(cases.first['mode'], isA<String>());
      expect(cases.first['total'], isA<int>());
      expect(cases.first['expected'], isA<Map<String, dynamic>>());
    });

    test('loads the synced currencies asset fixture', () async {
      final doc = await loadCurrenciesFixture();

      expect(doc['cldr_version'], isA<String>());
      final currencies = (doc['currencies'] as List<dynamic>)
          .cast<Map<String, dynamic>>();
      final codes = currencies.map((currency) => currency['code']).toSet();
      expect(codes, containsAll(<String>['EUR', 'JPY']));
      final jpy = currencies.firstWhere(
        (currency) => currency['code'] == 'JPY',
      );
      expect(jpy['exponent'], 0);
    });

    test('loadJsonFixture rejects a missing file', () async {
      expect(
        loadJsonFixture('test/fixtures/does-not-exist.json'),
        throwsA(isA<FileSystemException>()),
      );
    });
  });

  group('FakeClock', () {
    test('starts at a deterministic UTC instant', () {
      final clock = FakeClock();

      expect(clock.now(), FakeClock.defaultInitialTime);
      expect(clock.now().isUtc, isTrue);
    });

    test('normalises a provided initial time to UTC', () {
      final clock = FakeClock(
        initialTime: DateTime.parse('2026-03-01T10:00:00+02:00'),
      );

      expect(clock.now().isUtc, isTrue);
      expect(clock.now(), DateTime.utc(2026, 3, 1, 8));
    });

    test('advance moves now and rejects negative durations', () {
      final clock = FakeClock();
      final start = clock.now();

      clock.advance(const Duration(milliseconds: 5250));

      expect(clock.now(), start.add(const Duration(milliseconds: 5250)));
      expect(clock.now().isUtc, isTrue);
      expect(
        () => clock.advance(const Duration(microseconds: -1)),
        throwsArgumentError,
      );
    });
  });

  group('FakeClockTimers', () {
    test('fires a one-shot timer once at its due time', () {
      final clock = FakeClock();
      final firedAt = <DateTime>[];
      final timer = clock.timers.schedule(const Duration(seconds: 10), () {
        firedAt.add(clock.now());
      });

      expect(timer.isActive, isTrue);
      expect(clock.timers.activeTimerCount, 1);

      clock.advance(const Duration(seconds: 9));
      expect(firedAt, isEmpty);
      expect(clock.timers.activeTimerCount, 1);

      clock.advance(const Duration(seconds: 1));
      expect(firedAt, [
        FakeClock.defaultInitialTime.add(const Duration(seconds: 10)),
      ]);
      expect(timer.isActive, isFalse);
      expect(clock.timers.activeTimerCount, 0);

      clock.advance(const Duration(minutes: 1));
      expect(firedAt, hasLength(1));
    });

    test('fires zero-delay timers on advance(Duration.zero)', () {
      final clock = FakeClock();
      var count = 0;
      clock.timers.schedule(Duration.zero, () => count++);

      clock.advance(Duration.zero);

      expect(count, 1);
    });

    test('cancel prevents a timer from firing and is idempotent', () {
      final clock = FakeClock();
      var count = 0;
      final timer = clock.timers.schedule(const Duration(seconds: 5), () {
        count++;
      });

      for (var i = 0; i < 2; i++) {
        timer.cancel();
      }

      expect(timer.isActive, isFalse);
      expect(clock.timers.activeTimerCount, 0);
      clock.advance(const Duration(minutes: 1));
      expect(count, 0);
    });

    test('rejects negative delays and non-positive intervals', () {
      final clock = FakeClock();

      expect(
        () => clock.timers.schedule(const Duration(milliseconds: -1), () {}),
        throwsArgumentError,
      );
      expect(
        () => clock.timers.periodic(Duration.zero, () {}),
        throwsArgumentError,
      );
      expect(
        () => clock.timers.periodic(const Duration(milliseconds: -1), () {}),
        throwsArgumentError,
      );
    });

    test('periodic timer fires each interval until cancelled', () {
      final clock = FakeClock();
      final firedAt = <DateTime>[];
      final timer = clock.timers.periodic(const Duration(seconds: 30), () {
        firedAt.add(clock.now());
      });
      final start = clock.now();

      clock.advance(const Duration(seconds: 65));

      expect(firedAt, [
        start.add(const Duration(seconds: 30)),
        start.add(const Duration(seconds: 60)),
      ]);
      expect(timer.isActive, isTrue);
      expect(clock.timers.activeTimerCount, 1);

      timer.cancel();
      clock.advance(const Duration(minutes: 5));
      expect(firedAt, hasLength(2));
      expect(clock.timers.activeTimerCount, 0);
    });

    test('same-instant timers fire in registration order', () {
      final clock = FakeClock();
      final order = <String>[];

      clock.timers.schedule(const Duration(seconds: 1), () => order.add('a'));
      clock.timers.periodic(const Duration(seconds: 1), () => order.add('p'));
      clock.timers.schedule(const Duration(seconds: 1), () => order.add('b'));

      clock.advance(const Duration(seconds: 1));
      expect(order, ['a', 'p', 'b']);

      clock.advance(const Duration(seconds: 1));
      expect(order, ['a', 'p', 'b', 'p']);
    });

    test(
      'callbacks can cancel timers and schedule due timers deterministically',
      () {
        final clock = FakeClock();
        final order = <String>[];
        late final ClockTimer second;
        late final ClockTimer periodic;

        clock.timers.schedule(const Duration(seconds: 2), () {
          order.add('first');
          clock.timers.schedule(Duration.zero, () => order.add('nested'));
          second.cancel();
          periodic.cancel();
        });
        second = clock.timers.schedule(const Duration(seconds: 2), () {
          order.add('second');
        });
        periodic = clock.timers.periodic(const Duration(seconds: 2), () {
          order.add('periodic');
        });

        clock.advance(const Duration(seconds: 2));

        expect(order, ['first', 'nested']);
        expect(second.isActive, isFalse);
        expect(periodic.isActive, isFalse);
        expect(clock.timers.activeTimerCount, 0);
      },
    );

    test(
      'advancing across a large span fires every periodic occurrence once',
      () {
        final clock = FakeClock();
        final counts = <int, int>{};
        clock.timers.periodic(const Duration(seconds: 5), () {
          final at = clock
              .now()
              .difference(FakeClock.defaultInitialTime)
              .inSeconds;
          counts[at] = (counts[at] ?? 0) + 1;
        });

        clock.advance(const Duration(seconds: 20));

        expect(counts.keys, [5, 10, 15, 20]);
        expect(counts.values, everyElement(1));
      },
    );
  });

  group('pumpTeilo', () {
    final probeProvider = Provider<int>((ref) => 1);

    testWidgets(
      'wraps ProviderScope, localized dark MaterialApp and MediaQuery',
      (tester) async {
        await pumpTeilo(
          tester,
          Consumer(
            builder: (context, ref, child) {
              final value = ref.watch(probeProvider);
              final l10n = AppLocalizations.of(context)!;
              final theme = Theme.of(context);
              return Scaffold(
                key: const Key('probe-surface'),
                body: Column(
                  children: [
                    Text('${l10n.appTitle}|$value|${theme.brightness}'),
                    Text('${theme.platform}|${theme.useMaterial3}'),
                  ],
                ),
              );
            },
          ),
          overrides: [probeProvider.overrideWithValue(7)],
          platform: TargetPlatform.android,
          textScale: 2,
          reducedMotion: true,
        );

        expect(find.text('Teilo|7|Brightness.dark'), findsOneWidget);
        expect(find.text('TargetPlatform.android|true'), findsOneWidget);

        final context = tester.element(find.byKey(const Key('probe-surface')));
        expect(MediaQuery.disableAnimationsOf(context), isTrue);
        expect(MediaQuery.textScalerOf(context).scale(10), 20);
        expect(defaultTargetPlatform, TargetPlatform.android);

        final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
        expect(app.theme?.brightness, Brightness.dark);
        expect(app.themeMode, ThemeMode.dark);
        expect(app.theme?.platform, TargetPlatform.android);
        expect(app.debugShowCheckedModeBanner, isFalse);
        expect(app.locale, const Locale('en'));
        expect(
          app.localizationsDelegates,
          AppLocalizations.localizationsDelegates,
        );
      },
    );

    testWidgets('defaults to iOS, normal text scale and motion', (
      tester,
    ) async {
      await pumpTeilo(
        tester,
        Builder(
          builder: (context) {
            return Scaffold(
              key: const Key('default-probe'),
              body: Text(MediaQuery.textScalerOf(context).scale(10).toString()),
            );
          },
        ),
      );

      final context = tester.element(find.byKey(const Key('default-probe')));
      expect(MediaQuery.disableAnimationsOf(context), isFalse);
      expect(MediaQuery.textScalerOf(context).scale(10), 10);
      expect(defaultTargetPlatform, TargetPlatform.iOS);
      expect(Theme.of(context).platform, TargetPlatform.iOS);
      expect(find.text('10.0'), findsOneWidget);
    });
  });

  group('golden harness configuration', () {
    test('exposes the reference surface, pixel ratio and phases', () {
      expect(goldenSurfaceSize, const Size(390, 844));
      expect(goldenDevicePixelRatio, 2);
      expect(goldenDefaultPhases, [0, 0.5, 1]);
      expect(goldenFontFamilies, ['Archivo', 'Inter Tight', 'JetBrains Mono']);
    });

    test('disables Ahem blocked-text goldens and uses the dark theme', () {
      expect(teiloAlchemistConfig.platformGoldensConfig.enabled, isTrue);
      expect(teiloAlchemistConfig.platformGoldensConfig.obscureText, isFalse);
      expect(teiloAlchemistConfig.ciGoldensConfig.obscureText, isFalse);
      expect(teiloAlchemistConfig.ciGoldensConfig.enabled, isFalse);
      expect(teiloAlchemistConfig.theme?.brightness, Brightness.dark);
      expect(
        teiloAlchemistConfig.theme?.textTheme.bodyMedium?.fontFamily,
        'Inter Tight',
      );
    });

    test('loads the bundled fonts through FontLoader', () async {
      await ensureTeiloTestFontsLoaded();
      await ensureTeiloTestFontsLoaded();
    });
  });

  group('golden helper execution', () {
    final comparator = _RecordingGoldenFileComparator();
    late GoldenFileComparator previousComparator;
    final observed = <String, Object?>{};

    setUpAll(() {
      previousComparator = goldenFileComparator;
      goldenFileComparator = comparator;
    });

    tearDownAll(() {
      goldenFileComparator = previousComparator;
    });

    goldenTest(
      'golden_probe',
      (context) {
        final theme = Theme.of(context);
        final media = MediaQuery.of(context);
        observed['size'] = media.size;
        observed['dpr'] = media.devicePixelRatio;
        observed['textScaler'] = media.textScaler.scale(10);
        observed['disableAnimations'] = media.disableAnimations;
        observed['platform'] = theme.platform;
        observed['brightness'] = theme.brightness;
        observed['title'] = AppLocalizations.of(context)!.appTitle;
        observed['fontFamily'] = theme.textTheme.bodyMedium?.fontFamily;
        return const ColoredBox(
          key: Key('golden-probe'),
          color: Color(0xFF000000),
          child: Center(child: Text('Teilo')),
        );
      },
      reducedMotion: true,
      textScale: 1.5,
      platforms: const [TargetPlatform.android],
    );

    goldenTest('golden_phases_probe', (context) {
      return goldenPhases(
        controllerFactory: (vsync) => AnimationController(
          vsync: vsync,
          duration: const Duration(milliseconds: 200),
        ),
        builder: (context, animation) {
          observed['lastPhase'] = animation.value;
          return SizedBox(
            width: 12 + animation.value * 12,
            height: 12,
            child: const ColoredBox(color: Color(0xFFFFFFFF)),
          );
        },
      );
    });

    test('captures configured frames at 2x and preserves MediaQuery', () {
      expect(observed['size'], const Size(390, 844));
      expect(observed['dpr'], 2.0);
      expect(observed['textScaler'], 15.0);
      expect(observed['disableAnimations'], isTrue);
      expect(observed['platform'], TargetPlatform.android);
      expect(observed['brightness'], Brightness.dark);
      expect(observed['title'], 'Teilo');
      expect(observed['fontFamily'], 'Inter Tight');

      final staticGoldens = comparator.captures.keys
          .where((uri) => uri.path.endsWith('golden_probe_android.png'))
          .toList();
      expect(staticGoldens, hasLength(1));
      final staticBytes = comparator.captures[staticGoldens.single]!;
      expect(_pngSize(staticBytes), const Size(780, 1688));
    });

    test('captures t=0, t=0.5 and t=1 frames for animated phases', () {
      final phaseGoldens = comparator.captures.keys
          .where((uri) => uri.path.contains('golden_phases_probe_ios_t'))
          .toList();
      expect(phaseGoldens, hasLength(3));
      expect(phaseGoldens.map((uri) => uri.path.split('/').last).toSet(), {
        'golden_phases_probe_ios_t0.png',
        'golden_phases_probe_ios_t0.5.png',
        'golden_phases_probe_ios_t1.png',
      });
      expect(observed['lastPhase'], 1.0);
      final phaseBytes = comparator.captures[phaseGoldens.first]!;
      expect(_pngSize(phaseBytes), const Size(780, 1688));
    });
  });

  group('goldenPhases', () {
    testWidgets('supports an Animation<double> factory without a controller', (
      tester,
    ) async {
      double? seenPhase;
      await tester.pumpWidget(
        Builder(
          builder: (context) => goldenPhases(
            animationFactory: AlwaysStoppedAnimation<double>.new,
            builder: (context, animation) {
              seenPhase = animation.value;
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      expect(seenPhase, 0);
    });
  });
}

Size _pngSize(Uint8List bytes) {
  final data = ByteData.sublistView(bytes);
  final width = data.getUint32(16);
  final height = data.getUint32(20);
  return Size(width.toDouble(), height.toDouble());
}

class _RecordingGoldenFileComparator extends GoldenFileComparator {
  final Map<Uri, Uint8List> captures = <Uri, Uint8List>{};

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    captures[golden] = imageBytes;
    return true;
  }

  @override
  Future<void> update(Uri golden, Uint8List imageBytes) async {
    captures[golden] = imageBytes;
  }
}
