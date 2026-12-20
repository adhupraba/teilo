import 'dart:ui' show ImageFilter;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/motion/draw_check.dart';
import 'package:teilo/design/motion/flash.dart';
import 'package:teilo/design/motion/pressable.dart';
import 'package:teilo/design/motion/stagger.dart';
import 'package:teilo/design/motion/teilo_page_route.dart';
import 'package:teilo/design/motion/tween_number.dart';
import 'package:teilo/design/tokens/tokens.dart';

import '../support/golden.dart';
import '../support/pump.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('teiloPage', () {
    test('uses ValueKey(path) as the page key', () {
      final page = teiloPage<void>(
        path: '/groups/abc',
        kind: TeiloTransitionKind.push,
        child: const SizedBox.shrink(),
      );

      expect(page.key, const ValueKey<String>('/groups/abc'));
    });

    testWidgets('iOS push uses 500 ms ease, 72 px offset and fades', (
      tester,
    ) async {
      late BuildContext navigatorContext;
      late PageRoute<void> route;
      const childKey = Key('pushed-ios-page');

      await pumpTeilo(
        tester,
        Builder(
          builder: (context) {
            navigatorContext = context;
            return const SizedBox.expand();
          },
        ),
      );

      final page = teiloPage<void>(
        path: '/destination',
        kind: TeiloTransitionKind.push,
        child: const SizedBox.expand(
          key: childKey,
          child: ColoredBox(color: TeiloColors.panel),
        ),
      );
      expect(page.key, const ValueKey<String>('/destination'));
      route = page.createRoute(navigatorContext) as PageRoute<void>;

      expect(route.transitionDuration, TeiloMotion.routeIos);
      expect(route.reverseTransitionDuration, TeiloMotion.routeIos);

      Navigator.of(navigatorContext).push(route);
      await tester.pump();
      await tester.pump();
      expect(route.secondaryAnimation, isNotNull);
      expect(route.animation, isNotNull);

      final width = tester.getSize(find.byKey(childKey)).width;
      expect(width, greaterThan(0));

      final initialSlides = tester
          .widgetList<SlideTransition>(
            find.ancestor(
              of: find.byKey(childKey),
              matching: find.byType(SlideTransition),
            ),
          )
          .map((slide) => slide.position.value.dx * width)
          .toList();
      expect(
        initialSlides,
        contains(closeTo(TeiloPageMotion.iosPushOffset, 0.01)),
      );

      final initialFades = tester
          .widgetList<FadeTransition>(
            find.ancestor(
              of: find.byKey(childKey),
              matching: find.byType(FadeTransition),
            ),
          )
          .map((fade) => fade.opacity.value)
          .toList();
      expect(initialFades, contains(0.0));
      expect(initialFades, contains(1.0));

      await tester.pump(TeiloMotion.routeIos * 0.5);

      final curvedHalf = TeiloMotion.easeStandard.transform(0.5);
      final midSlides = tester
          .widgetList<SlideTransition>(
            find.ancestor(
              of: find.byKey(childKey),
              matching: find.byType(SlideTransition),
            ),
          )
          .map((slide) => slide.position.value.dx * width)
          .toList();
      expect(
        midSlides,
        contains(
          closeTo(TeiloPageMotion.iosPushOffset * (1 - curvedHalf), 0.05),
        ),
      );
      final midFades = tester
          .widgetList<FadeTransition>(
            find.ancestor(
              of: find.byKey(childKey),
              matching: find.byType(FadeTransition),
            ),
          )
          .map((fade) => fade.opacity.value)
          .toList();
      expect(midFades, contains(closeTo(curvedHalf, 0.001)));

      await tester.pump(TeiloMotion.routeIos * 0.5);

      final settledSlides = tester
          .widgetList<SlideTransition>(
            find.ancestor(
              of: find.byKey(childKey),
              matching: find.byType(SlideTransition),
            ),
          )
          .map((slide) => slide.position.value.dx * width)
          .toList();
      expect(settledSlides, everyElement(closeTo(0, 0.01)));
      final settledFades = tester
          .widgetList<FadeTransition>(
            find.ancestor(
              of: find.byKey(childKey),
              matching: find.byType(FadeTransition),
            ),
          )
          .map((fade) => fade.opacity.value)
          .toList();
      expect(settledFades, everyElement(closeTo(1, 0.001)));
      expect(find.byKey(childKey), findsOneWidget);
    });

    testWidgets('Android push uses 340 ms emphasized and 30 px offset', (
      tester,
    ) async {
      late BuildContext navigatorContext;
      const childKey = Key('pushed-android-page');

      await pumpTeilo(
        tester,
        Builder(
          builder: (context) {
            navigatorContext = context;
            return const SizedBox.expand();
          },
        ),
        platform: TargetPlatform.android,
      );

      final page = teiloPage<void>(
        path: '/android-destination',
        kind: TeiloTransitionKind.push,
        child: const SizedBox.expand(
          key: childKey,
          child: ColoredBox(color: TeiloColors.panel),
        ),
      );
      final route = page.createRoute(navigatorContext) as PageRoute<void>;
      expect(route.transitionDuration, TeiloMotion.routeAndroid);
      expect(route.reverseTransitionDuration, TeiloMotion.routeAndroid);

      Navigator.of(navigatorContext).push(route);
      await tester.pump();
      await tester.pump();

      final width = tester.getSize(find.byKey(childKey)).width;
      final initialSlides = tester
          .widgetList<SlideTransition>(
            find.ancestor(
              of: find.byKey(childKey),
              matching: find.byType(SlideTransition),
            ),
          )
          .map((slide) => slide.position.value.dx * width)
          .toList();
      expect(
        initialSlides,
        contains(closeTo(TeiloPageMotion.androidPushOffset, 0.01)),
      );

      await tester.pump(TeiloMotion.routeAndroid * 0.5);
      final curvedHalf = TeiloMotion.emphasizedCurve.transform(0.5);
      final midSlides = tester
          .widgetList<SlideTransition>(
            find.ancestor(
              of: find.byKey(childKey),
              matching: find.byType(SlideTransition),
            ),
          )
          .map((slide) => slide.position.value.dx * width)
          .toList();
      expect(
        midSlides,
        contains(
          closeTo(TeiloPageMotion.androidPushOffset * (1 - curvedHalf), 0.05),
        ),
      );

      await tester.pump(TeiloMotion.routeAndroid * 0.5);
      expect(find.byKey(childKey), findsOneWidget);
    });

    testWidgets('iOS root uses scale .985 and 8 px blur only mid-transition', (
      tester,
    ) async {
      late BuildContext navigatorContext;
      const childKey = Key('root-ios-page');

      await pumpTeilo(
        tester,
        Builder(
          builder: (context) {
            navigatorContext = context;
            return const SizedBox.expand();
          },
        ),
      );

      final page = teiloPage<void>(
        path: '/root-ios',
        kind: TeiloTransitionKind.root,
        child: const SizedBox.expand(
          key: childKey,
          child: ColoredBox(color: TeiloColors.panel),
        ),
      );
      final route = page.createRoute(navigatorContext) as PageRoute<void>;
      expect(route.transitionDuration, TeiloMotion.routeIos);
      expect(route.reverseTransitionDuration, TeiloMotion.routeIos);

      Navigator.of(navigatorContext).push(route);
      await tester.pump();
      await tester.pump();

      final initialScale = tester
          .widgetList<ScaleTransition>(
            find.ancestor(
              of: find.byKey(childKey),
              matching: find.byType(ScaleTransition),
            ),
          )
          .map((scale) => scale.scale.value)
          .toList();
      expect(
        initialScale,
        contains(closeTo(TeiloPageMotion.iosRootScale, 0.0001)),
      );
      final blurredAtStart = tester.widget<ImageFiltered>(
        find.ancestor(
          of: find.byKey(childKey),
          matching: find.byType(ImageFiltered),
        ),
      );
      expect(
        blurredAtStart.imageFilter,
        ImageFilter.blur(
          sigmaX: TeiloPageMotion.iosRootBlurSigma,
          sigmaY: TeiloPageMotion.iosRootBlurSigma,
        ),
      );

      await tester.pump(TeiloMotion.routeIos * 0.5);
      expect(
        find.ancestor(
          of: find.byKey(childKey),
          matching: find.byType(ImageFiltered),
        ),
        findsOneWidget,
      );
      final midScale = tester
          .widgetList<ScaleTransition>(
            find.ancestor(
              of: find.byKey(childKey),
              matching: find.byType(ScaleTransition),
            ),
          )
          .map((scale) => scale.scale.value)
          .toList();
      expect(
        midScale.every((value) => value >= TeiloPageMotion.iosRootScale),
        isTrue,
      );

      await tester.pump(TeiloMotion.routeIos * 0.5);
      expect(
        find.ancestor(
          of: find.byKey(childKey),
          matching: find.byType(ImageFiltered),
        ),
        findsNothing,
      );
      final settledScale = tester
          .widgetList<ScaleTransition>(
            find.ancestor(
              of: find.byKey(childKey),
              matching: find.byType(ScaleTransition),
            ),
          )
          .map((scale) => scale.scale.value)
          .toList();
      expect(settledScale, everyElement(closeTo(1, 0.0001)));
    });

    testWidgets('Android root uses 340 ms emphasized, scale .94 and no blur', (
      tester,
    ) async {
      late BuildContext navigatorContext;
      const childKey = Key('root-android-page');

      await pumpTeilo(
        tester,
        Builder(
          builder: (context) {
            navigatorContext = context;
            return const SizedBox.expand();
          },
        ),
        platform: TargetPlatform.android,
      );

      final page = teiloPage<void>(
        path: '/root-android',
        kind: TeiloTransitionKind.root,
        child: const SizedBox.expand(
          key: childKey,
          child: ColoredBox(color: TeiloColors.panel),
        ),
      );
      final route = page.createRoute(navigatorContext) as PageRoute<void>;
      expect(route.transitionDuration, TeiloMotion.routeAndroid);

      Navigator.of(navigatorContext).push(route);
      await tester.pump();
      await tester.pump();

      final initialScale = tester
          .widgetList<ScaleTransition>(
            find.ancestor(
              of: find.byKey(childKey),
              matching: find.byType(ScaleTransition),
            ),
          )
          .map((scale) => scale.scale.value)
          .toList();
      expect(
        initialScale,
        contains(closeTo(TeiloPageMotion.androidRootScale, 0.0001)),
      );
      expect(
        find.ancestor(
          of: find.byKey(childKey),
          matching: find.byType(ImageFiltered),
        ),
        findsNothing,
      );
      final initialSlides = tester
          .widgetList<SlideTransition>(
            find.ancestor(
              of: find.byKey(childKey),
              matching: find.byType(SlideTransition),
            ),
          )
          .map((slide) => slide.position.value.dx)
          .toList();
      expect(initialSlides, everyElement(closeTo(0, 0.0001)));
    });

    testWidgets('pop reveals the previous route from -56 px via secondary '
        'animation', (tester) async {
      late BuildContext navigatorContext;
      const firstKey = Key('first-teilo-page');
      const secondKey = Key('second-teilo-page');

      await pumpTeilo(
        tester,
        Builder(
          builder: (context) {
            navigatorContext = context;
            return const SizedBox.expand();
          },
        ),
      );

      final firstRoute = teiloPage<void>(
        path: '/first',
        kind: TeiloTransitionKind.push,
        child: const SizedBox.expand(
          key: firstKey,
          child: ColoredBox(color: TeiloColors.panel),
        ),
      ).createRoute(navigatorContext) as PageRoute<void>;

      Navigator.of(navigatorContext).push(firstRoute);
      await tester.pump();
      await tester.pump();
      await tester.pump(TeiloMotion.routeIos);

      final secondRoute = teiloPage<void>(
        path: '/second',
        kind: TeiloTransitionKind.push,
        child: const SizedBox.expand(
          key: secondKey,
          child: ColoredBox(color: TeiloColors.panel2),
        ),
      ).createRoute(navigatorContext) as PageRoute<void>;

      Navigator.of(navigatorContext).push(secondRoute);
      await tester.pump();
      await tester.pump();
      await tester.pump(TeiloMotion.routeIos);

      final width = tester.getSize(find.byKey(firstKey)).width;
      // Fully covered by the second route: secondary animation value is 1.
      final coveredSlides = tester
          .widgetList<SlideTransition>(
            find.ancestor(
              of: find.byKey(firstKey),
              matching: find.byType(SlideTransition),
            ),
          )
          .map((slide) => slide.position.value.dx * width)
          .toList();
      expect(
        coveredSlides,
        contains(closeTo(TeiloPageMotion.iosPopOffset, 0.05)),
      );
      final coveredFades = tester
          .widgetList<FadeTransition>(
            find.ancestor(
              of: find.byKey(firstKey),
              matching: find.byType(FadeTransition),
            ),
          )
          .map((fade) => fade.opacity.value)
          .toList();
      expect(coveredFades, contains(closeTo(0, 0.001)));

      Navigator.of(navigatorContext).pop();
      await tester.pump();
      await tester.pump();
      await tester.pump(TeiloMotion.routeIos * 0.5);

      final curvedHalf = TeiloMotion.easeStandard.transform(0.5);
      final midSlides = tester
          .widgetList<SlideTransition>(
            find.ancestor(
              of: find.byKey(firstKey),
              matching: find.byType(SlideTransition),
            ),
          )
          .map((slide) => slide.position.value.dx * width)
          .toList();
      expect(
        midSlides,
        contains(closeTo(TeiloPageMotion.iosPopOffset * curvedHalf, 0.05)),
      );
      final midFades = tester
          .widgetList<FadeTransition>(
            find.ancestor(
              of: find.byKey(firstKey),
              matching: find.byType(FadeTransition),
            ),
          )
          .map((fade) => fade.opacity.value)
          .toList();
      expect(midFades, contains(closeTo(1 - curvedHalf, 0.001)));

      await tester.pumpAndSettle();
      expect(find.byKey(firstKey), findsOneWidget);
      expect(find.byKey(secondKey), findsNothing);
      final settledSlides = tester
          .widgetList<SlideTransition>(
            find.ancestor(
              of: find.byKey(firstKey),
              matching: find.byType(SlideTransition),
            ),
          )
          .map((slide) => slide.position.value.dx * width)
          .toList();
      expect(settledSlides, everyElement(closeTo(0, 0.05)));
      final settledFades = tester
          .widgetList<FadeTransition>(
            find.ancestor(
              of: find.byKey(firstKey),
              matching: find.byType(FadeTransition),
            ),
          )
          .map((fade) => fade.opacity.value)
          .toList();
      expect(settledFades, everyElement(closeTo(1, 0.001)));
    });

    testWidgets('Android pop reveals the previous route from -30 px via '
        'secondary animation', (tester) async {
      late BuildContext navigatorContext;
      const firstKey = Key('first-android-page');
      const secondKey = Key('second-android-page');

      await pumpTeilo(
        tester,
        Builder(
          builder: (context) {
            navigatorContext = context;
            return const SizedBox.expand();
          },
        ),
        platform: TargetPlatform.android,
      );

      final firstRoute = teiloPage<void>(
        path: '/first-android',
        kind: TeiloTransitionKind.push,
        child: const SizedBox.expand(
          key: firstKey,
          child: ColoredBox(color: TeiloColors.panel),
        ),
      ).createRoute(navigatorContext) as PageRoute<void>;
      Navigator.of(navigatorContext).push(firstRoute);
      await tester.pump();
      await tester.pump();
      await tester.pump(TeiloMotion.routeAndroid);

      final secondRoute = teiloPage<void>(
        path: '/second-android',
        kind: TeiloTransitionKind.push,
        child: const SizedBox.expand(
          key: secondKey,
          child: ColoredBox(color: TeiloColors.panel2),
        ),
      ).createRoute(navigatorContext) as PageRoute<void>;
      Navigator.of(navigatorContext).push(secondRoute);
      await tester.pump();
      await tester.pump();
      await tester.pump(TeiloMotion.routeAndroid);

      final width = tester.getSize(find.byKey(firstKey)).width;
      final coveredSlides = tester
          .widgetList<SlideTransition>(
            find.ancestor(
              of: find.byKey(firstKey),
              matching: find.byType(SlideTransition),
            ),
          )
          .map((slide) => slide.position.value.dx * width)
          .toList();
      expect(
        coveredSlides,
        contains(closeTo(TeiloPageMotion.androidPopOffset, 0.05)),
      );

      Navigator.of(navigatorContext).pop();
      await tester.pump();
      await tester.pump();
      await tester.pump(TeiloMotion.routeAndroid * 0.5);
      final midSlides = tester
          .widgetList<SlideTransition>(
            find.ancestor(
              of: find.byKey(firstKey),
              matching: find.byType(SlideTransition),
            ),
          )
          .map((slide) => slide.position.value.dx * width)
          .toList();
      expect(
        midSlides.any((dx) => dx > TeiloPageMotion.androidPopOffset && dx < 0),
        isTrue,
      );
    });

    testWidgets(
      'reduced motion returns a zero-duration route keeping page settings',
      (tester) async {
        late BuildContext navigatorContext;
        const childKey = Key('reduced-motion-page');

        await pumpTeilo(
          tester,
          Builder(
            builder: (context) {
              navigatorContext = context;
              return const SizedBox.expand();
            },
          ),
          reducedMotion: true,
        );

        final page = teiloPage<void>(
          path: '/reduced',
          kind: TeiloTransitionKind.push,
          child: const SizedBox.expand(
            key: childKey,
            child: ColoredBox(color: TeiloColors.panel),
          ),
        );
        expect(page.key, const ValueKey<String>('/reduced'));
        final route = page.createRoute(navigatorContext) as PageRoute<void>;
        expect(route.transitionDuration, Duration.zero);
        expect(route.reverseTransitionDuration, Duration.zero);
        expect(route.settings, same(page));

        Navigator.of(navigatorContext).push(route);
        await tester.pump();
        await tester.pump();

        expect(find.byKey(childKey), findsOneWidget);
        expect(
          find.ancestor(
            of: find.byKey(childKey),
            matching: find.byType(SlideTransition),
          ),
          findsNothing,
        );
        expect(
          find.ancestor(
            of: find.byKey(childKey),
            matching: find.byType(ScaleTransition),
          ),
          findsNothing,
        );
        expect(
          find.ancestor(
            of: find.byKey(childKey),
            matching: find.byType(ImageFiltered),
          ),
          findsNothing,
        );
      },
    );

    testWidgets('Navigator.pages works with teiloPage under reduced motion', (
      tester,
    ) async {
      const childKey = Key('pages-reduced-child');

      await pumpTeilo(
        tester,
        Navigator(
          key: const Key('pages-reduced-navigator'),
          pages: [
            teiloPage<void>(
              path: '/pages-reduced',
              kind: TeiloTransitionKind.push,
              child: const SizedBox.expand(
                key: childKey,
                child: Center(child: Text('Reduced page')),
              ),
            ),
          ],
          onDidRemovePage: (_) {},
        ),
        reducedMotion: true,
      );
      await tester.pump();

      expect(find.byKey(childKey), findsOneWidget);
      expect(find.text('Reduced page'), findsOneWidget);
      final route =
          ModalRoute.of(tester.element(find.byKey(childKey)))!
              as PageRoute<void>;
      expect(route.transitionDuration, Duration.zero);
      expect(route.reverseTransitionDuration, Duration.zero);
      expect(route.settings, isA<Page<void>>());
      final navigator = find.byKey(const Key('pages-reduced-navigator'));
      expect(
        find.descendant(of: navigator, matching: find.byType(SlideTransition)),
        findsNothing,
      );
      expect(
        find.descendant(of: navigator, matching: find.byType(ScaleTransition)),
        findsNothing,
      );
      expect(
        find.descendant(of: navigator, matching: find.byType(ImageFiltered)),
        findsNothing,
      );
    });

    testWidgets('same-path page rebuild shows the updated child', (
      tester,
    ) async {
      late StateSetter setHostState;
      var label = 'A';

      await pumpTeilo(
        tester,
        StatefulBuilder(
          builder: (context, setState) {
            setHostState = setState;
            return Navigator(
              pages: [
                teiloPage<void>(
                  path: '/same-path',
                  kind: TeiloTransitionKind.push,
                  child: Center(child: Text(label)),
                ),
              ],
              onDidRemovePage: (_) {},
            );
          },
        ),
      );
      await tester.pump();

      expect(find.text('A'), findsOneWidget);

      setHostState(() {
        label = 'B';
      });
      await tester.pump();

      expect(find.text('B'), findsOneWidget);
      expect(find.text('A'), findsNothing);
    });
  });

  group('StaggeredEntrance', () {
    testWidgets('plays once per mount and does not restart on rebuild', (
      tester,
    ) async {
      late StateSetter setHostState;
      var index = 0;
      const childKey = Key('staggered-child');

      await pumpTeilo(
        tester,
        StatefulBuilder(
          builder: (context, setState) {
            setHostState = setState;
            return Center(
              child: StaggeredEntrance(
                index,
                const SizedBox(key: childKey, width: 120, height: 40),
              ),
            );
          },
        ),
      );

      expect(_staggerOpacity(tester, childKey), closeTo(0, 0.001));
      expect(_staggerTranslationY(tester, childKey), closeTo(18, 0.05));

      await tester.pump(TeiloMotion.contentIos * 0.5);
      expect(_staggerOpacity(tester, childKey), greaterThan(0));
      expect(_staggerOpacity(tester, childKey), lessThan(1));
      expect(_staggerTranslationY(tester, childKey), greaterThan(0));
      expect(_staggerTranslationY(tester, childKey), lessThan(18));

      await tester.pump(TeiloMotion.contentIos * 0.5);
      expect(_staggerOpacity(tester, childKey), closeTo(1, 0.001));
      expect(_staggerTranslationY(tester, childKey), closeTo(0, 0.05));

      setHostState(() {
        index = 4;
      });
      await tester.pump();
      expect(_staggerOpacity(tester, childKey), closeTo(1, 0.001));
      expect(_staggerTranslationY(tester, childKey), closeTo(0, 0.05));
      await tester.pump(TeiloMotion.contentIos);
      expect(_staggerOpacity(tester, childKey), closeTo(1, 0.001));
    });

    testWidgets('applies 30 ms per index and caps the delay at 8', (
      tester,
    ) async {
      const childKey = Key('stagger-capped-child');

      await pumpTeilo(
        tester,
        const Center(
          child: StaggeredEntrance(
            30,
            SizedBox(key: childKey, width: 120, height: 40),
          ),
        ),
      );

      final cappedDelay = TeiloMotion.stagger * 8;
      await tester.pump(cappedDelay);
      expect(_staggerOpacity(tester, childKey), closeTo(0, 0.001));
      expect(_staggerTranslationY(tester, childKey), closeTo(18, 0.05));

      await tester.pump(TeiloMotion.contentIos * 0.5);
      expect(_staggerOpacity(tester, childKey), greaterThan(0));
      expect(_staggerOpacity(tester, childKey), lessThan(1));

      await tester.pump(TeiloMotion.contentIos * 0.5);
      expect(_staggerOpacity(tester, childKey), closeTo(1, 0.001));
      expect(_staggerTranslationY(tester, childKey), closeTo(0, 0.05));
    });

    testWidgets('delays each index by 30 ms', (tester) async {
      const firstKey = Key('stagger-index-0');
      const thirdKey = Key('stagger-index-3');

      await pumpTeilo(
        tester,
        const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              StaggeredEntrance(
                0,
                SizedBox(key: firstKey, width: 120, height: 20),
              ),
              StaggeredEntrance(
                3,
                SizedBox(key: thirdKey, width: 120, height: 20),
              ),
            ],
          ),
        ),
      );

      await tester.pump(TeiloMotion.stagger * 3);
      expect(_staggerOpacity(tester, thirdKey), closeTo(0, 0.001));
      expect(_staggerTranslationY(tester, thirdKey), closeTo(18, 0.05));
      expect(_staggerOpacity(tester, firstKey), greaterThan(0));

      await tester.pump(TeiloMotion.contentIos * 0.5);
      expect(_staggerOpacity(tester, thirdKey), greaterThan(0));
      expect(_staggerOpacity(tester, thirdKey), lessThan(1));

      await tester.pump(TeiloMotion.contentIos);
      expect(_staggerOpacity(tester, thirdKey), closeTo(1, 0.001));
      expect(_staggerTranslationY(tester, thirdKey), closeTo(0, 0.05));
    });

    testWidgets('uses Android content duration and emphasized curve', (
      tester,
    ) async {
      const childKey = Key('stagger-android-child');

      await pumpTeilo(
        tester,
        const Center(
          child: StaggeredEntrance(
            0,
            SizedBox(key: childKey, width: 120, height: 40),
          ),
        ),
        platform: TargetPlatform.android,
      );

      await tester.pump(TeiloMotion.contentAndroid * 0.5);
      expect(
        _staggerOpacity(tester, childKey),
        closeTo(TeiloMotion.emphasizedCurve.transform(0.5), 0.001),
      );
      await tester.pump(TeiloMotion.contentAndroid * 0.5);
      expect(_staggerOpacity(tester, childKey), closeTo(1, 0.001));
      expect(_staggerTranslationY(tester, childKey), closeTo(0, 0.05));
    });

    testWidgets('reduced motion returns the child without animation', (
      tester,
    ) async {
      const childKey = Key('stagger-reduced-child');

      await pumpTeilo(
        tester,
        const Center(
          child: StaggeredEntrance(
            3,
            SizedBox(key: childKey, width: 120, height: 40),
          ),
        ),
        reducedMotion: true,
      );

      expect(find.byKey(childKey), findsOneWidget);
      expect(
        find.ancestor(
          of: find.byKey(childKey),
          matching: find.byType(FadeTransition),
        ),
        findsNothing,
      );
      expect(_staggerTranslationY(tester, childKey), 0);
      await tester.pump(TeiloMotion.contentIos);
      expect(_staggerTranslationY(tester, childKey), 0);
    });
  });

  group('TweenedNumber', () {
    testWidgets('first paint is static and updates tween via IntTween', (
      tester,
    ) async {
      late StateSetter setHostState;
      var value = 100;

      await pumpTeilo(
        tester,
        StatefulBuilder(
          builder: (context, setState) {
            setHostState = setState;
            return Center(
              child: TweenedNumber(
                value,
                (number) => 'EUR $number',
                style: const TextStyle(color: TeiloColors.paper),
              ),
            );
          },
        ),
      );

      expect(find.text('EUR 100'), findsOneWidget);
      await tester.pump(TeiloMotion.count * 0.5);
      expect(find.text('EUR 100'), findsOneWidget);

      setHostState(() {
        value = 200;
      });
      await tester.pump();
      expect(find.text('EUR 100'), findsOneWidget);

      await tester.pump(TeiloMotion.count * 0.5);
      final expectedMid = IntTween(
        begin: 100,
        end: 200,
      ).transform(TeiloMotion.countCurve.transform(0.5));
      expect(find.text('EUR $expectedMid'), findsOneWidget);

      await tester.pump(TeiloMotion.count * 0.5);
      expect(find.text('EUR 200'), findsOneWidget);
    });

    testWidgets('retargets from the current value on interruption', (
      tester,
    ) async {
      late StateSetter setHostState;
      var value = 0;

      await pumpTeilo(
        tester,
        StatefulBuilder(
          builder: (context, setState) {
            setHostState = setState;
            return Center(
              child: TweenedNumber(value, (number) => 'Total $number'),
            );
          },
        ),
      );

      setHostState(() {
        value = 100;
      });
      await tester.pump();
      await tester.pump(TeiloMotion.count * 0.5);

      final midValue = IntTween(
        begin: 0,
        end: 100,
      ).transform(TeiloMotion.countCurve.transform(0.5));
      expect(midValue, greaterThan(0));
      expect(midValue, lessThan(100));
      expect(find.text('Total $midValue'), findsOneWidget);

      setHostState(() {
        value = 200;
      });
      await tester.pump();
      expect(find.text('Total $midValue'), findsOneWidget);

      await tester.pump(TeiloMotion.count * 0.5);
      final secondMid = find
          .byType(Text)
          .evaluate()
          .map((element) => (element.widget as Text).data)
          .whereType<String>()
          .singleWhere((text) => text.startsWith('Total '));
      final parsed = int.parse(secondMid.substring('Total '.length));
      expect(parsed, greaterThan(midValue));
      expect(parsed, lessThan(200));

      await tester.pump(TeiloMotion.count * 0.5);
      expect(find.text('Total 200'), findsOneWidget);
    });

    testWidgets('supports a custom duration', (tester) async {
      late StateSetter setHostState;
      var value = 10;

      await pumpTeilo(
        tester,
        StatefulBuilder(
          builder: (context, setState) {
            setHostState = setState;
            return Center(
              child: TweenedNumber(
                value,
                (number) => '$number',
                duration: TeiloMotion.standard,
              ),
            );
          },
        ),
      );

      setHostState(() {
        value = 20;
      });
      await tester.pump();
      await tester.pump(TeiloMotion.standard * 0.5);
      expect(find.text('20'), findsNothing);
      await tester.pump(TeiloMotion.standard * 0.5);
      expect(find.text('20'), findsOneWidget);
    });

    testWidgets('reduced motion renders the final value immediately', (
      tester,
    ) async {
      late StateSetter setHostState;
      var value = 40;

      await pumpTeilo(
        tester,
        StatefulBuilder(
          builder: (context, setState) {
            setHostState = setState;
            return Center(
              child: TweenedNumber(value, (number) => 'Count $number'),
            );
          },
        ),
        reducedMotion: true,
      );

      expect(find.text('Count 40'), findsOneWidget);

      setHostState(() {
        value = 900;
      });
      await tester.pump();
      expect(find.text('Count 900'), findsOneWidget);
    });

    testWidgets('disposes its controller safely mid-animation', (tester) async {
      late StateSetter setHostState;
      var value = 0;

      await pumpTeilo(
        tester,
        StatefulBuilder(
          builder: (context, setState) {
            setHostState = setState;
            return Center(child: TweenedNumber(value, (number) => '$number'));
          },
        ),
      );

      setHostState(() {
        value = 500;
      });
      await tester.pump();
      await tester.pump(TeiloMotion.count * 0.5);
      await pumpTeilo(tester, const SizedBox.shrink());
      expect(tester.takeException(), isNull);
    });
  });

  group('FlashOnChange', () {
    testWidgets('flashes acid background and inset bar for 1700 ms on mount', (
      tester,
    ) async {
      const childKey = Key('flash-mount-child');

      await pumpTeilo(
        tester,
        const Center(
          child: FlashOnChange(
            highlight: true,
            child: SizedBox(
              key: childKey,
              width: 320,
              height: 48,
              child: Text('Updated row'),
            ),
          ),
        ),
      );

      expect(_flashBackground(tester, childKey), TeiloColors.acidFlash28);
      final barAtStart = _flashBarColor(tester, childKey);
      expect(barAtStart, isNotNull);
      expect(barAtStart, TeiloColors.acid);

      await tester.pump(TeiloMotion.flash * 0.5);
      final midBackground = _flashBackground(tester, childKey);
      expect(midBackground, isNotNull);
      expect(midBackground, isNot(TeiloColors.acidFlash28));
      expect(midBackground!.a, greaterThan(0));
      expect(midBackground.a, lessThan(TeiloColors.acidFlash28.a));
      final midBar = _flashBarColor(tester, childKey);
      expect(midBar, isNotNull);
      expect(midBar!.a, greaterThan(0));
      expect(midBar.a, lessThan(1));

      await tester.pump(TeiloMotion.flash * 0.5);
      expect(_flashBackground(tester, childKey), isNull);
      expect(_flashBarColor(tester, childKey), isNull);
      expect(find.byKey(childKey), findsOneWidget);
    });

    testWidgets('starts a flash when trigger or highlight changes', (
      tester,
    ) async {
      late StateSetter setHostState;
      var trigger = 0;
      var highlight = false;
      const childKey = Key('flash-trigger-child');

      await pumpTeilo(
        tester,
        StatefulBuilder(
          builder: (context, setState) {
            setHostState = setState;
            return Center(
              child: FlashOnChange(
                trigger: trigger,
                highlight: highlight,
                child: const SizedBox(key: childKey, width: 320, height: 48),
              ),
            );
          },
        ),
      );

      expect(_flashBackground(tester, childKey), isNull);
      await tester.pump(TeiloMotion.flash);
      expect(_flashBackground(tester, childKey), isNull);

      setHostState(() {
        trigger = 1;
      });
      await tester.pump();
      expect(_flashBackground(tester, childKey), TeiloColors.acidFlash28);
      await tester.pump(TeiloMotion.flash);
      expect(_flashBackground(tester, childKey), isNull);

      setHostState(() {
        highlight = true;
      });
      await tester.pump();
      expect(_flashBackground(tester, childKey), TeiloColors.acidFlash28);
      await tester.pump(TeiloMotion.flash);
      expect(_flashBackground(tester, childKey), isNull);
    });

    testWidgets('reduced motion shows no flash animation', (tester) async {
      const childKey = Key('flash-reduced-child');

      await pumpTeilo(
        tester,
        const Center(
          child: FlashOnChange(
            highlight: true,
            child: SizedBox(
              key: childKey,
              width: 320,
              height: 48,
              child: Text('Instant'),
            ),
          ),
        ),
        reducedMotion: true,
      );

      expect(_flashBackground(tester, childKey), isNull);
      expect(_flashBarColor(tester, childKey), isNull);
      expect(find.text('Instant'), findsOneWidget);
    });
  });

  group('DrawCheck', () {
    testWidgets('draws the check after the 80 ms delay over 500 ms', (
      tester,
    ) async {
      await pumpTeilo(tester, const Center(child: DrawCheck(size: 84)));

      expect(_drawCheckPainter(tester).progress, lessThan(0.01));
      expect(tester.getSize(find.byType(DrawCheck)), const Size(84, 84));

      await tester.pump(TeiloMotion.checkDelay);
      expect(_drawCheckPainter(tester).progress, lessThan(0.01));

      await tester.pump(TeiloMotion.check * 0.5);
      final midProgress = _drawCheckPainter(tester).progress;
      expect(midProgress, greaterThan(0));
      expect(midProgress, lessThan(1));

      await tester.pump(TeiloMotion.check * 0.5);
      expect(_drawCheckPainter(tester).progress, closeTo(1, 0.001));
    });

    testWidgets('reduced motion renders the check static and complete', (
      tester,
    ) async {
      await pumpTeilo(
        tester,
        const Center(child: DrawCheck(size: 84)),
        reducedMotion: true,
      );

      expect(_drawCheckPainter(tester).progress, 1);
      await tester.pump(TeiloMotion.checkDelay + TeiloMotion.check);
      expect(_drawCheckPainter(tester).progress, 1);
    });

    test('painter repaints only when inputs change', () {
      const painter = DrawCheckPainter(
        progress: 0,
        size: 64,
        color: TeiloColors.ink,
        circleColor: TeiloColors.acid,
        strokeWidth: 4,
      );
      expect(
        painter.shouldRepaint(
          const DrawCheckPainter(
            progress: 0,
            size: 64,
            color: TeiloColors.ink,
            circleColor: TeiloColors.acid,
            strokeWidth: 4,
          ),
        ),
        isFalse,
      );
      expect(
        painter.shouldRepaint(
          const DrawCheckPainter(
            progress: 0.5,
            size: 64,
            color: TeiloColors.ink,
            circleColor: TeiloColors.acid,
            strokeWidth: 4,
          ),
        ),
        isTrue,
      );
    });
  });

  group('Pressable', () {
    testWidgets('scales to 0.96 on press with press token and restores on '
        'release', (tester) async {
      var taps = 0;
      const childKey = Key('pressable-child');

      await pumpTeilo(
        tester,
        Center(
          child: Pressable(
            onTap: () => taps += 1,
            child: const SizedBox(key: childKey, width: 120, height: 48),
          ),
        ),
      );

      expect(_pressScale(tester, childKey), closeTo(1, 0.0001));

      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(childKey)),
      );
      await tester.pump();
      await tester.pump(TeiloMotion.press * 0.5);
      final midScale = _pressScale(tester, childKey);
      expect(midScale, lessThan(1));
      expect(midScale, greaterThan(0.96));

      await tester.pump(TeiloMotion.press * 0.5);
      expect(_pressScale(tester, childKey), closeTo(0.96, 0.0001));

      await gesture.up();
      await tester.pump();
      await tester.pump(TeiloMotion.press * 0.5);
      expect(_pressScale(tester, childKey), greaterThan(0.96));
      expect(_pressScale(tester, childKey), lessThan(1));

      await tester.pump(TeiloMotion.press * 0.5);
      expect(_pressScale(tester, childKey), closeTo(1, 0.0001));
      expect(taps, 1);
    });

    testWidgets('supports a 0.98 pressed scale', (tester) async {
      const childKey = Key('pressable-098-child');

      await pumpTeilo(
        tester,
        const Center(
          child: Pressable(
            pressedScale: 0.98,
            child: SizedBox(key: childKey, width: 120, height: 48),
          ),
        ),
      );

      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(childKey)),
      );
      await tester.pump();
      await tester.pump(TeiloMotion.press);
      expect(_pressScale(tester, childKey), closeTo(0.98, 0.0001));
      await gesture.up();
      await tester.pump();
      await tester.pump(TeiloMotion.press);
      expect(_pressScale(tester, childKey), closeTo(1, 0.0001));
    });

    testWidgets('disabling while pressed restores the scale', (tester) async {
      late StateSetter setHostState;
      var enabled = true;
      const childKey = Key('pressable-disable-child');

      await pumpTeilo(
        tester,
        StatefulBuilder(
          builder: (context, setState) {
            setHostState = setState;
            return Center(
              child: Pressable(
                enabled: enabled,
                child: const SizedBox(key: childKey, width: 120, height: 48),
              ),
            );
          },
        ),
      );

      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(childKey)),
      );
      await tester.pump();
      await tester.pump(TeiloMotion.press);
      expect(_pressScale(tester, childKey), closeTo(0.96, 0.0001));

      setHostState(() {
        enabled = false;
      });
      await tester.pump();
      await tester.pump(TeiloMotion.press);
      expect(_pressScale(tester, childKey), closeTo(1, 0.0001));

      await gesture.up();
      await tester.pump();
      expect(_pressScale(tester, childKey), closeTo(1, 0.0001));
    });

    testWidgets('reduced motion applies press scale without animation', (
      tester,
    ) async {
      const childKey = Key('pressable-reduced-child');

      await pumpTeilo(
        tester,
        const Center(
          child: Pressable(
            child: SizedBox(key: childKey, width: 120, height: 48),
          ),
        ),
        reducedMotion: true,
      );

      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(childKey)),
      );
      await tester.pump();
      expect(_pressScale(tester, childKey), closeTo(0.96, 0.0001));
      await gesture.up();
      await tester.pump();
      expect(_pressScale(tester, childKey), closeTo(1, 0.0001));
    });
  });

  group('motion goldens', () {
    testWidgets('route golden frames expose no overflow', (tester) async {
      await pumpTeilo(tester, const SizedBox.shrink());
      expect(tester.takeException(), isNull);
    });

    final drawCheckTimeline = TeiloMotion.checkDelay + TeiloMotion.check;

    goldenTest(
      'motion_route_push',
      (context) => const _RouteGoldenHost(
        kind: TeiloTransitionKind.push,
        child: Scaffold(
          backgroundColor: TeiloColors.panel,
          body: Center(
            child: Text('Destination', style: TeiloTypography.sectionHero),
          ),
        ),
      ),
      phaseDuration: TeiloMotion.routeIos,
    );

    goldenTest(
      'motion_route_root',
      (context) => const _RouteGoldenHost(
        kind: TeiloTransitionKind.root,
        child: ColoredBox(
          color: TeiloColors.panel,
          child: Center(child: Text('Tab', style: TeiloTypography.sectionHero)),
        ),
      ),
      phaseDuration: TeiloMotion.routeIos,
    );

    goldenTest(
      'motion_route_reduced',
      (context) => const _RouteGoldenHost(
        kind: TeiloTransitionKind.push,
        child: Scaffold(
          backgroundColor: TeiloColors.panel,
          body: Center(
            child: Text('Instant', style: TeiloTypography.sectionHero),
          ),
        ),
      ),
      reducedMotion: true,
      phases: const [0],
    );

    goldenTest(
      'motion_stagger',
      (context) => const _StaggerGoldenPreview(),
      phaseDuration: TeiloMotion.contentIos,
    );

    goldenTest(
      'motion_stagger_reduced',
      (context) => const _StaggerGoldenPreview(),
      reducedMotion: true,
      phases: const [0],
    );

    goldenTest(
      'motion_tween',
      (context) => const _TweenGoldenPreview(),
      phaseAction: (tester, phase) async {
        await tester.tap(find.byType(_TweenGoldenPreview));
        await tester.pump();
        await tester.pump();
        await tester.pump(TeiloMotion.count * phase);
      },
    );

    goldenTest(
      'motion_tween_reduced',
      (context) => const _TweenGoldenPreview(initialValue: 200),
      reducedMotion: true,
      phases: const [0],
    );

    goldenTest(
      'motion_check',
      (context) => const _CheckGoldenPreview(),
      phaseDuration: drawCheckTimeline,
    );

    goldenTest(
      'motion_check_reduced',
      (context) => const _CheckGoldenPreview(),
      reducedMotion: true,
      phases: const [0],
    );

    goldenTest(
      'motion_flash',
      (context) => const _FlashGoldenPreview(),
      phaseDuration: TeiloMotion.flash,
    );

    goldenTest(
      'motion_flash_reduced',
      (context) => const _FlashGoldenPreview(),
      reducedMotion: true,
      phases: const [0],
    );
  });
}

double _staggerOpacity(WidgetTester tester, Key childKey) {
  final fades = tester.widgetList<FadeTransition>(
    find.ancestor(
      of: find.byKey(childKey),
      matching: find.byType(FadeTransition),
    ),
  );
  return fades.first.opacity.value;
}

double _staggerTranslationY(WidgetTester tester, Key childKey) {
  final transforms = tester.widgetList<Transform>(
    find.ancestor(of: find.byKey(childKey), matching: find.byType(Transform)),
  );
  for (final transform in transforms) {
    final ty = transform.transform.getTranslation().y;
    if (ty != 0) {
      return ty;
    }
  }
  return 0;
}

Color? _flashBackground(WidgetTester tester, Key childKey) {
  final decorations = tester.widgetList<DecoratedBox>(
    find.ancestor(
      of: find.byKey(childKey),
      matching: find.byType(DecoratedBox),
    ),
  );
  for (final box in decorations) {
    final decoration = box.decoration;
    if (decoration is BoxDecoration) {
      final color = decoration.color;
      if (color != null &&
          color.a > 0 &&
          color.r == TeiloColors.acidFlash28.r &&
          color.g == TeiloColors.acidFlash28.g &&
          color.b == TeiloColors.acidFlash28.b) {
        return color;
      }
    }
  }
  return null;
}

Color? _flashBarColor(WidgetTester tester, Key childKey) {
  final candidates = tester.widgetList<ColoredBox>(find.byType(ColoredBox));
  for (final box in candidates) {
    final color = box.color;
    if (color.a > 0 &&
        color.r == TeiloColors.acid.r &&
        color.g == TeiloColors.acid.g &&
        color.b == TeiloColors.acid.b) {
      return color;
    }
  }
  return null;
}

DrawCheckPainter _drawCheckPainter(WidgetTester tester) {
  final paint = tester.widget<CustomPaint>(
    find.byWidgetPredicate(
      (widget) => widget is CustomPaint && widget.painter is DrawCheckPainter,
    ),
  );
  return paint.painter! as DrawCheckPainter;
}

double _pressScale(WidgetTester tester, Key childKey) {
  final transforms = tester.widgetList<Transform>(
    find.ancestor(of: find.byKey(childKey), matching: find.byType(Transform)),
  );
  for (final transform in transforms) {
    final matrix = transform.transform;
    final scale = (matrix.entry(0, 0) + matrix.entry(1, 1)) / 2;
    if ((scale - 1).abs() > 0.0001) {
      return scale;
    }
  }
  return 1;
}

class _RouteGoldenHost extends StatefulWidget {
  const new({required this.kind, required this.child});

  final TeiloTransitionKind kind;
  final Widget child;

  @override
  State<_RouteGoldenHost> createState() => _RouteGoldenHostState();
}

class _RouteGoldenHostState extends State<_RouteGoldenHost> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      final route = teiloPage<void>(
        path: '/golden-destination',
        kind: widget.kind,
        child: widget.child,
      ).createRoute(context);
      Navigator.of(context).push(route);
    });
  }

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(
      color: TeiloColors.graphite,
      child: Center(child: Text('Origin', style: TeiloTypography.sectionHero)),
    );
  }
}

class _StaggerGoldenPreview extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: TeiloColors.graphite,
      body: Padding(
        padding: const EdgeInsets.all(TeiloSpacing.x8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Header', style: TeiloTypography.title),
            const SizedBox(height: TeiloSpacing.x6),
            StaggeredEntrance(
              0,
              Container(
                height: 96,
                decoration: const BoxDecoration(
                  color: TeiloColors.panel,
                  borderRadius: BorderRadius.all(
                    Radius.circular(TeiloRadii.xl),
                  ),
                ),
                alignment: Alignment.center,
                child: const Text(
                  'Staggered row',
                  style: TeiloTypography.rowTitle,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TweenGoldenPreview extends StatefulWidget {
  const new({this.initialValue = 100});

  final int initialValue;

  @override
  State<_TweenGoldenPreview> createState() => _TweenGoldenPreviewState();
}

class _TweenGoldenPreviewState extends State<_TweenGoldenPreview> {
  late int _value;

  @override
  void initState() {
    super.initState();
    _value = widget.initialValue;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: TeiloColors.graphite,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _value = 200),
        child: Center(
          child: TweenedNumber(
            _value,
            (value) => 'EUR $value',
            style: TeiloTypography.amount,
          ),
        ),
      ),
    );
  }
}

class _CheckGoldenPreview extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: TeiloColors.graphite,
      body: Center(child: DrawCheck(size: 84)),
    );
  }
}

class _FlashGoldenPreview extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: TeiloColors.panel,
      body: Padding(
        padding: EdgeInsets.all(TeiloSpacing.x6),
        child: Align(
          alignment: Alignment.topCenter,
          child: FlashOnChange(
            highlight: true,
            borderRadius: BorderRadius.all(Radius.circular(TeiloRadii.lg)),
            child: SizedBox(
              height: 64,
              width: double.infinity,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: TeiloSpacing.x8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text('Updated row', style: TeiloTypography.rowTitle),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
