import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/api/api.dart'
    show ApiClient, ConflictFailure, NetworkFailure, Problem;
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/database/providers.dart';
import 'package:teilo/core/ledger/balance_calculator.dart';
import 'package:teilo/core/ledger/group_ledger.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/sync/mutation_writer.dart';
import 'package:teilo/core/sync/sync_controller.dart';
import 'package:teilo/core/sync/sync_state.dart';
import 'package:teilo/core/time/clock.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/common/presentation/confirm_sheet.dart';
import 'package:teilo/features/groups/data/groups_repository.dart';
import 'package:teilo/features/groups/data/invites_repository.dart';
import 'package:teilo/features/groups/presentation/add_member_sheet.dart';
import 'package:teilo/features/groups/presentation/group_settings_screen.dart';
import 'package:teilo/features/groups/presentation/members_screen.dart';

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
    this.addError,
    this.removeError,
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

  final Object? addError;
  final Object? removeError;

  @override
  Future<void> addMember(String groupId, String memberId) {
    final error = addError;
    if (error != null) {
      Error.throwWithStackTrace(error, StackTrace.current);
    }
    return super.addMember(groupId, memberId);
  }

  @override
  Future<void> removeMember(String groupId, String memberId) {
    final error = removeError;
    if (error != null) {
      Error.throwWithStackTrace(error, StackTrace.current);
    }
    return super.removeMember(groupId, memberId);
  }
}

Future<ProviderContainer> _pumpMembersScreen(
  WidgetTester tester, {
  required AppDatabase db,
  required CurrencyCatalog catalog,
  String groupId = 'g-empty',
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
        child: MembersScreen(groupId: groupId),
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

Future<void> _seedMembersGroup(
  AppDatabase db, {
  String groupId = 'g-empty',
  String name = 'Porto Spring',
  String currency = 'EUR',
  bool ownerIsCurrentUser = true,
  bool includeBob = true,
  bool includeMeera = false,
  bool withExpense = false,
}) async {
  await seedProfile(db, id: 'user-1', displayName: 'Alice');
  await seedProfile(db, id: 'bob', displayName: 'Bob');
  await seedProfile(db, id: 'meera', displayName: 'Meera');
  await seedGroup(
    db,
    id: groupId,
    name: name,
    currency: currency,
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
  if (withExpense) {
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
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CurrencyCatalog catalog;
  setUpAll(() async {
    catalog = await CurrencyCatalog.fromAsset();
  });

  group('members data', () {
    test(
      'computes paid totals across multi-payer expenses and history',
      () async {
        final db = openGroupsTestDb();
        await _seedMembersGroup(db, includeMeera: true);
        await seedExpense(
          db,
          id: 'e-multi',
          groupId: 'g-empty',
          description: 'Groceries',
          amountMinor: 3000,
          payers: const <String, int>{'bob': 2000, 'meera': 1000},
          splits: const <String, int>{
            'user-1': 1000,
            'bob': 1000,
            'meera': 1000,
          },
        );
        final container = createGroupDetailContainer(
          db: db,
          catalog: catalog,
          clock: testGroupsClock(),
        );
        addTearDown(container.dispose);
        final sub = container.listen(
          groupSettingsProvider('g-empty'),
          (_, _) {},
        );
        addTearDown(sub.close);
        final data = await container.read(
          groupSettingsProvider('g-empty').future,
        );
        expect(data, isNotNull);
        expect(data!.paidMinorByMember, <String, int>{
          'user-1': 0,
          'bob': 2000,
          'meera': 1000,
        });
        expect(data.memberIdsWithHistory, <String>{'user-1', 'bob', 'meera'});
        expect(data.ownerUserId, 'user-1');
        expect(data.isOwner, isTrue);
      },
    );

    test('candidate provider filters to shared active groups only', () async {
      final db = openGroupsTestDb();
      await seedProfile(db, id: 'user-1', displayName: 'Alice');
      await seedProfile(db, id: 'bob', displayName: 'Bob');
      await seedProfile(db, id: 'meera', displayName: 'Meera');
      await seedProfile(db, id: 'priya', displayName: 'Priya');
      await seedProfile(db, id: 'kenji', displayName: 'Kenji');
      await seedProfile(db, id: 'sam', displayName: 'Sam');
      await seedProfile(db, id: 'nina', displayName: 'Nina');

      await seedGroup(db, id: 'g-target', name: 'Lisbon Weekend');
      await seedMember(
        db,
        groupId: 'g-target',
        userId: 'user-1',
        role: 'owner',
      );
      await seedMember(db, groupId: 'g-target', userId: 'meera');

      await seedGroup(db, id: 'g-flat', name: 'Flat 12B');
      await seedMember(db, groupId: 'g-flat', userId: 'user-1', role: 'owner');
      await seedMember(db, groupId: 'g-flat', userId: 'bob');
      await seedMember(db, groupId: 'g-flat', userId: 'meera');
      await seedMember(db, groupId: 'g-flat', userId: 'priya');

      await seedGroup(db, id: 'g-goa', name: 'Goa · Nov 2026');
      await seedMember(db, groupId: 'g-goa', userId: 'user-1', role: 'owner');
      await seedMember(db, groupId: 'g-goa', userId: 'bob');
      await seedMember(db, groupId: 'g-goa', userId: 'kenji');

      await seedGroup(db, id: 'g-left', name: 'Barcelona 2025');
      await seedMember(
        db,
        groupId: 'g-left',
        userId: 'user-1',
        leftAt: DateTime.utc(2026, 11, 30),
      );
      await seedMember(db, groupId: 'g-left', userId: 'sam');

      await seedGroup(db, id: 'g-deleted', name: 'Old Trip', deleted: true);
      await seedMember(
        db,
        groupId: 'g-deleted',
        userId: 'user-1',
        role: 'owner',
      );
      await seedMember(db, groupId: 'g-deleted', userId: 'nina');

      final container = createGroupDetailContainer(
        db: db,
        catalog: catalog,
        clock: testGroupsClock(),
      );
      addTearDown(container.dispose);
      final sub = container.listen(
        addMemberCandidatesProvider('g-target'),
        (_, _) {},
      );
      addTearDown(sub.close);
      final data = await container.read(
        addMemberCandidatesProvider('g-target').future,
      );
      expect(
        data.candidates.map((candidate) => candidate.userId).toList(),
        <String>['bob', 'kenji', 'priya'],
      );
      final bob = data.candidates.first;
      expect(bob.profile?.displayName, 'Bob');
      expect(bob.sharedGroupNames, <String>['Flat 12B', 'Goa · Nov 2026']);
      expect(data.candidates[1].sharedGroupNames, <String>['Goa · Nov 2026']);
      expect(data.candidates[2].sharedGroupNames, <String>['Flat 12B']);
    });
  });

  group('MembersScreen', () {
    testWidgets(
      'renders roles, paid meta, owner line, remove key and empty invites',
      (tester) async {
        final db = openGroupsTestDb();
        await _seedMembersGroup(db);
        await _pumpMembersScreen(
          tester,
          db: db,
          catalog: catalog,
          reducedMotion: true,
        );

        expect(find.byKey(const Key('members-screen')), findsOneWidget);
        expect(find.text('PORTO SPRING'), findsOneWidget);
        expect(find.text('Members & invites'), findsOneWidget);
        expect(find.text('YOU ARE THE OWNER'), findsOneWidget);
        expect(find.byKey(const Key('members-add')), findsOneWidget);
        expect(find.text('MEMBERS'), findsOneWidget);
        expect(find.text('2 MEMBERS · ROLES'), findsOneWidget);
        expect(find.text('Alice'), findsOneWidget);
        expect(find.text('Bob'), findsOneWidget);
        expect(find.text('YOU'), findsOneWidget);
        expect(find.text('PAID €0.00'), findsNWidgets(2));
        expect(find.text('OWNER'), findsOneWidget);
        expect(find.text('MEMBER'), findsOneWidget);
        expect(find.byKey(const Key('member-remove-bob')), findsOneWidget);
        expect(find.byKey(const Key('member-remove-user-1')), findsNothing);
        expect(find.bySemanticsLabel('Remove Bob'), findsOneWidget);
        expect(
          find.bySemanticsLabel('Alice, paid €0.00 in EUR'),
          findsOneWidget,
        );
        expect(
          find.text(
            'Any active member can edit any expense. Only the owner can remove '
            'a zero-balance member; a member may leave only when their '
            'pairwise balance with everyone is zero.',
          ),
          findsOneWidget,
        );
        expect(find.text('INVITE LINKS'), findsOneWidget);
        expect(find.text('REVOCABLE'), findsOneWidget);
        expect(find.text('NO ACTIVE INVITE LINKS'), findsOneWidget);
        expect(
          find.text(
            'Create a link and share it. Anyone signed in who opens it can '
            'join this group until it expires or is revoked.',
          ),
          findsOneWidget,
        );
        expect(find.byKey(const Key('members-create-invite')), findsOneWidget);
        expect(
          find.text(
            'Invite links are multi-use (up to 10) and expire after 7 days by '
            'default. Tokens are stored only as a hash on the server.',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets('non-owner sees no remove keys and still has Add and invites', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await _seedMembersGroup(
        db,
        ownerIsCurrentUser: false,
        includeMeera: true,
      );
      await _pumpMembersScreen(
        tester,
        db: db,
        catalog: catalog,
        reducedMotion: true,
      );
      expect(find.text('BOB IS THE OWNER'), findsOneWidget);
      expect(find.byKey(const Key('members-add')), findsOneWidget);
      expect(find.byKey(const Key('members-create-invite')), findsOneWidget);
      expect(find.byKey(const Key('member-remove-bob')), findsNothing);
      expect(find.byKey(const Key('member-remove-meera')), findsNothing);
      expect(find.byKey(const Key('member-remove-user-1')), findsNothing);
      expect(find.text('OWNER'), findsOneWidget);
      expect(find.text('MEMBER'), findsNWidgets(2));
    });

    testWidgets('history blocks removal even when pairwise balance is zero', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await _seedMembersGroup(db);
      await seedExpense(
        db,
        id: 'e-cover',
        groupId: 'g-empty',
        description: 'Covered dinner',
        amountMinor: 1000,
        payers: const <String, int>{'bob': 1000},
        splits: const <String, int>{'user-1': 1000},
        createdBy: 'bob',
      );
      await seedSettlement(
        db,
        id: 's-repay',
        groupId: 'g-empty',
        fromUserId: 'user-1',
        toUserId: 'bob',
        amountMinor: 1000,
      );
      await _pumpMembersScreen(
        tester,
        db: db,
        catalog: catalog,
        reducedMotion: true,
      );
      expect(find.byKey(const Key('member-remove-bob')), findsNothing);
      expect(find.text('Alice'), findsOneWidget);
      expect(find.text('Bob'), findsOneWidget);
    });

    testWidgets(
      'Add opens known-person sheet, filters shared active groups and adds '
      'member with notice',
      (tester) async {
        final db = openGroupsTestDb();
        await _seedMembersGroup(
          db,
          groupId: 'g-target',
          name: 'Lisbon Weekend',
          includeBob: false,
          includeMeera: true,
        );
        await seedProfile(db, id: 'priya', displayName: 'Priya');
        await seedGroup(db, id: 'g-flat', name: 'Flat 12B');
        await seedMember(
          db,
          groupId: 'g-flat',
          userId: 'user-1',
          role: 'owner',
        );
        await seedMember(db, groupId: 'g-flat', userId: 'bob');
        await seedMember(db, groupId: 'g-flat', userId: 'meera');
        await seedGroup(db, id: 'g-left', name: 'Barcelona 2025');
        await seedMember(
          db,
          groupId: 'g-left',
          userId: 'user-1',
          leftAt: DateTime.utc(2026, 11, 30),
        );
        await seedMember(db, groupId: 'g-left', userId: 'priya');

        await _pumpMembersScreen(
          tester,
          db: db,
          catalog: catalog,
          groupId: 'g-target',
          reducedMotion: true,
        );
        await tester.tap(find.byKey(const Key('members-add')));
        await tester.pumpAndSettle();
        expect(find.byType(AddKnownMemberSheet), findsOneWidget);
        expect(find.text('Add to Lisbon Weekend'), findsOneWidget);
        expect(
          find.text(
            'Pick someone you already share a group with. No directory search, '
            'no email lookup.',
          ),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('add-member-candidate-bob')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('add-member-candidate-meera')),
          findsNothing,
        );
        expect(
          find.byKey(const Key('add-member-candidate-priya')),
          findsNothing,
        );
        expect(find.text('FLAT 12B'), findsOneWidget);
        expect(
          find.text(
            'Adding a known person makes them an active member immediately. '
            'They can see the group and its history.',
          ),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const Key('add-member-candidate-bob')));
        await tester.pumpAndSettle();
        expect(find.byType(AddKnownMemberSheet), findsNothing);
        final membership = await db.groupMembersDao.getMember(
          'g-target',
          'bob',
        );
        expect(membership, isNotNull);
        expect(membership!.leftAt, isNull);
        final outbox = await db.outboxDao.getAll();
        expect(outbox, hasLength(1));
        expect(outbox.single.entityType, 'group_member');
        expect(outbox.single.entityId, 'bob');
        expect(outbox.single.op, 'create');
        expect(jsonDecode(outbox.single.payload!), <String, dynamic>{
          'user_id': 'bob',
        });
        expect(find.text('Bob added to the group.'), findsOneWidget);
        expect(find.byKey(const Key('members-notice')), findsOneWidget);
        expect(find.byKey(const Key('member-row-bob')), findsOneWidget);
      },
    );

    testWidgets('Add sheet shows empty state when no candidates remain', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await _seedMembersGroup(db);
      await _pumpMembersScreen(
        tester,
        db: db,
        catalog: catalog,
        reducedMotion: true,
      );
      await tester.tap(find.byKey(const Key('members-add')));
      await tester.pumpAndSettle();
      expect(find.text('NOBODY NEW TO ADD'), findsOneWidget);
      expect(
        find.text(
          'Everyone you share a group with is already in Porto Spring. Invite '
          'someone with a link instead.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('add-member-candidate-bob')), findsNothing);
    });

    testWidgets('member_limit_reached shows notice and keeps sheet open', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await _seedMembersGroup(
        db,
        groupId: 'g-target',
        name: 'Lisbon Weekend',
        includeBob: false,
      );
      await seedGroup(db, id: 'g-flat', name: 'Flat 12B');
      await seedMember(db, groupId: 'g-flat', userId: 'user-1', role: 'owner');
      await seedMember(db, groupId: 'g-flat', userId: 'bob');
      final clock = testGroupsClock();
      final failing = _FakeGroupsRepository(
        appDb: db,
        teiloClock: clock,
        addError: const ConflictFailure(
          problem: Problem(
            type: 'about:blank',
            title: 'Member limit',
            status: 409,
            code: 'member_limit_reached',
          ),
        ),
      );
      await _pumpMembersScreen(
        tester,
        db: db,
        catalog: catalog,
        groupId: 'g-target',
        reducedMotion: true,
        groupsRepository: failing,
      );
      await tester.tap(find.byKey(const Key('members-add')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('add-member-candidate-bob')));
      await tester.pumpAndSettle();
      expect(find.byType(AddKnownMemberSheet), findsOneWidget);
      expect(
        find.text('This group has reached its member limit.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('add-member-error')), findsOneWidget);
      expect(await db.groupMembersDao.getMember('g-target', 'bob'), isNull);
    });

    testWidgets('Remove confirms, removes member and shows notice', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await _seedMembersGroup(db);
      await _pumpMembersScreen(
        tester,
        db: db,
        catalog: catalog,
        reducedMotion: true,
      );

      await tester.tap(find.byKey(const Key('member-remove-bob')));
      await tester.pumpAndSettle();
      expect(find.byType(ConfirmSheet), findsOneWidget);
      expect(find.text('Remove Bob?'), findsOneWidget);
      expect(
        find.text(
          'Bob will be removed from this group. Only zero-balance members can '
          'be removed.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('confirm-cancel')));
      await tester.pumpAndSettle();
      expect(
        (await db.groupMembersDao.getMember('g-empty', 'bob'))!.leftAt,
        isNull,
      );

      await tester.tap(find.byKey(const Key('member-remove-bob')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm-cta')));
      await tester.pumpAndSettle();
      await tester.pump();
      expect(find.text('Bob removed from the group.'), findsOneWidget);
      expect(find.byKey(const Key('member-row-bob')), findsNothing);
      final membership = await db.groupMembersDao.getMember('g-empty', 'bob');
      expect(membership!.leftAt, isNotNull);
      final outbox = await db.outboxDao.getAll();
      expect(outbox, hasLength(1));
      expect(outbox.single.entityType, 'group_member');
      expect(outbox.single.entityId, 'bob');
      expect(outbox.single.op, 'delete');
    });

    testWidgets('remove rejection balance_not_zero shows mapped notice', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await _seedMembersGroup(db);
      final failing = _FakeGroupsRepository(
        appDb: db,
        teiloClock: testGroupsClock(),
        removeError: const ConflictFailure(
          problem: Problem(
            type: 'about:blank',
            title: 'Balance not zero',
            status: 409,
            code: 'balance_not_zero',
          ),
        ),
      );
      await _pumpMembersScreen(
        tester,
        db: db,
        catalog: catalog,
        reducedMotion: true,
        groupsRepository: failing,
      );
      await tester.tap(find.byKey(const Key('member-remove-bob')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm-cta')));
      await tester.pumpAndSettle();
      expect(
        find.text('Settle this balance in this group first.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('member-row-bob')), findsOneWidget);
    });

    testWidgets('left group members screen is inaccessible read-only', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedLeftGroupFixture(db);
      await _pumpMembersScreen(
        tester,
        db: db,
        catalog: catalog,
        groupId: 'g-left',
        reducedMotion: true,
      );
      expect(find.byKey(const Key('members-unavailable')), findsOneWidget);
      expect(find.text('READ-ONLY'), findsOneWidget);
      expect(find.byKey(const Key('members-add')), findsNothing);
      expect(find.byKey(const Key('member-row-user-1')), findsNothing);
      expect(find.byKey(const Key('members-create-invite')), findsNothing);
    });

    testWidgets('settings row navigates to members and back returns', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await _seedMembersGroup(db);
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedIn('user-1'),
        bootState: const BootState.readyAuthenticated(testAuthUser),
        database: db,
        reducedMotion: true,
      );
      harness.router.go('/groups/g-empty/settings');
      await tester.pumpAndSettle();
      expect(find.byType(GroupSettingsScreen), findsOneWidget);

      await tester.ensureVisible(find.byKey(const Key('settings-members')));
      await tester.tap(find.byKey(const Key('settings-members')));
      await tester.pumpAndSettle();
      expect(harness.path, '/groups/g-empty/members');
      expect(find.byType(MembersScreen), findsOneWidget);

      await tester.tap(find.byKey(const Key('members-back')));
      await tester.pumpAndSettle();
      expect(harness.path, '/groups/g-empty/settings');
      expect(find.byType(GroupSettingsScreen), findsOneWidget);
    });

    testWidgets('200% text scale renders without overflow', (tester) async {
      final db = openGroupsTestDb();
      await _seedMembersGroup(db, includeMeera: true, withExpense: true);
      await _pumpMembersScreen(
        tester,
        db: db,
        catalog: catalog,
        reducedMotion: true,
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('members-screen')), findsOneWidget);
    });

    testWidgets(
      'unknown group loads via snapshot refresh, shows error card and retries',
      (tester) async {
        final db = openGroupsTestDb();
        final completer = Completer<void>();
        final refresher = TestSnapshotRefresher((groupId) => completer.future);
        await _pumpMembersScreen(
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
        expect(find.byKey(const Key('members-loading')), findsOneWidget);

        completer.completeError(const NetworkFailure());
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('members-error')), findsOneWidget);
        expect(find.text('GROUP UNAVAILABLE'), findsOneWidget);
        expect(find.byKey(const Key('members-retry')), findsOneWidget);

        refresher.handler = (id) async {
          await seedProfile(db, id: 'user-1', displayName: 'Alice');
          await seedGroup(db, id: id, name: 'Recovered');
          await seedMember(db, groupId: id, userId: 'user-1', role: 'owner');
        };
        await tester.tap(find.byKey(const Key('members-retry')));
        await tester.pumpAndSettle();
        expect(refresher.calls, <String>['g-unknown', 'g-unknown']);
        expect(find.byKey(const Key('members-list')), findsOneWidget);
        expect(find.text('RECOVERED'), findsOneWidget);
      },
    );

    testWidgets('group soft-deleted while open shows unavailable gate', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await _seedMembersGroup(db);
      final refresher = TestSnapshotRefresher();
      await _pumpMembersScreen(
        tester,
        db: db,
        catalog: catalog,
        snapshotRefresher: refresher,
        reducedMotion: true,
      );
      expect(find.byKey(const Key('members-list')), findsOneWidget);

      await db.groupsDao.softDeleteGroup(
        'g-empty',
        serverVersion: 2,
        updatedAt: DateTime.utc(2026, 12, 19, 10),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('members-error')), findsOneWidget);
      expect(find.byKey(const Key('members-list')), findsNothing);
      expect(find.byKey(const Key('members-add')), findsNothing);
      expect(refresher.calls, <String>['g-empty']);
    });
  });

  group('AddKnownMemberSheet 200% text scale', () {
    testWidgets('renders candidates without overflow', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            addMemberCandidatesProvider('g-target').overrideWithValue(
              const AsyncValue<AddMemberCandidates>.data(
                AddMemberCandidates(
                  groupId: 'g-target',
                  candidates: <AddMemberCandidate>[
                    AddMemberCandidate(
                      userId: 'bob',
                      profile: null,
                      sharedGroupNames: <String>['Flat 12B', 'Goa · Nov 2026'],
                    ),
                  ],
                ),
              ),
            ),
          ],
          child: const TeiloTestHost(
            textScale: 2,
            reducedMotion: true,
            child: Scaffold(
              backgroundColor: TeiloColors.graphite,
              body: AddKnownMemberSheet(
                groupId: 'g-target',
                groupName: 'Lisbon Weekend',
                onCancel: _noop,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(AddKnownMemberSheet), findsOneWidget);
    });
  });

  group('Members goldens', () {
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

    GroupSettingsData goldenData({
      required List<InviteLink> invites,
      bool withExpense = true,
    }) {
      final members = <GroupMember>[
        member('g-eur', 'user-1', role: 'owner'),
        member('g-eur', 'bob'),
        member('g-eur', 'meera'),
      ];
      return GroupSettingsData(
        group: Group(
          id: 'g-eur',
          name: 'Lisbon Weekend',
          currency: 'EUR',
          icon: 'plane',
          color: 0,
          simplifyDebts: true,
          createdBy: 'user-1',
          serverVersion: 1,
          updatedAt: DateTime.utc(2026, 12, 19, 8),
          deleted: false,
        ),
        currency: catalog.lookup('EUR')!,
        currentUserId: 'user-1',
        members: members,
        profiles: <String, Profile>{
          'user-1': profile('user-1', 'Alice', 0),
          'bob': profile('bob', 'Bob', 1),
          'meera': profile('meera', 'Meera', 2),
        },
        ownMembership: members.first,
        ownerUserId: 'user-1',
        ledger: GroupLedger(
          members: const <String>['user-1', 'bob', 'meera'],
          expenses: withExpense
              ? const <ExpenseLedgerRow>[
                  ExpenseLedgerRow(
                    payers: <String, int>{'user-1': 4500},
                    splits: <String, int>{'user-1': 1500, 'meera': 3000},
                  ),
                ]
              : const <ExpenseLedgerRow>[],
          currentUserId: 'user-1',
        ),
        hasRowsIncludingDeleted: withExpense,
        paidMinorByMember: withExpense
            ? const <String, int>{'user-1': 4500, 'bob': 0, 'meera': 0}
            : const <String, int>{'user-1': 0, 'bob': 0, 'meera': 0},
        memberIdsWithHistory: withExpense
            ? const <String>{'user-1', 'meera'}
            : const <String>{},
        activeInvites: invites,
      );
    }

    Widget membersHost(GroupSettingsData data) {
      final db = openTestDatabase();
      addTearDown(db.close);
      return ProviderScope(
        overrides: <Override>[
          appDatabaseProvider.overrideWithValue(db),
          groupSettingsProvider('g-eur')
              .overrideWithValue(AsyncValue<GroupSettingsData?>.data(data)),
          syncControllerProvider.overrideWith(
            () => TestSyncController(const SyncState()),
          ),
          groupsClockProvider.overrideWithValue(testGroupsClock()),
          syncApiClientProvider.overrideWithValue(FakeApi()),
        ],
        child: const MembersScreen(groupId: 'g-eur'),
      );
    }

    final now = testGroupsClock().now().toUtc();
    final activeInvites = <InviteLink>[
      InviteLink(
        id: 'inv-local',
        groupId: 'g-eur',
        url: 'https://teilo.app/join/lisbon-7d',
        expiresAt: now.add(const Duration(days: 7)),
        maxUses: 10,
        uses: 0,
        createdAt: now.subtract(const Duration(days: 1)),
        revoked: false,
      ),
      InviteLink(
        id: 'inv-remote',
        groupId: 'g-eur',
        url: null,
        expiresAt: now.add(const Duration(days: 5)),
        maxUses: 10,
        uses: 2,
        createdAt: now.subtract(const Duration(days: 2)),
        revoked: false,
      ),
    ];

    goldenTest(
      'members_content',
      (context) => membersHost(goldenData(invites: activeInvites)),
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
      'members_content_scale200',
      (context) => membersHost(goldenData(invites: activeInvites)),
      platforms: const <TargetPlatform>[
        TargetPlatform.iOS,
        TargetPlatform.android,
      ],
      textScale: 2,
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) async {
        await tester.pumpAndSettle();
      },
    );

    goldenTest(
      'members_empty',
      (context) => membersHost(
        goldenData(invites: const <InviteLink>[], withExpense: false),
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
      'add_member_sheet',
      (context) => ProviderScope(
        overrides: <Override>[
          addMemberCandidatesProvider('g-target').overrideWithValue(
            const AsyncValue<AddMemberCandidates>.data(
              AddMemberCandidates(
                groupId: 'g-target',
                candidates: <AddMemberCandidate>[
                  AddMemberCandidate(
                    userId: 'bob',
                    profile: null,
                    sharedGroupNames: <String>['Flat 12B'],
                  ),
                  AddMemberCandidate(
                    userId: 'kenji',
                    profile: null,
                    sharedGroupNames: <String>['Flat 12B', 'Goa · Nov 2026'],
                  ),
                ],
              ),
            ),
          ),
        ],
        child: const Scaffold(
          backgroundColor: TeiloColors.graphite,
          body: AddKnownMemberSheet(
            groupId: 'g-target',
            groupName: 'Lisbon Weekend',
            onCancel: _noop,
          ),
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
      'members_confirm_remove',
      (context) => const ProviderScope(
        child: Scaffold(
          backgroundColor: TeiloColors.graphite,
          body: ConfirmSheet(
            kind: ConfirmKind.removeMember,
            memberName: 'Bob',
            onCancel: _noop,
          ),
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

void _noop() {}
