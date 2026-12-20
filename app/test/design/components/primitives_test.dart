import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/motion/draw_check.dart';
import 'package:teilo/design/tokens/tokens.dart';

import '../../support/pump.dart';
import 'component_test_helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('TeiloTile', () {
    testWidgets('renders panel surface and forwards taps', (tester) async {
      var taps = 0;
      await pumpTeilo(
        tester,
        componentHost(
          TeiloTile(
            onTap: () => taps++,
            padding: const EdgeInsets.all(12),
            child: const Text('Lisbon Weekend'),
          ),
        ),
      );

      expect(find.text('Lisbon Weekend'), findsOneWidget);
      await tester.tap(find.text('Lisbon Weekend'));
      await tester.pump();
      expect(taps, 1);

      final box = tester.widget<DecoratedBox>(
        find
            .descendant(
              of: find.byType(TeiloTile),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      final decoration = box.decoration as BoxDecoration;
      expect(decoration.color, TeiloColors.panel);
      expect(decoration.borderRadius, TeiloBorders.all(TeiloRadii.xl));
      expect(decoration.border, isNotNull);
    });

    testWidgets('paper variant uses paper fill and no border', (tester) async {
      await pumpTeilo(
        tester,
        componentHost(const TeiloTile(paper: true, child: Text('Paper'))),
      );

      final box = tester.widget<DecoratedBox>(
        find
            .descendant(
              of: find.byType(TeiloTile),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      final decoration = box.decoration as BoxDecoration;
      expect(decoration.color, TeiloColors.paper);
      expect(decoration.border, isNull);
    });
  });

  group('TeiloKey', () {
    testWidgets('renders label, semantics, tap and minimum hit target', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      var taps = 0;
      await pumpTeilo(
        tester,
        componentHost(
          TeiloKey('Save', icon: LucideIcons.check, onTap: () => taps++),
        ),
      );

      expect(find.text('SAVE'), findsOneWidget);
      expect(find.byIcon(LucideIcons.check), findsOneWidget);
      expect(find.bySemanticsLabel('Save'), findsOneWidget);
      final size = tester.getSize(find.byType(TeiloKey));
      expect(size.height, greaterThanOrEqualTo(TeiloSizes.minTouchTarget));
      expect(size.width, greaterThanOrEqualTo(TeiloSizes.minTouchTarget));

      await tester.tap(find.byType(TeiloKey));
      await tester.pump();
      expect(taps, 1);
      semantics.dispose();
    });

    testWidgets('disabled key ignores taps and uses panel2/faint', (
      tester,
    ) async {
      var taps = 0;
      await pumpTeilo(
        tester,
        componentHost(
          TeiloKey('Disabled', onTap: () => taps++, enabled: false),
        ),
      );

      await tester.tap(find.byType(TeiloKey));
      await tester.pump();
      expect(taps, 0);

      final container = tester.widget<Container>(
        find
            .descendant(
              of: find.byType(TeiloKey),
              matching: find.byType(Container),
            )
            .first,
      );
      final decoration = container.decoration! as BoxDecoration;
      expect(decoration.color, TeiloColors.panel2);
    });

    testWidgets('supports signal/danger variants, sizes and full width', (
      tester,
    ) async {
      await pumpTeilo(
        tester,
        componentHost(
          const Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TeiloKey('Signal', variant: TeiloKeyVariant.signal),
              TeiloKey('Danger', variant: TeiloKeyVariant.danger),
              TeiloKey('Small', size: TeiloKeySize.small),
              SizedBox(
                width: 280,
                child: TeiloKey(
                  'Full',
                  size: TeiloKeySize.tall,
                  fullWidth: true,
                ),
              ),
            ],
          ),
        ),
      );

      expect(find.text('SIGNAL'), findsOneWidget);
      expect(find.text('DANGER'), findsOneWidget);
      expect(find.text('SMALL'), findsOneWidget);
      expect(find.text('FULL'), findsOneWidget);
      final fullWidth = tester.getSize(find.text('FULL'));
      expect(fullWidth.height, greaterThan(0));
      expect(tester.takeException(), isNull);
    });

    testWidgets('shows focus ring on keyboard focus', (tester) async {
      await pumpTeilo(tester, componentHost(TeiloKey('Focus', onTap: () {})));

      expect(find.byKey(const Key('teilo-focus-ring')), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(find.byKey(const Key('teilo-focus-ring')), findsOneWidget);
    });
  });

  group('TeiloCta', () {
    testWidgets('idle taps and uppercases label at 58 px or taller', (
      tester,
    ) async {
      var taps = 0;
      await pumpTeilo(
        tester,
        componentHost(
          SizedBox(width: 320, child: TeiloCta('Sign in', onTap: () => taps++)),
        ),
      );

      expect(find.text('SIGN IN'), findsOneWidget);
      final size = tester.getSize(find.byType(TeiloCta));
      expect(size.height, greaterThanOrEqualTo(TeiloSizes.ctaHeight));

      await tester.tap(find.byType(TeiloCta));
      await tester.pump();
      expect(taps, 1);
    });

    testWidgets('disabled ignores taps, busy shows onBusyLabel, saved checks', (
      tester,
    ) async {
      var taps = 0;
      await pumpTeilo(
        tester,
        componentHost(
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 320,
                child: TeiloCta(
                  'Save',
                  state: TeiloCtaState.disabled,
                  onTap: () => taps++,
                ),
              ),
              SizedBox(
                width: 320,
                child: TeiloCta(
                  'Sign in',
                  state: TeiloCtaState.busy,
                  onBusyLabel: 'Signing in…',
                  onTap: () => taps++,
                ),
              ),
              const SizedBox(
                width: 320,
                child: TeiloCta('Saved', state: TeiloCtaState.saved),
              ),
              const SizedBox(
                width: 320,
                child: TeiloCta('Delete', state: TeiloCtaState.danger),
              ),
            ],
          ),
        ),
      );

      expect(find.text('SAVE'), findsOneWidget);
      expect(find.text('SIGNING IN…'), findsOneWidget);
      expect(find.text('SAVED'), findsOneWidget);
      expect(find.text('DELETE'), findsOneWidget);

      await tester.tap(find.text('SAVE'));
      await tester.pump();
      await tester.tap(find.text('SIGNING IN…'));
      await tester.pump();
      expect(taps, 0);

      expect(find.byType(DrawCheck), findsOneWidget);
      await tester.pump(TeiloMotion.checkDelay + TeiloMotion.check);
      expect(tester.takeException(), isNull);
    });
  });

  group('TeiloTextButton', () {
    testWidgets('variants render and forward taps', (tester) async {
      var taps = 0;
      await pumpTeilo(
        tester,
        componentHost(
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TeiloTextButton('Forgot password?', onTap: () => taps++),
              TeiloTextButton(
                'Server',
                variant: TeiloTextButtonVariant.quiet,
                onTap: () => taps++,
              ),
              TeiloTextButton(
                'Inline',
                variant: TeiloTextButtonVariant.inline,
                onTap: () => taps++,
              ),
              TeiloTextButton(
                'Delete',
                variant: TeiloTextButtonVariant.danger,
                onTap: () => taps++,
              ),
              TeiloTextButton(
                'Record a payment',
                variant: TeiloTextButtonVariant.linkrow,
                onTap: () => taps++,
              ),
            ],
          ),
        ),
      );

      expect(find.text('Forgot password?'), findsOneWidget);
      expect(find.text('SERVER'), findsOneWidget);
      expect(find.text('Inline'), findsOneWidget);
      expect(find.text('Delete'), findsOneWidget);
      expect(find.text('Record a payment'), findsOneWidget);

      await tester.tap(find.text('Forgot password?'));
      await tester.pump();
      expect(taps, 1);
      final size = tester.getSize(find.byType(TeiloTextButton).first);
      expect(size.height, greaterThanOrEqualTo(TeiloSizes.minTouchTarget));
    });
  });

  group('TeiloField', () {
    testWidgets('shows label, enters text, errors, helper and read-only', (
      tester,
    ) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      await pumpTeilo(
        tester,
        componentHost(
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TeiloField(
                'Email',
                controller,
                placeholder: 'you@example.com',
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
              ),
              TeiloField(
                'Email read only',
                TextEditingController(text: 'a@example.com'),
                readOnly: true,
              ),
              TeiloField(
                'Amount',
                TextEditingController(),
                errorText: 'Required',
                helperText: 'Exact cents',
              ),
            ],
          ),
        ),
      );

      expect(find.text('EMAIL'), findsOneWidget);
      expect(find.text('you@example.com'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'bob@example.com');
      expect(controller.text, 'bob@example.com');

      final readOnly = tester.widget<TextField>(find.byType(TextField).at(1));
      expect(readOnly.readOnly, isTrue);
      expect(find.text('Required'), findsOneWidget);
      expect(find.text('Exact cents'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('focus ring appears when the field gains focus', (
      tester,
    ) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      await pumpTeilo(tester, componentHost(TeiloField('Name', controller)));

      expect(find.byKey(const Key('teilo-focus-ring')), findsNothing);
      await tester.tap(find.byType(TextField));
      await tester.pump();
      expect(find.byKey(const Key('teilo-focus-ring')), findsOneWidget);
    });
  });

  group('TeiloSearch', () {
    testWidgets('filters, shows clear button and clears controller', (
      tester,
    ) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      final queries = <String>[];
      await pumpTeilo(
        tester,
        componentHost(
          TeiloSearch(
            controller,
            placeholder: 'Search friends',
            onChanged: queries.add,
          ),
        ),
      );

      expect(find.byKey(const Key('teilo-search-clear')), findsNothing);
      await tester.enterText(find.byType(TextField), 'bob');
      await tester.pump();
      expect(queries.last, 'bob');
      expect(find.byKey(const Key('teilo-search-clear')), findsOneWidget);
      expect(
        tester.getSize(find.byKey(const Key('teilo-search-clear'))),
        const Size(TeiloSizes.minTouchTarget, TeiloSizes.minTouchTarget),
      );

      await tester.tap(find.byKey(const Key('teilo-search-clear')));
      await tester.pump();
      expect(controller.text, isEmpty);
      expect(queries.last, '');
      expect(find.byKey(const Key('teilo-search-clear')), findsNothing);
    });
  });

  group('TeiloSegmented', () {
    testWidgets('selects options, reports taps and exposes selected state', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      var selected = 'Equally';
      var changes = 0;
      await pumpTeilo(
        tester,
        StatefulBuilder(
          builder: (context, setState) {
            return componentHost(
              SizedBox(
                width: 340,
                child: TeiloSegmented<String>(
                  const [
                    TeiloSegmentOption(value: 'Equally', label: 'Equally'),
                    TeiloSegmentOption(value: 'Percent', label: 'Percent'),
                    TeiloSegmentOption(value: 'Shares', label: 'Shares'),
                    TeiloSegmentOption(value: 'Exact', label: 'Exact'),
                  ],
                  selected,
                  (value) {
                    changes++;
                    setState(() => selected = value);
                  },
                ),
              ),
            );
          },
        ),
      );

      expect(find.text('EQUALLY'), findsOneWidget);
      expect(find.text('PERCENT'), findsOneWidget);
      expect(find.byKey(const Key('teilo-segment-thumb')), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Equally')),
        isSemantics(
          label: 'Equally',
          isButton: true,
          hasTapAction: true,
          hasSelectedState: true,
          isSelected: true,
        ),
      );
      await tester.tap(find.text('PERCENT'));
      await tester.pump();
      expect(changes, 1);
      expect(selected, 'Percent');
      final size = tester.getSize(find.byType(TeiloSegmented<String>));
      expect(size.height, greaterThanOrEqualTo(TeiloSizes.minTouchTarget));
      semantics.dispose();
    });

    testWidgets('supports a three-column control', (tester) async {
      await pumpTeilo(
        tester,
        componentHost(
          SizedBox(
            width: 340,
            child: TeiloSegmented<String>(
              const [
                TeiloSegmentOption(value: 'a', label: 'Expenses'),
                TeiloSegmentOption(value: 'b', label: 'Balances'),
                TeiloSegmentOption(value: 'c', label: 'Payments'),
              ],
              'b',
              (_) {},
              columns: 3,
            ),
          ),
        ),
      );
      expect(find.text('BALANCES'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('TeiloToggle', () {
    testWidgets('exposes switch semantics, toggles and hit target', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      var value = false;
      await pumpTeilo(
        tester,
        StatefulBuilder(
          builder: (context, setState) => componentHost(
            TeiloToggle(
              value,
              (next) => setState(() => value = next),
              semanticLabel: 'Simplify debts',
            ),
          ),
        ),
      );

      expect(find.bySemanticsLabel('Simplify debts'), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Simplify debts')),
        isSemantics(hasToggledState: true, isToggled: false),
      );
      final size = tester.getSize(find.byType(TeiloToggle));
      expect(size.height, greaterThanOrEqualTo(TeiloSizes.minTouchTarget));
      expect(size.width, greaterThanOrEqualTo(TeiloSizes.minTouchTarget));

      await tester.tap(find.byType(TeiloToggle));
      await tester.pump();
      expect(value, isTrue);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Simplify debts')),
        isSemantics(isToggled: true),
      );
      semantics.dispose();
    });
  });

  group('TeiloCheckbox', () {
    testWidgets('exposes checked semantics, toggles and hit target', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      var value = false;
      await pumpTeilo(
        tester,
        StatefulBuilder(
          builder: (context, setState) => componentHost(
            TeiloCheckbox(
              value,
              (next) => setState(() => value = next),
              semanticLabel: 'Include Ana',
            ),
          ),
        ),
      );

      expect(
        tester.getSemantics(find.bySemanticsLabel('Include Ana')),
        isSemantics(hasCheckedState: true, isChecked: false),
      );
      final size = tester.getSize(find.byType(TeiloCheckbox));
      expect(size.height, greaterThanOrEqualTo(TeiloSizes.minTouchTarget));
      expect(size.width, greaterThanOrEqualTo(TeiloSizes.minTouchTarget));

      await tester.tap(find.byType(TeiloCheckbox));
      await tester.pump();
      expect(value, isTrue);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Include Ana')),
        isSemantics(isChecked: true),
      );
      semantics.dispose();
    });
  });

  group('TeiloStepper', () {
    testWidgets('dec/inc callbacks, disabled bounds and hit target', (
      tester,
    ) async {
      var dec = 0;
      var inc = 0;
      await pumpTeilo(
        tester,
        componentHost(
          TeiloStepper('25%', () => dec++, () => inc++, canInc: false),
        ),
      );

      expect(find.text('25%'), findsOneWidget);
      expect(
        tester.getSize(find.byKey(const Key('teilo-stepper-dec'))).height,
        greaterThanOrEqualTo(TeiloSizes.minTouchTarget),
      );
      expect(
        tester.getSize(find.byKey(const Key('teilo-stepper-inc'))).height,
        greaterThanOrEqualTo(TeiloSizes.minTouchTarget),
      );
      await tester.tap(find.byKey(const Key('teilo-stepper-dec')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('teilo-stepper-inc')));
      await tester.pump();
      expect(dec, 1);
      expect(inc, 0);
    });
  });

  group('TeiloAmountKeypad', () {
    testWidgets(
      'appends digits, strips leading zeros, caps at ten and deletes',
      (tester) async {
        final controller = TextEditingController();
        addTearDown(controller.dispose);
        var done = 0;
        await pumpTeilo(
          tester,
          componentHost(
            TeiloAmountKeypad(controller, onDone: () => done++),
            width: 340,
          ),
        );

        expect(find.text('Typed in cents · always exact'), findsOneWidget);
        expect(find.byKey(const Key('teilo-keypad-caret')), findsOneWidget);

        await tester.tap(find.text('1'));
        await tester.pump();
        await tester.tap(find.text('0'));
        await tester.pump();
        await tester.tap(find.text('0'));
        await tester.pump();
        expect(controller.text, '100');
        expect(find.text('1.00'), findsOneWidget);

        controller.clear();
        await tester.pump();
        await tester.tap(find.text('0'));
        await tester.pump();
        expect(controller.text, '0');
        await tester.tap(find.text('5'));
        await tester.pump();
        expect(controller.text, '5');

        controller.clear();
        await tester.pump();
        await tester.tap(find.text('00'));
        await tester.pump();
        expect(controller.text, '0');
        await tester.tap(find.text('7'));
        await tester.pump();
        expect(controller.text, '7');

        controller.clear();
        await tester.pump();
        for (final digit in [
          '1',
          '2',
          '3',
          '4',
          '5',
          '6',
          '7',
          '8',
          '9',
          '0',
        ]) {
          await tester.tap(find.text(digit));
          await tester.pump();
        }
        expect(controller.text, '1234567890');
        await tester.tap(find.text('1'));
        await tester.pump();
        expect(controller.text.length, 10);

        await tester.tap(find.byKey(const Key('teilo-keypad-delete')));
        await tester.pump();
        expect(controller.text, '123456789');

        await tester.tap(find.text('DONE'));
        await tester.pump();
        expect(done, 1);
      },
    );

    testWidgets('whole-units mode uses yen hint and whole display', (
      tester,
    ) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      await pumpTeilo(
        tester,
        componentHost(
          TeiloAmountKeypad(controller, wholeUnits: true, currencySymbol: '¥'),
          width: 340,
        ),
      );

      expect(find.text('Typed in yen · no decimals'), findsOneWidget);
      await tester.tap(find.text('4'));
      await tester.pump();
      expect(controller.text, '4');
      expect(find.text('¥'), findsOneWidget);
      expect(find.text('4'), findsWidgets);
    });
  });

  group('accessibility regression fixes', () {
    testWidgets('stepper buttons expose localized default semantics', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      var dec = 0;
      var inc = 0;
      await pumpTeilo(
        tester,
        componentHost(TeiloStepper('25%', () => dec++, () => inc++)),
      );
      expect(find.bySemanticsLabel('Decrease'), findsOneWidget);
      expect(find.bySemanticsLabel('Increase'), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Decrease')),
        isSemantics(label: 'Decrease', isButton: true, hasTapAction: true),
      );
      await tester.tap(find.bySemanticsLabel('Decrease'));
      await tester.pump();
      await tester.tap(find.bySemanticsLabel('Increase'));
      await tester.pump();
      expect(dec, 1);
      expect(inc, 1);
      semantics.dispose();
    });

    testWidgets('checkbox merges with an adjacent row label', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpTeilo(
        tester,
        componentHost(
          MergeSemantics(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                TeiloCheckbox(false, (_) {}),
                const SizedBox(width: 8),
                const Text('Ana'),
              ],
            ),
          ),
        ),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('Ana')),
        isSemantics(
          label: 'Ana',
          hasCheckedState: true,
          isChecked: false,
          hasTapAction: true,
        ),
      );
      semantics.dispose();
    });
  });
}
