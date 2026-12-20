import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/tokens/tokens.dart';

import '../../support/pump.dart';
import 'component_test_helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('TeiloSheet', () {
    testWidgets('iOS top 54, radius 32, grabber, header and scrim dismiss', (
      tester,
    ) async {
      usePhoneSurface(tester);
      var cancelled = 0;
      var dismissed = 0;
      await pumpTeilo(
        tester,
        componentHost(
          TeiloSheet(
            title: 'New group',
            cancelLabel: 'Cancel',
            meta: 'EUR',
            onCancel: () => cancelled++,
            onDismiss: () => dismissed++,
            child: const SizedBox(height: 700, child: Text('Body')),
          ),
          expand: true,
        ),
      );
      await tester.pump(TeiloMotion.sheet);

      final surface = find.byKey(const Key('teilo-sheet-surface'));
      expect(surface, findsOneWidget);
      expect(tester.getTopLeft(surface).dy, TeiloSizes.sheetTopIos);
      final container = tester.widget<Container>(surface);
      final decoration = container.decoration! as BoxDecoration;
      expect(decoration.color, TeiloColors.sheet);
      expect(decoration.borderRadius, TeiloBorders.top(TeiloRadii.sheet));
      expect(find.byKey(const Key('teilo-sheet-grabber')), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      expect(find.text('New group'), findsOneWidget);
      expect(find.text('EUR'), findsOneWidget);
      expect(find.byType(SingleChildScrollView), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pump();
      expect(cancelled, 1);
      await tester.tapAt(const Offset(8, 8));
      await tester.pump();
      expect(dismissed, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Android full height, no grabber and 34 px top padding', (
      tester,
    ) async {
      usePhoneSurface(tester);
      await pumpTeilo(
        tester,
        componentHost(
          TeiloSheet(
            title: 'New group',
            cancelLabel: 'Cancel',
            onCancel: () {},
            child: const SizedBox(height: 700, child: Text('Body')),
          ),
          expand: true,
        ),
        platform: TargetPlatform.android,
      );
      await tester.pump(TeiloMotion.sheetAndroid);

      final surface = find.byKey(const Key('teilo-sheet-surface'));
      expect(tester.getTopLeft(surface).dy, TeiloSizes.sheetTopAndroid);
      final container = tester.widget<Container>(surface);
      final decoration = container.decoration! as BoxDecoration;
      expect(
        decoration.borderRadius,
        TeiloBorders.top(TeiloRadii.sheetAndroid),
      );
      expect(find.byKey(const Key('teilo-sheet-grabber')), findsNothing);
      final titleTop = tester.getTopLeft(find.text('New group')).dy;
      expect(titleTop, greaterThanOrEqualTo(TeiloSizes.androidSheetPaddingTop));
    });

    testWidgets('reduced motion renders instantly without slide transitions', (
      tester,
    ) async {
      usePhoneSurface(tester);
      await pumpTeilo(
        tester,
        componentHost(
          TeiloSheet(
            title: 'New group',
            cancelLabel: 'Cancel',
            onDismiss: () {},
            child: const Text('Body'),
          ),
          expand: true,
        ),
        reducedMotion: true,
      );
      await tester.pump();

      expect(find.text('New group'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(TeiloSheet),
          matching: find.byType(SlideTransition),
        ),
        findsNothing,
      );
    });
  });

  group('TeiloHSheet', () {
    testWidgets('iOS inset 8 and radius 38 with scrim dismiss', (tester) async {
      usePhoneSurface(tester);
      var dismissed = 0;
      await pumpTeilo(
        tester,
        componentHost(
          TeiloHSheet(
            onDismiss: () => dismissed++,
            child: const Padding(
              padding: EdgeInsets.all(20),
              child: Text('Sync status'),
            ),
          ),
          expand: true,
        ),
      );
      await tester.pump(TeiloMotion.hsheet);

      final surface = find.byKey(const Key('teilo-hsheet-surface'));
      expect(surface, findsOneWidget);
      final rect = tester.getRect(surface);
      expect(rect.left, TeiloSizes.hsheetInset);
      expect(
        rect.right,
        tester.view.physicalSize.width / tester.view.devicePixelRatio -
            TeiloSizes.hsheetInset,
      );
      expect(
        rect.bottom,
        tester.view.physicalSize.height / tester.view.devicePixelRatio -
            TeiloSizes.hsheetInset,
      );
      final container = tester.widget<Container>(surface);
      final decoration = container.decoration! as BoxDecoration;
      expect(decoration.color, TeiloColors.hsheet);
      expect(
        decoration.borderRadius,
        TeiloBorders.all(TeiloRadii.sheetCompact),
      );
      expect(find.byKey(const Key('teilo-hsheet-grabber')), findsOneWidget);

      await tester.tap(find.byKey(const Key('teilo-hsheet-scrim')));
      await tester.pump();
      expect(dismissed, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Android full width bottom sheet radius 30 top', (
      tester,
    ) async {
      usePhoneSurface(tester);
      await pumpTeilo(
        tester,
        componentHost(
          TeiloHSheet(
            onDismiss: () {},
            child: const Padding(
              padding: EdgeInsets.all(20),
              child: Text('Sync status'),
            ),
          ),
          expand: true,
        ),
        platform: TargetPlatform.android,
      );
      await tester.pump(TeiloMotion.hsheetAndroid);

      final surface = find.byKey(const Key('teilo-hsheet-surface'));
      final rect = tester.getRect(surface);
      expect(rect.left, 0);
      final container = tester.widget<Container>(surface);
      final decoration = container.decoration! as BoxDecoration;
      expect(
        decoration.borderRadius,
        TeiloBorders.top(TeiloRadii.androidCompactSheet),
      );
      expect(find.byKey(const Key('teilo-hsheet-grabber')), findsNothing);
    });

    testWidgets('reduced motion renders instantly without slide transitions', (
      tester,
    ) async {
      usePhoneSurface(tester);
      await pumpTeilo(
        tester,
        componentHost(
          TeiloHSheet(
            onDismiss: () {},
            child: const Padding(
              padding: EdgeInsets.all(20),
              child: Text('Confirm'),
            ),
          ),
          expand: true,
        ),
        reducedMotion: true,
      );
      await tester.pump();

      expect(find.text('Confirm'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(TeiloHSheet),
          matching: find.byType(SlideTransition),
        ),
        findsNothing,
      );
    });
  });

  group('modal sheet accessibility', () {
    testWidgets('full sheet traps focus, blocks background and handles keys', (
      tester,
    ) async {
      usePhoneSurface(tester);
      final semantics = tester.ensureSemantics();
      var backgroundTaps = 0;
      var dismissed = 0;
      await pumpTeilo(
        tester,
        componentHost(
          Stack(
            children: [
              Align(
                alignment: Alignment.topLeft,
                child: TeiloKey('Background', onTap: () => backgroundTaps++),
              ),
              TeiloSheet(
                title: 'New group',
                cancelLabel: 'Cancel',
                onCancel: () {},
                onDismiss: () => dismissed++,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TeiloField('Name', TextEditingController()),
                    const SizedBox(height: 8),
                    TeiloKey('Inside', onTap: () {}),
                  ],
                ),
              ),
            ],
          ),
          expand: true,
        ),
      );
      await tester.pump(TeiloMotion.sheet);
      await tester.pump();
      expect(
        find.descendant(
          of: find.byType(TeiloSheet),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Semantics && (widget.properties.scopesRoute ?? false),
          ),
        ),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('Background'), findsNothing);

      for (var i = 0; i < 8; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        final focused = FocusManager.instance.primaryFocus;
        expect(focused?.context, isNotNull);
        expect(
          focused!.context!.findAncestorWidgetOfExactType<TeiloSheet>(),
          isNotNull,
        );
      }
      await tester.tapAt(const Offset(8, 8));
      await tester.pump();
      expect(dismissed, 1);
      expect(backgroundTaps, 0);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(dismissed, 2);
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(dismissed, 3);
      semantics.dispose();
    });

    testWidgets('compact sheet dismisses on Escape and is a modal scope', (
      tester,
    ) async {
      usePhoneSurface(tester);
      var dismissed = 0;
      await pumpTeilo(
        tester,
        componentHost(
          Stack(
            children: [
              Align(
                alignment: Alignment.topLeft,
                child: TeiloKey('Background', onTap: () {}),
              ),
              TeiloHSheet(
                onDismiss: () => dismissed++,
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('Sync status'),
                      TeiloKey('Inside', onTap: () {}),
                    ],
                  ),
                ),
              ),
            ],
          ),
          expand: true,
        ),
      );
      await tester.pump(TeiloMotion.hsheet);
      await tester.pump();
      expect(
        find.descendant(
          of: find.byType(TeiloHSheet),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Semantics && (widget.properties.scopesRoute ?? false),
          ),
        ),
        findsOneWidget,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(dismissed, 1);
    });
  });
}
