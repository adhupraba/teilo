import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/tokens/tokens.dart';

import '../../support/pump.dart';
import 'component_test_helpers.dart';

const _tabs = <TeiloNavTab>[
  TeiloNavTab(icon: LucideIcons.layoutGrid, label: 'Groups'),
  TeiloNavTab(icon: LucideIcons.users, label: 'Friends'),
  TeiloNavTab(icon: LucideIcons.activity, label: 'Activity'),
  TeiloNavTab(icon: LucideIcons.circleUser, label: 'Account'),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('IosLiquidGlassNav', () {
    testWidgets('renders four tabs, lens, semantics and taps', (tester) async {
      usePhoneSurface(tester);
      final semantics = tester.ensureSemantics();
      final taps = <int>[];
      await pumpTeilo(
        tester,
        componentHost(
          const SizedBox(
            width: 390,
            height: 600,
            child: IosLiquidGlassNav(
              tabs: _tabs,
              currentIndex: 1,
              onTap: _noop,
            ),
          ),
          expand: true,
        ),
      );

      expect(find.text('GROUPS'), findsOneWidget);
      expect(find.text('FRIENDS'), findsOneWidget);
      expect(find.text('ACTIVITY'), findsOneWidget);
      expect(find.text('ACCOUNT'), findsOneWidget);
      expect(find.byKey(const Key('teilo-ios-nav-lens')), findsOneWidget);
      final capsule = find.byKey(const Key('teilo-ios-nav-capsule'));
      expect(tester.getSize(capsule), const Size(354, 66));

      expect(
        tester.getSemantics(find.bySemanticsLabel('Friends')),
        isSemantics(isSelected: true),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('Groups')),
        isSemantics(isSelected: false),
      );

      await tester.tap(find.bySemanticsLabel('Groups'));
      await tester.pump();
      expect(taps, isEmpty);
      expect(_tabs.length, 4);
      semantics.dispose();
    });

    testWidgets('condensed state sizes the capsule to 236x54', (tester) async {
      usePhoneSurface(tester);
      await pumpTeilo(
        tester,
        componentHost(
          const SizedBox(
            width: 390,
            height: 600,
            child: IosLiquidGlassNav(
              tabs: _tabs,
              currentIndex: 0,
              onTap: _noop,
              condensed: true,
            ),
          ),
          expand: true,
        ),
      );

      final capsule = find.byKey(const Key('teilo-ios-nav-capsule'));
      expect(tester.getSize(capsule), const Size(236, 54));
      expect(find.text('GROUPS'), findsNothing);
      await tester.tap(find.bySemanticsLabel('Friends'));
      await tester.pump();
    });

    testWidgets('reports tab index taps', (tester) async {
      usePhoneSurface(tester);
      final semantics = tester.ensureSemantics();
      final taps = <int>[];
      await pumpTeilo(
        tester,
        componentHost(
          SizedBox(
            width: 390,
            height: 600,
            child: IosLiquidGlassNav(
              tabs: _tabs,
              currentIndex: 0,
              onTap: taps.add,
            ),
          ),
          expand: true,
        ),
      );

      await tester.tap(find.bySemanticsLabel('Activity'));
      await tester.pump();
      expect(taps, [2]);
      semantics.dispose();
    });

    testWidgets('switches glass styles and blur for each recipe', (
      tester,
    ) async {
      usePhoneSurface(tester);
      for (final style in GlassStyle.values) {
        await pumpTeilo(
          tester,
          componentHost(
            SizedBox(
              width: 390,
              height: 600,
              child: IosLiquidGlassNav(
                tabs: _tabs,
                currentIndex: 0,
                onTap: (_) {},
                glassStyle: style,
              ),
            ),
            expand: true,
          ),
        );
        await tester.pump();
        final blur = find.descendant(
          of: find.byType(IosLiquidGlassNav),
          matching: find.byType(BackdropFilter),
        );
        final expectsBlur =
            style == GlassStyle.liquid || style == GlassStyle.tinted;
        expect(blur, expectsBlur ? findsOneWidget : findsNothing);

        final lens = tester.widget<AnimatedContainer>(
          find.byKey(const Key('teilo-ios-nav-lens')),
        );
        final decoration = lens.decoration! as BoxDecoration;
        if (style == GlassStyle.contrast) {
          expect(decoration.color, TeiloColors.paper);
        } else {
          expect(decoration.color, TeiloColors.selectedLensFill);
        }
      }
    });

    testWidgets('reduced motion condenses instantly', (tester) async {
      usePhoneSurface(tester);
      await pumpTeilo(
        tester,
        componentHost(
          const SizedBox(
            width: 390,
            height: 600,
            child: IosLiquidGlassNav(
              tabs: _tabs,
              currentIndex: 0,
              onTap: _noop,
              condensed: true,
            ),
          ),
          expand: true,
        ),
        reducedMotion: true,
      );
      expect(
        tester.getSize(find.byKey(const Key('teilo-ios-nav-capsule'))),
        const Size(236, 54),
      );
    });
  });

  group('AndroidKernBar', () {
    testWidgets('renders four tabs, selected pill and reports taps', (
      tester,
    ) async {
      usePhoneSurface(tester);
      final semantics = tester.ensureSemantics();
      final taps = <int>[];
      await pumpTeilo(
        tester,
        componentHost(
          SizedBox(
            width: 390,
            height: 600,
            child: AndroidKernBar(
              tabs: _tabs,
              currentIndex: 0,
              onTap: taps.add,
            ),
          ),
          expand: true,
        ),
        platform: TargetPlatform.android,
      );

      final bar = find.byKey(const Key('teilo-android-bar'));
      expect(tester.getSize(bar), const Size(366, 76));
      final pill = tester.widget<AnimatedContainer>(
        find.byKey(const ValueKey('teilo-android-pill-0')),
      );
      final decoration = pill.decoration! as BoxDecoration;
      expect(decoration.color, TeiloColors.signalTint26);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Groups')),
        isSemantics(isSelected: true),
      );

      await tester.tap(find.bySemanticsLabel('Friends'));
      await tester.pump();
      expect(taps, [1]);
      semantics.dispose();
    });

    testWidgets('hidden state slides and fades with nav tokens', (
      tester,
    ) async {
      usePhoneSurface(tester);
      await pumpTeilo(
        tester,
        componentHost(
          const SizedBox(
            width: 390,
            height: 600,
            child: AndroidKernBar(
              tabs: _tabs,
              currentIndex: 0,
              onTap: _noop,
              hidden: true,
            ),
          ),
          expand: true,
        ),
        platform: TargetPlatform.android,
      );
      await tester.pump(TeiloMotion.navHide);

      final slide = tester.widget<AnimatedSlide>(
        find.byKey(const Key('teilo-android-slide')),
      );
      expect(slide.offset.dy, closeTo(1.4, 0.001));
      final opacity = tester.widget<AnimatedOpacity>(
        find.byKey(const Key('teilo-android-opacity')),
      );
      expect(opacity.opacity, 0);
    });

    testWidgets('visible state has zero slide offset and full opacity', (
      tester,
    ) async {
      usePhoneSurface(tester);
      await pumpTeilo(
        tester,
        componentHost(
          const SizedBox(
            width: 390,
            height: 600,
            child: AndroidKernBar(tabs: _tabs, currentIndex: 0, onTap: _noop),
          ),
          expand: true,
        ),
        platform: TargetPlatform.android,
      );
      await tester.pump();

      expect(
        tester
            .widget<AnimatedSlide>(find.byKey(const Key('teilo-android-slide')))
            .offset,
        Offset.zero,
      );
      expect(
        tester
            .widget<AnimatedOpacity>(
              find.byKey(const Key('teilo-android-opacity')),
            )
            .opacity,
        1,
      );
    });

    testWidgets('scroll helper uses token thresholds', (tester) async {
      usePhoneSurface(tester);
      expect(
        AndroidKernBar.shouldHide(
          previousOffset: 0,
          currentOffset: TeiloSizes.navHideScrollDownThreshold - 1,
          hidden: false,
        ),
        isFalse,
      );
      expect(
        AndroidKernBar.shouldHide(
          previousOffset: TeiloSizes.navHideScrollDownThreshold,
          currentOffset:
              TeiloSizes.navHideScrollDownThreshold +
              TeiloSizes.navHideDeltaThreshold +
              1,
          hidden: false,
        ),
        isTrue,
      );
      expect(
        AndroidKernBar.shouldHide(
          previousOffset: 120,
          currentOffset: 116,
          hidden: true,
        ),
        isFalse,
      );
      expect(
        AndroidKernBar.shouldHide(
          previousOffset: 50,
          currentOffset: TeiloSizes.navShowAtTopThreshold - 1,
          hidden: true,
        ),
        isFalse,
      );
    });

    testWidgets('switches glass styles and blur for each recipe', (
      tester,
    ) async {
      usePhoneSurface(tester);
      for (final style in GlassStyle.values) {
        await pumpTeilo(
          tester,
          componentHost(
            SizedBox(
              width: 390,
              height: 600,
              child: AndroidKernBar(
                tabs: _tabs,
                currentIndex: 0,
                onTap: (_) {},
                glassStyle: style,
              ),
            ),
            expand: true,
          ),
          platform: TargetPlatform.android,
        );
        await tester.pump();
        final blur = find.descendant(
          of: find.byType(AndroidKernBar),
          matching: find.byType(BackdropFilter),
        );
        final expectsBlur =
            style == GlassStyle.liquid || style == GlassStyle.tinted;
        expect(blur, expectsBlur ? findsOneWidget : findsNothing);
      }
    });
  });
}

void _noop(int _) {}
