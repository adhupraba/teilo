import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/sync/sync_state.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/groups/data/groups_repository.dart';
import 'package:teilo/features/groups/presentation/group_detail_placeholder.dart';
import 'package:teilo/features/groups/presentation/new_group_sheet.dart';
import 'package:teilo/features/groups/presentation/widgets/currency_picker.dart';
import 'package:teilo/features/groups/presentation/widgets/icon_colour_picker.dart';

import '../../app/router_test_helpers.dart';
import '../../support/golden.dart';
import 'groups_test_helpers.dart';

Finder _nameField() => find.descendant(
  of: find.byKey(const Key('new-group-name-field')),
  matching: find.byType(TextField),
);

Finder _currencySearch() => find.descendant(
  of: find.byKey(const Key('currency-search')),
  matching: find.byType(TextField),
);

Future<void> _openSheet(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('groups-new-group')));
  await tester.pumpAndSettle();
  expect(find.byType(NewGroupSheet), findsOneWidget);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CurrencyCatalog catalog;
  setUpAll(() async {
    catalog = await CurrencyCatalog.fromAsset();
  });

  group('groupMonogramFor', () {
    test('uses alphanumeric initials and localized fallback', () {
      expect(groupMonogramFor('Goa · Nov 2026'), 'GN');
      expect(groupMonogramFor('Trip & Fun'), 'TF');
      expect(groupMonogramFor('Flat 12B'), 'F1');
      expect(groupMonogramFor('Lisbon Weekend'), 'LW');
      expect(groupMonogramFor('Tokyo'), 'TO');
      expect(groupMonogramFor('🎉🎉'), '');
      expect(groupMonogramFor('🎉🎉', fallback: 'NG'), 'NG');
      expect(groupMonogramFor('   '), '');
      expect(groupMonogramFor(''), '');
    });
  });

  group('NewGroupSheet', () {
    testWidgets('defaults, live preview, validation and pickers update', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await pumpGroupsScreen(tester, db: db, catalog: catalog);
      await _openSheet(tester);

      expect(find.text('New group'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      expect(find.byKey(const Key('new-group-preview')), findsOneWidget);
      expect(find.text('NG'), findsNWidgets(2));
      expect(find.text('US DOLLAR'), findsOneWidget);

      final picker = tester.widget<CurrencyPicker>(find.byType(CurrencyPicker));
      expect(picker.selected, 'USD');

      var iconColour = tester.widget<IconColourPicker>(
        find.byType(IconColourPicker),
      );
      expect(iconColour.icon, '');
      expect(iconColour.color, 1);
      expect(iconColour.monogram, 'NG');

      var toggle = tester.widget<TeiloToggle>(find.byType(TeiloToggle));
      expect(toggle.value, isTrue);

      final cta = find.byKey(const Key('new-group-create'));
      expect(tester.widget<TeiloCta>(cta).state, TeiloCtaState.disabled);

      await tester.enterText(_nameField(), 'Porto Spring');
      await tester.pump();
      expect(find.text('PS'), findsNWidgets(2));
      expect(tester.widget<TeiloCta>(cta).state, TeiloCtaState.idle);
      expect(
        tester.widget<IconColourPicker>(find.byType(IconColourPicker)).monogram,
        'PS',
      );

      await tester.enterText(_nameField(), 'a' * 81);
      await tester.pump();
      expect(find.text('Use 80 characters or fewer.'), findsOneWidget);
      expect(tester.widget<TeiloCta>(cta).state, TeiloCtaState.disabled);

      await tester.enterText(_nameField(), 'a' * 80);
      await tester.pump();
      expect(find.text('Use 80 characters or fewer.'), findsNothing);
      expect(tester.widget<TeiloCta>(cta).state, TeiloCtaState.idle);

      await tester.enterText(_nameField(), '');
      await tester.pump();
      expect(find.text('Enter a group name.'), findsOneWidget);
      expect(tester.widget<TeiloCta>(cta).state, TeiloCtaState.disabled);

      await tester.enterText(_nameField(), 'Porto Spring');
      await tester.pump();
      await tester.ensureVisible(find.byKey(const Key('icon-option-plane')));
      await tester.tap(find.byKey(const Key('icon-option-plane')));
      await tester.pump();
      iconColour = tester.widget<IconColourPicker>(
        find.byType(IconColourPicker),
      );
      expect(iconColour.icon, 'plane');
      final preview = tester.widget<TeiloGroupTile>(
        find.byKey(const Key('new-group-preview')),
      );
      expect(preview.icon, LucideIcons.plane);
      expect(preview.code, 'PS');

      await tester.ensureVisible(find.byKey(const Key('colour-option-3')));
      await tester.tap(find.byKey(const Key('colour-option-3')));
      await tester.pump();
      iconColour = tester.widget<IconColourPicker>(
        find.byType(IconColourPicker),
      );
      expect(iconColour.color, 3);
      expect(
        tester
            .widget<TeiloGroupTile>(find.byKey(const Key('new-group-preview')))
            .tone,
        TeiloTone.rose,
      );

      await tester.ensureVisible(find.byKey(const Key('new-group-simplify')));
      await tester.tap(find.byKey(const Key('new-group-simplify')));
      await tester.pump();
      toggle = tester.widget<TeiloToggle>(find.byType(TeiloToggle));
      expect(toggle.value, isFalse);

      expect(find.textContaining('Delete group'), findsNothing);
      expect(find.textContaining('Leave group'), findsNothing);
    });

    testWidgets('currency search filters fixture and shows no-match', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await pumpGroupsScreen(tester, db: db, catalog: catalog);
      await _openSheet(tester);

      for (final code in <String>['EUR', 'GBP', 'USD', 'INR', 'JPY', 'CHF']) {
        expect(
          find.byKey(Key('currency-option-$code')),
          findsOneWidget,
          reason: code,
        );
      }
      expect(find.byKey(const Key('currency-option-AUD')), findsNothing);
      expect(find.byKey(const Key('currency-option-PLN')), findsNothing);

      await tester.enterText(_currencySearch(), 'japanese');
      await tester.pump();
      expect(find.byKey(const Key('currency-option-JPY')), findsOneWidget);
      expect(find.byKey(const Key('currency-option-EUR')), findsNothing);
      expect(find.textContaining('No currency matches'), findsNothing);

      await tester.enterText(_currencySearch(), 'zzzz');
      await tester.pump();
      expect(find.text('No currency matches “zzzz”'), findsOneWidget);
      expect(find.byKey(const Key('currency-option-JPY')), findsNothing);
      expect(find.byKey(const Key('currency-option-EUR')), findsNothing);

      await tester.tap(find.byKey(const Key('teilo-search-clear')));
      await tester.pump();
      expect(find.text('No currency matches “zzzz”'), findsNothing);
      expect(find.byKey(const Key('currency-option-EUR')), findsOneWidget);
      expect(find.byKey(const Key('currency-option-JPY')), findsOneWidget);

      await tester.enterText(_currencySearch(), 'JPY');
      await tester.pump();
      await tester.tap(find.byKey(const Key('currency-option-JPY')));
      await tester.pump();
      final picker = tester.widget<CurrencyPicker>(find.byType(CurrencyPicker));
      expect(picker.selected, 'JPY');
      expect(find.text('JAPANESE YEN'), findsOneWidget);
    });

    testWidgets('create writes group, owner membership, outbox and currency', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      final sync = TestSyncController(const SyncState());
      await pumpGroupsScreen(
        tester,
        db: db,
        catalog: catalog,
        syncController: sync,
      );
      await _openSheet(tester);

      final cta = find.byKey(const Key('new-group-create'));
      expect(tester.widget<TeiloCta>(cta).state, TeiloCtaState.disabled);

      await tester.enterText(_nameField(), 'Porto Spring');
      await tester.pump();
      expect(tester.widget<TeiloCta>(cta).state, TeiloCtaState.idle);

      await tester.ensureVisible(cta);
      await tester.tap(cta);
      await tester.pumpAndSettle();

      expect(find.byType(NewGroupSheet), findsNothing);

      final groups = await db.groupsDao.getActiveGroups();
      expect(groups, hasLength(1));
      final group = groups.single;
      expect(group.name, 'Porto Spring');
      expect(group.currency, 'USD');
      expect(group.icon, '');
      expect(group.color, 1);
      expect(group.simplifyDebts, isTrue);
      expect(group.createdBy, 'user-1');
      expect(group.serverVersion, 1);

      final members = await db.groupMembersDao.getMembers(group.id);
      expect(members, hasLength(1));
      expect(members.single.userId, 'user-1');
      expect(members.single.role, 'owner');
      expect(members.single.leftAt, isNull);

      final outbox = await db.outboxDao.getAll();
      expect(outbox, hasLength(1));
      expect(outbox.single.entityType, 'group');
      expect(outbox.single.entityId, group.id);
      expect(outbox.single.groupId, group.id);
      expect(outbox.single.op, 'create');
      final payload =
          jsonDecode(outbox.single.payload!) as Map<String, dynamic>;
      expect(payload['id'], group.id);
      expect(payload['name'], 'Porto Spring');
      expect(payload['currency'], 'USD');
      expect(payload['icon'], '');
      expect(payload['color'], 1);
      expect(payload['simplify_debts'], isTrue);

      expect(await db.localMetaDao.get(LocalMetaKeys.lastGroupCurrency), 'USD');
      expect(sync.calls, contains('kick'));
    });

    testWidgets('cancel dismisses without writing', (tester) async {
      final db = openGroupsTestDb();
      await pumpGroupsScreen(tester, db: db, catalog: catalog);
      await _openSheet(tester);

      await tester.enterText(_nameField(), 'Porto Spring');
      await tester.pump();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(find.byType(NewGroupSheet), findsNothing);
      expect(await db.groupsDao.getActiveGroups(), isEmpty);
      expect(await db.outboxDao.getAll(), isEmpty);
    });

    testWidgets('create group stores chosen values and navigates to detail', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedIn('user-1'),
        bootState: const BootState.readyAuthenticated(testAuthUser),
        database: db,
      );
      expect(harness.path, '/groups');

      await _openSheet(tester);
      await tester.enterText(_nameField(), 'Tokyo Spring');
      await tester.pump();
      await tester.enterText(_currencySearch(), 'JPY');
      await tester.pump();
      await tester.tap(find.byKey(const Key('currency-option-JPY')));
      await tester.pump();
      await tester.ensureVisible(find.byKey(const Key('icon-option-plane')));
      await tester.tap(find.byKey(const Key('icon-option-plane')));
      await tester.pump();
      await tester.ensureVisible(find.byKey(const Key('colour-option-3')));
      await tester.tap(find.byKey(const Key('colour-option-3')));
      await tester.pump();
      await tester.ensureVisible(find.byKey(const Key('new-group-simplify')));
      await tester.tap(find.byKey(const Key('new-group-simplify')));
      await tester.pump();

      final cta = find.byKey(const Key('new-group-create'));
      await tester.ensureVisible(cta);
      await tester.tap(cta);
      await tester.pumpAndSettle();

      final group = (await db.groupsDao.getActiveGroups()).single;
      expect(group.name, 'Tokyo Spring');
      expect(group.currency, 'JPY');
      expect(group.icon, 'plane');
      expect(group.color, 3);
      expect(group.simplifyDebts, isFalse);
      expect(await db.localMetaDao.get(LocalMetaKeys.lastGroupCurrency), 'JPY');

      expect(harness.path, '/groups/${group.id}');
      expect(find.byType(GroupDetailPlaceholderScreen), findsOneWidget);
      expect(find.byKey(const Key('group-detail-group-id')), findsOneWidget);
    });
  });

  group('New group goldens', () {
    goldenTest(
      'new_group_sheet',
      (context) => ProviderScope(
        overrides: [
          currencyCatalogProvider.overrideWithValue(
            AsyncValue<CurrencyCatalog>.data(catalog),
          ),
          newGroupDefaultCurrencyProvider.overrideWithValue(
            const AsyncValue<String>.data('EUR'),
          ),
        ],
        child: const Scaffold(
          backgroundColor: TeiloColors.graphite,
          body: NewGroupSheet(onCancel: _noop),
        ),
      ),
      platforms: const <TargetPlatform>[
        TargetPlatform.iOS,
        TargetPlatform.android,
      ],
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) async {
        await tester.enterText(_nameField(), 'Porto Spring');
        await tester.pump();
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pump();
      },
    );
  });
}

void _noop() {}
