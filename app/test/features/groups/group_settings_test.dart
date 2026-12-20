import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/api/api.dart'
    show ApiClient, ConflictFailure, NetworkFailure, Problem, ValidationFailure;
import 'package:teilo/core/api/models/models.dart'
    show InviteListItem, InviteListResponse, UpdateGroupRequest;
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/database/providers.dart';
import 'package:teilo/core/ledger/balance_calculator.dart';
import 'package:teilo/core/ledger/group_ledger.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/sync/mutation_writer.dart';
import 'package:teilo/core/sync/notice_controller.dart';
import 'package:teilo/core/sync/sync_controller.dart';
import 'package:teilo/core/sync/sync_state.dart';
import 'package:teilo/core/time/clock.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/groups/data/groups_repository.dart';
import 'package:teilo/features/groups/data/invites_repository.dart';
import 'package:teilo/features/groups/presentation/group_settings_screen.dart';
import 'package:teilo/features/groups/presentation/widgets/icon_colour_picker.dart';
import 'package:teilo/features/groups/presentation/widgets/owner_rules.dart';

import '../../app/router_test_helpers.dart';
import '../../core/database/database_test_utils.dart';
import '../../support/fake_api.dart';
import '../../support/golden.dart';
import '../../support/pump.dart';
import 'groups_test_helpers.dart';

class _FakeGroupsRepository extends GroupsRepository {
  new({
    required AppDatabase appDb,
    required TeiloClock teiloClock,
    this.updateError,
    this.leaveError,
    this.deleteError,
  }) : super(
         db: appDb,
         userId: 'user-1',
         writer: MutationWriter(
           db: appDb,
           userId: 'user-1',
           kickSync: () {},
           clock: teiloClock,
         ),
         clock: teiloClock,
         kick: () {},
       );

  final Object? updateError;
  final Object? leaveError;
  final Object? deleteError;

  @override
  Future<void> updateGroup(String groupId, UpdateGroupRequest request) {
    final error = updateError;
    if (error != null) {
      Error.throwWithStackTrace(error, StackTrace.current);
    }
    return super.updateGroup(groupId, request);
  }

  @override
  Future<void> leaveGroup(String groupId) {
    final error = leaveError;
    if (error != null) {
      Error.throwWithStackTrace(error, StackTrace.current);
    }
    return super.leaveGroup(groupId);
  }

  @override
  Future<void> deleteGroup(String groupId, int baseVersion) {
    final error = deleteError;
    if (error != null) {
      Error.throwWithStackTrace(error, StackTrace.current);
    }
    return super.deleteGroup(groupId, baseVersion);
  }
}

Future<ProviderContainer> _pumpSettingsScreen(
  WidgetTester tester, {
  required AppDatabase db,
  required CurrencyCatalog catalog,
  String groupId = 'g-eur',
  TeiloClock? clock,
  ApiClient? apiClient,
  GroupsRepository? groupsRepository,
  TestSnapshotRefresher? snapshotRefresher,
  TargetPlatform platform = TargetPlatform.iOS,
  bool reducedMotion = false,
  double textScale = 1,
  bool settle = true,
}) async {
  final container = ProviderContainer(
    overrides: <Override>[
      ...groupDetailOverrides(
        db: db,
        catalog: catalog,
        clock: clock ?? testGroupsClock(),
        apiClient: apiClient ?? FakeApi(),
        snapshotRefresher: snapshotRefresher,
      ),
      if (groupsRepository != null)
        groupsRepositoryProvider.overrideWithValue(groupsRepository),
    ],
  );
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.idle();
    container.dispose();
    await tester.idle();
    await tester.pump(const Duration(milliseconds: 1));
    await tester.idle();
  });
  debugDefaultTargetPlatformOverride = platform;
  addTearDown(() {
    debugDefaultTargetPlatformOverride = null;
  });
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: TeiloTestHost(
        platform: platform,
        textScale: textScale,
        reducedMotion: reducedMotion,
        child: GroupSettingsScreen(groupId: groupId),
      ),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
  return container;
}

Finder _nameField() => find.descendant(
  of: find.byKey(const Key('settings-name-field')),
  matching: find.byType(TextField),
);

Future<void> _seedSettingsFixture(
  AppDatabase db, {
  String groupId = 'g-eur',
  String name = 'Lisbon Weekend',
  String currency = 'EUR',
  String icon = 'plane',
  int color = 0,
  bool withRows = true,
  bool ownerIsCurrentUser = true,
  bool includeBob = true,
  bool includeMeera = true,
  bool bobHistory = false,
}) async {
  await seedProfile(db, id: 'user-1', displayName: 'Alice');
  await seedProfile(db, id: 'bob', displayName: 'Bob');
  await seedProfile(db, id: 'meera', displayName: 'Meera');
  await seedGroup(
    db,
    id: groupId,
    name: name,
    currency: currency,
    icon: icon,
    color: color,
    ownerId: ownerIsCurrentUser ? 'user-1' : 'bob',
  );
  await seedMember(
    db,
    groupId: groupId,
    userId: 'user-1',
    role: ownerIsCurrentUser ? 'owner' : 'member',
  );
  if (includeBob) {
    await seedMember(
      db,
      groupId: groupId,
      userId: 'bob',
      role: ownerIsCurrentUser ? 'member' : 'owner',
    );
  }
  if (includeMeera) {
    await seedMember(db, groupId: groupId, userId: 'meera');
  }
  if (withRows) {
    await seedExpense(
      db,
      id: '$groupId-dinner',
      groupId: groupId,
      description: 'Dinner at Time Out Market',
      amountMinor: 4500,
      currency: currency,
      category: 'food_drink',
      payers: const <String, int>{'user-1': 4500},
      splits: includeBob && includeMeera
          ? const <String, int>{'user-1': 1500, 'bob': 1500, 'meera': 1500}
          : includeBob
          ? const <String, int>{'user-1': 2250, 'bob': 2250}
          : const <String, int>{'user-1': 4500},
    );
    if (bobHistory) {
      await seedSettlement(
        db,
        id: '$groupId-bob-cover',
        groupId: groupId,
        fromUserId: 'bob',
        toUserId: 'user-1',
        amountMinor: 1500,
        currency: currency,
      );
      await seedSettlement(
        db,
        id: '$groupId-bob-repay',
        groupId: groupId,
        fromUserId: 'user-1',
        toUserId: 'bob',
        amountMinor: 1500,
        currency: currency,
      );
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CurrencyCatalog catalog;
  setUpAll(() async {
    catalog = await CurrencyCatalog.fromAsset();
  });

  group('owner rules', () {
    test('leave and delete block reasons cover every eligibility rule', () {
      expect(
        leaveBlockReason(left: true, activeMemberCount: 3, pairwiseZero: true),
        LeaveBlockReason.unavailable,
      );
      expect(
        leaveBlockReason(left: false, activeMemberCount: 1, pairwiseZero: true),
        LeaveBlockReason.onlyMember,
      );
      expect(
        leaveBlockReason(
          left: false,
          activeMemberCount: 3,
          pairwiseZero: false,
        ),
        LeaveBlockReason.nonZeroBalance,
      );
      expect(
        leaveBlockReason(left: false, activeMemberCount: 2, pairwiseZero: true),
        LeaveBlockReason.none,
      );

      expect(
        deleteBlockReason(left: true, isOwner: true, hasAnyRows: false),
        DeleteBlockReason.unavailable,
      );
      expect(
        deleteBlockReason(left: false, isOwner: false, hasAnyRows: false),
        DeleteBlockReason.notOwner,
      );
      expect(
        deleteBlockReason(left: false, isOwner: true, hasAnyRows: true),
        DeleteBlockReason.hasRows,
      );
      expect(
        deleteBlockReason(left: false, isOwner: true, hasAnyRows: false),
        DeleteBlockReason.none,
      );
    });

    test(
      'remove member eligibility requires owner, self guard and history',
      () {
        expect(
          canRemoveGroupMember(
            isOwner: true,
            left: false,
            actorUserId: 'user-1',
            memberUserId: 'bob',
            memberIsActive: true,
            pairwiseZero: true,
            hasHistory: false,
          ),
          isTrue,
        );
        expect(
          canRemoveGroupMember(
            isOwner: false,
            left: false,
            actorUserId: 'user-1',
            memberUserId: 'bob',
            memberIsActive: true,
            pairwiseZero: true,
            hasHistory: false,
          ),
          isFalse,
        );
        expect(
          canRemoveGroupMember(
            isOwner: true,
            left: false,
            actorUserId: 'user-1',
            memberUserId: 'user-1',
            memberIsActive: true,
            pairwiseZero: true,
            hasHistory: false,
          ),
          isFalse,
        );
        expect(
          canRemoveGroupMember(
            isOwner: true,
            left: false,
            actorUserId: 'user-1',
            memberUserId: 'bob',
            memberIsActive: true,
            pairwiseZero: true,
            hasHistory: true,
          ),
          isFalse,
        );
        expect(
          canRemoveGroupMember(
            isOwner: true,
            left: false,
            actorUserId: 'user-1',
            memberUserId: 'bob',
            memberIsActive: true,
            pairwiseZero: false,
            hasHistory: false,
          ),
          isFalse,
        );
      },
    );
  });

  group('groupSettingsProvider', () {
    test(
      'exposes owner, members, paid totals, history and row lock state',
      () async {
        final db = openGroupsTestDb();
        await _seedSettingsFixture(db);
        final container = createGroupDetailContainer(
          db: db,
          catalog: catalog,
          clock: testGroupsClock(),
        );
        addTearDown(container.dispose);
        final sub = container.listen(groupSettingsProvider('g-eur'), (_, _) {});
        addTearDown(sub.close);
        final data = await container.read(
          groupSettingsProvider('g-eur').future,
        );
        expect(data, isNotNull);
        expect(data!.group.id, 'g-eur');
        expect(data.ownerUserId, 'user-1');
        expect(data.isOwner, isTrue);
        expect(data.left, isFalse);
        expect(data.members.map((member) => member.userId).toList(), <String>[
          'user-1',
          'bob',
          'meera',
        ]);
        expect(data.hasRowsIncludingDeleted, isTrue);
        expect(data.paidMinorByMember, <String, int>{
          'user-1': 4500,
          'bob': 0,
          'meera': 0,
        });
        expect(data.memberIdsWithHistory, <String>{'user-1', 'bob', 'meera'});
        expect(data.ledger.standWhere('user-1'), 3000);
        expect(data.activeInvites, isEmpty);
      },
    );

    test(
      'counts only active local invites and marks soft-deleted rows in lock',
      () async {
        final db = openGroupsTestDb();
        await _seedSettingsFixture(db, withRows: false);
        final clock = testGroupsClock();
        final now = clock.now().toUtc();
        await seedExpense(
          db,
          id: 'e-deleted',
          groupId: 'g-eur',
          description: 'Deleted dinner',
          amountMinor: 1000,
          payers: const <String, int>{'user-1': 1000},
          splits: const <String, int>{'user-1': 1000},
        );
        await db.expensesDao.softDeleteExpense(
          'e-deleted',
          serverVersion: 2,
          updatedAt: now,
        );
        await seedSettlement(
          db,
          id: 's-deleted',
          groupId: 'g-eur',
          fromUserId: 'user-1',
          toUserId: 'bob',
          amountMinor: 500,
        );
        await db.settlementsDao.softDeleteSettlement(
          's-deleted',
          serverVersion: 2,
          updatedAt: now,
        );
        await db.localInvitesDao.upsert(
          LocalInvitesCompanion.insert(
            id: 'inv-active',
            groupId: 'g-eur',
            url: const Value('https://teilo.app/join/secret-active'),
            expiresAt: now.add(const Duration(days: 7)),
            maxUses: 10,
            uses: 0,
            createdAt: now,
          ),
        );
        await db.localInvitesDao.upsert(
          LocalInvitesCompanion.insert(
            id: 'inv-expired',
            groupId: 'g-eur',
            url: const Value('https://teilo.app/join/secret-expired'),
            expiresAt: now.subtract(const Duration(minutes: 1)),
            maxUses: 10,
            uses: 0,
            createdAt: now.subtract(const Duration(days: 2)),
          ),
        );
        await db.localInvitesDao.upsert(
          LocalInvitesCompanion.insert(
            id: 'inv-revoked',
            groupId: 'g-eur',
            url: const Value('https://teilo.app/join/secret-revoked'),
            expiresAt: now.add(const Duration(days: 7)),
            maxUses: 10,
            uses: 0,
            createdAt: now,
            revoked: const Value(true),
          ),
        );
        final container = createGroupDetailContainer(
          db: db,
          catalog: catalog,
          clock: clock,
        );
        addTearDown(container.dispose);
        final sub = container.listen(groupSettingsProvider('g-eur'), (_, _) {});
        addTearDown(sub.close);
        final data = await container.read(
          groupSettingsProvider('g-eur').future,
        );
        expect(data!.hasRowsIncludingDeleted, isTrue);
        expect(data.activeInvites.map((link) => link.id).toList(), <String>[
          'inv-active',
        ]);
      },
    );
  });

  group('GroupSettingsScreen', () {
    testWidgets(
      'renders owner, live preview, locked currency and disabled danger rows',
      (tester) async {
        final db = openGroupsTestDb();
        await _seedSettingsFixture(db);
        await _pumpSettingsScreen(
          tester,
          db: db,
          catalog: catalog,
          reducedMotion: true,
        );

        expect(find.byKey(const Key('group-settings-screen')), findsOneWidget);
        expect(find.text('LISBON WEEKEND · EUR'), findsOneWidget);
        expect(find.text('YOU ARE THE OWNER'), findsOneWidget);
        expect(find.text('Group settings'), findsOneWidget);
        final preview = tester.widget<GroupSettingsPreviewTile>(
          find.byKey(const Key('settings-preview')),
        );
        expect(preview.code, 'LW');
        expect(preview.tone, TeiloTone.sig);
        expect(preview.icon, isNotNull);
        expect(
          tester.widget<GroupIconPicker>(find.byType(GroupIconPicker)).icon,
          'plane',
        );
        expect(
          tester
              .widget<GroupColourPicker>(find.byType(GroupColourPicker))
              .color,
          0,
        );
        expect(find.text('Currency · EUR'), findsOneWidget);
        expect(find.text('LOCKED · EXPENSES EXIST'), findsOneWidget);
        expect(find.byKey(const Key('settings-currency-lock')), findsOneWidget);
        expect(find.byKey(const Key('settings-currency-change')), findsNothing);
        expect(
          find.text(
            'Currency can only change while the group has no expenses or '
            'payments at all, soft-deleted ones included.',
          ),
          findsOneWidget,
        );

        final simplify = tester.widget<TeiloInteractive>(
          find.byKey(const Key('settings-simplify')),
        );
        expect(simplify.toggled, isTrue);
        final mute = tester.widget<TeiloInteractive>(
          find.byKey(const Key('settings-mute')),
        );
        expect(mute.toggled, isFalse);
        expect(find.text('3 MEMBERS · 0 ACTIVE LINKS'), findsOneWidget);

        final leave = tester.widget<TeiloInteractive>(
          find.byKey(const Key('settings-leave')),
        );
        expect(leave.enabled, isFalse);
        expect(
          find.text('SETTLE YOUR BALANCE IN THIS GROUP FIRST.'),
          findsOneWidget,
        );
        final delete = tester.widget<TeiloInteractive>(
          find.byKey(const Key('settings-delete')),
        );
        expect(delete.enabled, isFalse);
        expect(
          find.text('ONLY AVAILABLE BEFORE THE FIRST EXPENSE OR PAYMENT.'),
          findsOneWidget,
        );
        expect(find.text('DANGER ZONE'), findsOneWidget);
        expect(find.text('CAREFUL'), findsOneWidget);
      },
    );

    testWidgets('soft-deleted expense or settlement still locks currency', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await _seedSettingsFixture(db, withRows: false);
      await seedExpense(
        db,
        id: 'e-deleted',
        groupId: 'g-eur',
        description: 'Deleted dinner',
        amountMinor: 1000,
        payers: const <String, int>{'user-1': 1000},
        splits: const <String, int>{'user-1': 1000},
      );
      await db.expensesDao.softDeleteExpense(
        'e-deleted',
        serverVersion: 2,
        updatedAt: DateTime.utc(2026, 12, 19, 10),
      );
      await _pumpSettingsScreen(
        tester,
        db: db,
        catalog: catalog,
        reducedMotion: true,
      );
      expect(find.text('LOCKED · EXPENSES EXIST'), findsOneWidget);
      expect(find.byKey(const Key('settings-currency-change')), findsNothing);
    });

    testWidgets('soft-deleted settlement locks currency and blocks delete', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await _seedSettingsFixture(db, withRows: false);
      await seedSettlement(
        db,
        id: 's-deleted',
        groupId: 'g-eur',
        fromUserId: 'user-1',
        toUserId: 'bob',
        amountMinor: 500,
      );
      await db.settlementsDao.softDeleteSettlement(
        's-deleted',
        serverVersion: 2,
        updatedAt: DateTime.utc(2026, 12, 19, 10),
      );
      await _pumpSettingsScreen(
        tester,
        db: db,
        catalog: catalog,
        reducedMotion: true,
      );
      expect(find.text('LOCKED · EXPENSES EXIST'), findsOneWidget);
      expect(
        tester
            .widget<TeiloInteractive>(find.byKey(const Key('settings-delete')))
            .enabled,
        isFalse,
      );
      expect(
        find.text('ONLY AVAILABLE BEFORE THE FIRST EXPENSE OR PAYMENT.'),
        findsOneWidget,
      );
    });

    testWidgets(
      'editable currency opens picker sheet and queues the chosen update',
      (tester) async {
        final db = openGroupsTestDb();
        await _seedSettingsFixture(db, withRows: false);
        await _pumpSettingsScreen(
          tester,
          db: db,
          catalog: catalog,
          reducedMotion: true,
        );

        expect(find.text('Currency · EUR'), findsOneWidget);
        expect(find.text('CHANGE'), findsNWidgets(2));
        expect(
          find.byKey(const Key('settings-currency-change')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('settings-currency-lock')), findsNothing);

        await tester.ensureVisible(
          find.byKey(const Key('settings-currency-change')),
        );
        await tester.tap(find.byKey(const Key('settings-currency-change')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('settings-currency-sheet')),
          findsOneWidget,
        );
        expect(find.text('Change currency'), findsOneWidget);
        expect(find.byKey(const Key('currency-option-GBP')), findsOneWidget);

        await tester.tap(find.byKey(const Key('currency-option-GBP')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('settings-currency-sheet')), findsNothing);
        expect(find.text('Currency · GBP'), findsOneWidget);
        final group = await db.groupsDao.getGroup('g-eur');
        expect(group!.currency, 'GBP');
        final outbox = await db.outboxDao.getAll();
        expect(outbox, hasLength(1));
        expect(outbox.single.entityType, 'group');
        expect(outbox.single.op, 'update');
        final payload =
            jsonDecode(outbox.single.payload!) as Map<String, dynamic>;
        expect(payload['currency'], 'GBP');
        expect(payload['base_version'], 1);
      },
    );

    testWidgets(
      'name, icon and colour update live preview and coalesce into one '
      'outbox row',
      (tester) async {
        final db = openGroupsTestDb();
        await _seedSettingsFixture(
          db,
          groupId: 'g-empty',
          name: 'Porto Spring',
          currency: 'USD',
          icon: '',
          color: 1,
          withRows: false,
          includeBob: false,
          includeMeera: false,
        );
        await _pumpSettingsScreen(
          tester,
          db: db,
          catalog: catalog,
          groupId: 'g-empty',
          reducedMotion: true,
        );

        await tester.enterText(_nameField(), 'New Porto');
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<GroupSettingsPreviewTile>(
                find.byKey(const Key('settings-preview')),
              )
              .code,
          'NP',
        );
        expect(find.text('NEW PORTO · USD'), findsOneWidget);
        var group = await db.groupsDao.getGroup('g-empty');
        expect(group!.name, 'New Porto');

        await tester.ensureVisible(find.byKey(const Key('icon-option-plane')));
        await tester.tap(find.byKey(const Key('icon-option-plane')));
        await tester.pumpAndSettle();
        var preview = tester.widget<GroupSettingsPreviewTile>(
          find.byKey(const Key('settings-preview')),
        );
        expect(preview.icon, isNotNull);
        group = await db.groupsDao.getGroup('g-empty');
        expect(group!.icon, 'plane');

        await tester.ensureVisible(find.byKey(const Key('colour-option-3')));
        await tester.tap(find.byKey(const Key('colour-option-3')));
        await tester.pumpAndSettle();
        preview = tester.widget<GroupSettingsPreviewTile>(
          find.byKey(const Key('settings-preview')),
        );
        expect(preview.tone, TeiloTone.rose);
        group = await db.groupsDao.getGroup('g-empty');
        expect(group!.color, 3);

        final outbox = await db.outboxDao.getAll();
        expect(outbox, hasLength(1));
        final payload =
            jsonDecode(outbox.single.payload!) as Map<String, dynamic>;
        expect(payload['name'], 'New Porto');
        expect(payload['icon'], 'plane');
        expect(payload['color'], 3);
        expect(payload['currency'], 'USD');
        expect(payload['simplify_debts'], isTrue);
        expect(payload['base_version'], 1);
      },
    );

    testWidgets('name validation rejects empty and overlong names', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await _seedSettingsFixture(
        db,
        groupId: 'g-empty',
        name: 'Porto Spring',
        withRows: false,
        includeBob: false,
        includeMeera: false,
      );
      await _pumpSettingsScreen(
        tester,
        db: db,
        catalog: catalog,
        groupId: 'g-empty',
        reducedMotion: true,
      );

      await tester.enterText(_nameField(), '');
      await tester.pump();
      expect(find.text('Enter a group name.'), findsOneWidget);
      expect(find.text('NG'), findsWidgets);
      expect(await db.outboxDao.getAll(), isEmpty);

      await tester.enterText(_nameField(), 'a' * 81);
      await tester.pump();
      expect(find.text('Use 80 characters or fewer.'), findsOneWidget);
      expect(await db.outboxDao.getAll(), isEmpty);
      expect((await db.groupsDao.getGroup('g-empty'))!.name, 'Porto Spring');
    });

    testWidgets(
      'simplify, mute and active invite count persist through repositories',
      (tester) async {
        final db = openGroupsTestDb();
        await _seedSettingsFixture(db, withRows: false);
        final now = testGroupsClock().now().toUtc();
        await db.localInvitesDao.upsert(
          LocalInvitesCompanion.insert(
            id: 'inv-1',
            groupId: 'g-eur',
            url: const Value('https://teilo.app/join/active-1'),
            expiresAt: now.add(const Duration(days: 7)),
            maxUses: 10,
            uses: 0,
            createdAt: now,
          ),
        );
        await _pumpSettingsScreen(
          tester,
          db: db,
          catalog: catalog,
          reducedMotion: true,
        );
        expect(find.text('3 MEMBERS · 1 ACTIVE LINK'), findsOneWidget);

        await tester.ensureVisible(find.byKey(const Key('settings-simplify')));
        await tester.tap(find.byKey(const Key('settings-simplify')));
        await tester.pumpAndSettle();
        expect((await db.groupsDao.getGroup('g-eur'))!.simplifyDebts, isFalse);
        final groupOutbox = await db.outboxDao.getAll();
        expect(groupOutbox, hasLength(1));
        final payload =
            jsonDecode(groupOutbox.single.payload!) as Map<String, dynamic>;
        expect(payload['simplify_debts'], isFalse);
        expect(payload['currency'], 'EUR');
        expect(payload['base_version'], 1);

        await tester.ensureVisible(find.byKey(const Key('settings-mute')));
        await tester.tap(find.byKey(const Key('settings-mute')));
        await tester.pumpAndSettle();
        final membership = await db.groupMembersDao.getMember(
          'g-eur',
          'user-1',
        );
        expect(membership!.muted, isTrue);
        final outbox = await db.outboxDao.getAll();
        expect(outbox, hasLength(2));
        final muteRow = outbox.firstWhere(
          (row) => row.scopeKey == 'group_member_mute:g-eur:user-1',
        );
        expect(jsonDecode(muteRow.payload!), <String, dynamic>{'muted': true});
      },
    );

    testWidgets('only member sees leave disabled hint and delete enabled', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await _seedSettingsFixture(
        db,
        groupId: 'g-empty',
        name: 'Porto Spring',
        withRows: false,
        includeBob: false,
        includeMeera: false,
      );
      await _pumpSettingsScreen(
        tester,
        db: db,
        catalog: catalog,
        groupId: 'g-empty',
        reducedMotion: true,
      );
      expect(
        tester
            .widget<TeiloInteractive>(find.byKey(const Key('settings-leave')))
            .enabled,
        isFalse,
      );
      expect(
        find.text('DELETE THE GROUP INSTEAD — YOU ARE THE ONLY MEMBER.'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<TeiloInteractive>(find.byKey(const Key('settings-delete')))
            .enabled,
        isTrue,
      );
      expect(find.text('PERMANENTLY DELETES THE GROUP.'), findsOneWidget);
    });

    testWidgets(
      'zero-balance multi-member group enables leave with confirm and routes '
      'home',
      (tester) async {
        final db = openGroupsTestDb();
        await _seedSettingsFixture(
          db,
          groupId: 'g-empty',
          name: 'Porto Spring',
          withRows: false,
        );
        final harness = await pumpTeiloRouter(
          tester,
          authState: const AuthState.signedIn('user-1'),
          bootState: const BootState.readyAuthenticated(testAuthUser),
          database: db,
          reducedMotion: true,
        );
        harness.router.go('/groups/g-empty/settings');
        await tester.pumpAndSettle();

        expect(
          tester
              .widget<TeiloInteractive>(find.byKey(const Key('settings-leave')))
              .enabled,
          isTrue,
        );
        expect(
          find.text('HISTORY STAYS READABLE UNDER LEFT GROUPS.'),
          findsOneWidget,
        );
        await tester.ensureVisible(find.byKey(const Key('settings-leave')));
        await tester.tap(find.byKey(const Key('settings-leave')));
        await tester.pumpAndSettle();
        expect(find.text('Leave Porto Spring?'), findsOneWidget);
        expect(find.byKey(const Key('confirm-cta')), findsOneWidget);
        await tester.tap(find.byKey(const Key('confirm-cancel')));
        await tester.pumpAndSettle();
        expect(
          (await db.groupMembersDao.getMember('g-empty', 'user-1'))!.leftAt,
          isNull,
        );

        await tester.tap(find.byKey(const Key('settings-leave')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('confirm-cta')));
        await tester.pumpAndSettle();
        expect(harness.path, '/groups');
        expect(
          harness.container.read(noticeControllerProvider).current,
          const GroupLeftNotice(groupId: 'g-empty', groupName: 'Porto Spring'),
        );
        final membership = await db.groupMembersDao.getMember(
          'g-empty',
          'user-1',
        );
        expect(membership!.leftAt, isNotNull);
        final outbox = await db.outboxDao.getAll();
        expect(outbox.single.op, 'delete');
        expect(outbox.single.entityId, 'user-1');
      },
    );

    testWidgets('owner delete confirm removes an empty group and routes home', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await _seedSettingsFixture(
        db,
        groupId: 'g-empty',
        name: 'Porto Spring',
        withRows: false,
        includeBob: false,
        includeMeera: false,
      );
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedIn('user-1'),
        bootState: const BootState.readyAuthenticated(testAuthUser),
        database: db,
        reducedMotion: true,
      );
      harness.router.go('/groups/g-empty/settings');
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('settings-delete')));
      await tester.tap(find.byKey(const Key('settings-delete')));
      await tester.pumpAndSettle();
      expect(find.text('Delete Porto Spring?'), findsOneWidget);
      await tester.tap(find.byKey(const Key('confirm-cta')));
      await tester.pumpAndSettle();
      expect(harness.path, '/groups');
      expect(
        harness.container.read(noticeControllerProvider).current,
        const GroupDeletedNotice(groupId: 'g-empty', groupName: 'Porto Spring'),
      );
      expect(await db.groupsDao.getGroup('g-empty'), isNull);
      final outbox = await db.outboxDao.getAll();
      expect(outbox.single.entityType, 'group');
      expect(outbox.single.entityId, 'g-empty');
      expect(outbox.single.op, 'delete');
    });

    testWidgets(
      'non-owner sees owner tag and disabled delete with owner hint',
      (tester) async {
        final db = openGroupsTestDb();
        await _seedSettingsFixture(
          db,
          ownerIsCurrentUser: false,
          withRows: false,
        );
        await _pumpSettingsScreen(
          tester,
          db: db,
          catalog: catalog,
          reducedMotion: true,
        );
        expect(find.text('BOB IS THE OWNER'), findsOneWidget);
        final delete = tester.widget<TeiloInteractive>(
          find.byKey(const Key('settings-delete')),
        );
        expect(delete.enabled, isFalse);
        expect(find.text('BOB IS THE OWNER.'), findsOneWidget);
        // Any active member can still edit settings.
        await tester.ensureVisible(find.byKey(const Key('settings-simplify')));
        await tester.tap(find.byKey(const Key('settings-simplify')));
        await tester.pumpAndSettle();
        expect((await db.groupsDao.getGroup('g-eur'))!.simplifyDebts, isFalse);
      },
    );

    testWidgets('left group settings are inaccessible read-only', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedLeftGroupFixture(db);
      await _pumpSettingsScreen(
        tester,
        db: db,
        catalog: catalog,
        groupId: 'g-left',
        reducedMotion: true,
      );
      expect(find.byKey(const Key('settings-unavailable')), findsOneWidget);
      expect(find.text('READ-ONLY'), findsOneWidget);
      expect(find.byKey(const Key('settings-name-field')), findsNothing);
      expect(find.byKey(const Key('settings-simplify')), findsNothing);
      expect(find.byKey(const Key('settings-leave')), findsNothing);
      expect(find.byKey(const Key('settings-delete')), findsNothing);
    });

    testWidgets('error-code failures surface mapped notices and roll back', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await _seedSettingsFixture(
        db,
        groupId: 'g-empty',
        name: 'Porto Spring',
        withRows: false,
      );
      final clock = testGroupsClock();
      final failing = _FakeGroupsRepository(
        appDb: db,
        teiloClock: clock,
        updateError: const ValidationFailure(
          problem: Problem(
            type: 'about:blank',
            title: 'Currency locked',
            status: 422,
            code: 'group_currency_locked',
          ),
        ),
        leaveError: const ConflictFailure(
          problem: Problem(
            type: 'about:blank',
            title: 'Balance not zero',
            status: 409,
            code: 'balance_not_zero',
          ),
        ),
        deleteError: const ConflictFailure(
          problem: Problem(
            type: 'about:blank',
            title: 'Group not empty',
            status: 409,
            code: 'group_not_empty',
          ),
        ),
      );
      await _pumpSettingsScreen(
        tester,
        db: db,
        catalog: catalog,
        groupId: 'g-empty',
        reducedMotion: true,
        groupsRepository: failing,
      );

      await tester.ensureVisible(
        find.byKey(const Key('settings-currency-change')),
      );
      await tester.tap(find.byKey(const Key('settings-currency-change')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('currency-option-GBP')));
      await tester.pumpAndSettle();
      expect(
        find.text("Currency can't change because expenses or payments exist."),
        findsOneWidget,
      );
      expect(find.text('Currency · EUR'), findsOneWidget);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('settings-leave')));
      await tester.tap(find.byKey(const Key('settings-leave')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm-cta')));
      await tester.pumpAndSettle();
      expect(
        find.text('Settle this balance in this group first.'),
        findsOneWidget,
      );
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('settings-delete')));
      await tester.tap(find.byKey(const Key('settings-delete')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm-cta')));
      await tester.pumpAndSettle();
      expect(
        find.text(
          "This group still has expenses or payments. It can't be deleted.",
        ),
        findsOneWidget,
      );
      expect(await db.groupsDao.getGroup('g-empty'), isNotNull);
    });

    testWidgets('200% text scale renders without overflow', (tester) async {
      final db = openGroupsTestDb();
      await _seedSettingsFixture(db);
      await _pumpSettingsScreen(
        tester,
        db: db,
        catalog: catalog,
        reducedMotion: true,
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('settings-name-field')), findsOneWidget);
    });

    testWidgets('semantic labels include row hints and member/link meta', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await _seedSettingsFixture(db);
      await _pumpSettingsScreen(
        tester,
        db: db,
        catalog: catalog,
        reducedMotion: true,
      );
      expect(
        find.bySemanticsLabel(
          'Leave group, Settle your balance in this group first.',
        ),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(
          'Delete group, Only available before the first expense or payment.',
        ),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(
          'Simplify debts, Fewest payments when settling up',
        ),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(
          'Mute notifications, Silence push for this group only',
        ),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Members & invites, 3 members · 0 active links'),
        findsOneWidget,
      );
    });

    testWidgets('preview tile colour transition uses 300 ms token', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await _seedSettingsFixture(db);
      await _pumpSettingsScreen(tester, db: db, catalog: catalog);
      final preview = find.byKey(const Key('settings-preview'));
      final animated = tester.widget<AnimatedContainer>(
        find.descendant(of: preview, matching: find.byType(AnimatedContainer)),
      );
      expect(animated.duration, TeiloMotion.emphasized);
      expect(animated.duration, const Duration(milliseconds: 300));

      Color currentColor() {
        final decorated = tester.widget<DecoratedBox>(
          find
              .descendant(of: preview, matching: find.byType(DecoratedBox))
              .first,
        );
        return (decorated.decoration as BoxDecoration).color!;
      }

      expect(currentColor(), TeiloColors.signal);
      await tester.ensureVisible(find.byKey(const Key('colour-option-3')));
      await tester.tap(find.byKey(const Key('colour-option-3')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      expect(currentColor(), isNot(TeiloColors.signal));
      expect(currentColor(), isNot(TeiloColors.rose));
      await tester.pumpAndSettle();
      expect(currentColor(), TeiloColors.rose);
    });

    testWidgets(
      'preview tile colour transition collapses with reduced motion',
      (tester) async {
        final db = openGroupsTestDb();
        await _seedSettingsFixture(db);
        await _pumpSettingsScreen(
          tester,
          db: db,
          catalog: catalog,
          reducedMotion: true,
        );
        final reducedAnimated = tester.widget<AnimatedContainer>(
          find.descendant(
            of: find.byKey(const Key('settings-preview')),
            matching: find.byType(AnimatedContainer),
          ),
        );
        expect(reducedAnimated.duration, Duration.zero);
      },
    );

    testWidgets(
      'unknown group loads via snapshot refresh, shows error card and retries',
      (tester) async {
        final db = openGroupsTestDb();
        final completer = Completer<void>();
        final refresher = TestSnapshotRefresher((groupId) => completer.future);
        await _pumpSettingsScreen(
          tester,
          db: db,
          catalog: catalog,
          groupId: 'g-unknown',
          snapshotRefresher: refresher,
          reducedMotion: true,
          settle: false,
        );
        for (var attempt = 0; attempt < 100; attempt++) {
          await tester.pump(const Duration(milliseconds: 10));
          if (refresher.calls.isNotEmpty) {
            break;
          }
        }
        expect(refresher.calls, <String>['g-unknown']);
        expect(find.byKey(const Key('group-settings-loading')), findsOneWidget);

        completer.completeError(const NetworkFailure());
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('group-settings-error')), findsOneWidget);
        expect(find.text('GROUP UNAVAILABLE'), findsOneWidget);
        expect(find.byKey(const Key('group-settings-retry')), findsOneWidget);

        refresher.handler = (id) async {
          await seedProfile(db, id: 'user-1', displayName: 'Alice');
          await seedGroup(db, id: id, name: 'Recovered');
          await seedMember(db, groupId: id, userId: 'user-1', role: 'owner');
        };
        await tester.tap(find.byKey(const Key('group-settings-retry')));
        await tester.pumpAndSettle();
        expect(refresher.calls, <String>['g-unknown', 'g-unknown']);
        expect(find.byKey(const Key('settings-name-field')), findsOneWidget);
        expect(find.text('RECOVERED · EUR'), findsOneWidget);
      },
    );

    testWidgets('group soft-deleted while open shows unavailable gate', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await _seedSettingsFixture(db);
      final refresher = TestSnapshotRefresher();
      await _pumpSettingsScreen(
        tester,
        db: db,
        catalog: catalog,
        snapshotRefresher: refresher,
        reducedMotion: true,
      );
      expect(find.byKey(const Key('settings-name-field')), findsOneWidget);

      await db.groupsDao.softDeleteGroup(
        'g-eur',
        serverVersion: 2,
        updatedAt: DateTime.utc(2026, 12, 19, 10),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('group-settings-error')), findsOneWidget);
      expect(find.byKey(const Key('settings-name-field')), findsNothing);
      expect(refresher.calls, <String>['g-eur']);
    });

    testWidgets('settings refreshes authoritative invite count on open', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await _seedSettingsFixture(db, withRows: false);
      final now = testGroupsClock().now().toUtc();
      final api = FakeApi()
        ..enqueueResult(
          'listInvites',
          InviteListResponse(
            invites: <InviteListItem>[
              InviteListItem(
                id: 'inv-remote',
                expiresAt: now.add(const Duration(days: 7)),
                maxUses: 10,
                uses: 0,
                createdAt: now.subtract(const Duration(days: 1)),
              ),
            ],
          ),
        );
      await _pumpSettingsScreen(
        tester,
        db: db,
        catalog: catalog,
        apiClient: api,
        reducedMotion: true,
      );
      expect(find.text('3 MEMBERS · 1 ACTIVE LINK'), findsOneWidget);
      final remoteRow = await db.localInvitesDao.getById('inv-remote');
      expect(remoteRow, isNotNull);
      expect(remoteRow!.url, isNull);
    });

    testWidgets('settings keeps cached invite count when refresh is offline', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await _seedSettingsFixture(db, withRows: false);
      final now = testGroupsClock().now().toUtc();
      await db.localInvitesDao.upsert(
        LocalInvitesCompanion.insert(
          id: 'inv-cached',
          groupId: 'g-eur',
          url: const Value('https://teilo.app/join/cached'),
          expiresAt: now.add(const Duration(days: 7)),
          maxUses: 10,
          uses: 0,
          createdAt: now,
        ),
      );
      final offlineApi = FakeApi()
        ..enqueueError('listInvites', const NetworkFailure());
      await _pumpSettingsScreen(
        tester,
        db: db,
        catalog: catalog,
        apiClient: offlineApi,
        reducedMotion: true,
      );
      expect(find.text('3 MEMBERS · 1 ACTIVE LINK'), findsOneWidget);
    });
  });

  group('Group settings goldens', () {
    Profile profile(String id, String name, int color) => Profile(
      id: id,
      email: '',
      displayName: name,
      avatarColor: color,
      locale: 'en',
      notificationPrefs: '{}',
      serverVersion: 1,
      updatedAt: DateTime.utc(2026, 12, 19, 8),
      deleted: false,
    );

    GroupMember member(
      String groupId,
      String userId, {
      String role = 'member',
    }) => GroupMember(
      groupId: groupId,
      userId: userId,
      role: role,
      muted: false,
      joinedAt: DateTime.utc(2026, 12),
      serverVersion: 1,
      updatedAt: DateTime.utc(2026, 12, 19, 8),
    );

    GroupSettingsData dataFor({
      required String groupId,
      required String name,
      required String ownerId,
      required String currentUserId,
      String currency = 'EUR',
      String icon = 'plane',
      int color = 0,
      bool hasRows = true,
      bool includeMeera = true,
    }) {
      final members = <GroupMember>[
        member(
          groupId,
          currentUserId,
          role: currentUserId == ownerId ? 'owner' : 'member',
        ),
        if (ownerId != currentUserId) member(groupId, ownerId, role: 'owner'),
        if (includeMeera && currentUserId != 'meera' && ownerId != 'meera')
          member(groupId, 'meera'),
      ];
      final activeMembers = members;
      final profiles = <String, Profile>{
        'user-1': profile('user-1', 'Alice', 0),
        'bob': profile('bob', 'Bob', 1),
        'meera': profile('meera', 'Meera', 2),
      };
      final ledger = GroupLedger(
        members: activeMembers.map((entry) => entry.userId).toList(),
        expenses: hasRows
            ? const <ExpenseLedgerRow>[
                ExpenseLedgerRow(
                  payers: <String, int>{'user-1': 4500},
                  splits: <String, int>{
                    'user-1': 1500,
                    'bob': 1500,
                    'meera': 1500,
                  },
                ),
              ]
            : const <ExpenseLedgerRow>[],
        currentUserId: currentUserId,
      );
      return GroupSettingsData(
        group: Group(
          id: groupId,
          name: name,
          currency: currency,
          icon: icon,
          color: color,
          simplifyDebts: true,
          createdBy: ownerId,
          serverVersion: 1,
          updatedAt: DateTime.utc(2026, 12, 19, 8),
          deleted: false,
        ),
        currency: catalog.lookup(currency)!,
        currentUserId: currentUserId,
        members: activeMembers,
        profiles: profiles,
        ownMembership: activeMembers.firstWhere(
          (entry) => entry.userId == currentUserId,
        ),
        ownerUserId: ownerId,
        ledger: ledger,
        hasRowsIncludingDeleted: hasRows,
        paidMinorByMember: <String, int>{
          for (final entry in activeMembers) entry.userId: 0,
        },
        memberIdsWithHistory: hasRows
            ? <String>{'user-1', 'bob', 'meera'}
            : <String>{},
        activeInvites: const <InviteLink>[],
      );
    }

    Widget host(GroupSettingsData data) {
      final db = openTestDatabase();
      addTearDown(db.close);
      return ProviderScope(
        overrides: <Override>[
          appDatabaseProvider.overrideWithValue(db),
          groupSettingsProvider(data.group.id)
              .overrideWithValue(AsyncValue<GroupSettingsData?>.data(data)),
          syncControllerProvider.overrideWith(
            () => TestSyncController(const SyncState()),
          ),
          groupsClockProvider.overrideWithValue(testGroupsClock()),
          syncApiClientProvider.overrideWithValue(FakeApi()),
        ],
        child: GroupSettingsScreen(groupId: data.group.id),
      );
    }

    goldenTest(
      'group_settings_locked',
      (context) => host(
        dataFor(
          groupId: 'g-eur',
          name: 'Lisbon Weekend',
          ownerId: 'user-1',
          currentUserId: 'user-1',
        ),
      ),
      platforms: const <TargetPlatform>[
        TargetPlatform.iOS,
        TargetPlatform.android,
      ],
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) async {
        await tester.pumpAndSettle();
      },
    );

    goldenTest(
      'group_settings_editable',
      (context) => host(
        dataFor(
          groupId: 'g-empty',
          name: 'Porto Spring',
          ownerId: 'user-1',
          currentUserId: 'user-1',
          icon: '',
          color: 1,
          hasRows: false,
        ),
      ),
      platforms: const <TargetPlatform>[
        TargetPlatform.iOS,
        TargetPlatform.android,
      ],
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) async {
        await tester.pumpAndSettle();
      },
    );

    goldenTest(
      'group_settings_disabled',
      (context) => host(
        dataFor(
          groupId: 'g-eur',
          name: 'Lisbon Weekend',
          ownerId: 'bob',
          currentUserId: 'user-1',
        ),
      ),
      platforms: const <TargetPlatform>[
        TargetPlatform.iOS,
        TargetPlatform.android,
      ],
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) async {
        await tester.pumpAndSettle();
      },
    );
  });
}
