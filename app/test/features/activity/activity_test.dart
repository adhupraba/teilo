import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/api/api.dart' as api;
import 'package:teilo/core/api/api.dart' show NetworkFailure;
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/sync/sync_controller.dart';
import 'package:teilo/core/sync/sync_state.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/motion/stagger.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/activity/data/activity_repository.dart';
import 'package:teilo/features/activity/presentation/activity_screen.dart';
import 'package:teilo/features/activity/presentation/widgets/activity_row.dart';
import 'package:teilo/features/common/presentation/activity_pager.dart';
import 'package:teilo/features/expenses/presentation/expense_detail_screen.dart';
import 'package:teilo/features/groups/presentation/group_detail_screen.dart';
import 'package:teilo/features/settle/presentation/widgets/settlement_row.dart'
    show SettlementPendingDot;

import '../../app/router_test_helpers.dart';
import '../../support/golden.dart';
import '../../support/pump.dart';
import '../groups/groups_test_helpers.dart';
import '../settle/settle_test_helpers.dart' show seedPendingSettlementRow;
import 'activity_test_helpers.dart';

ActivityFeedRowData _rowById(ActivityFeedData data, String id) {
  return data.sections
      .expand((section) => section.rows)
      .firstWhere((row) => row.id == id);
}

List<ActivityFeedRowData> _allRows(ActivityFeedData data) {
  return data.sections.expand((section) => section.rows).toList();
}

ActivityFeedRowData _goldenRow({
  required String id,
  required String primary,
  required String meta,
  required String actorName,
  required String actorInitials,
  int? avatarColor,
  String? amount,
  String? sub,
  ActivitySubTone subTone = ActivitySubTone.neutral,
  bool pending = false,
  ActivityRowTarget target = ActivityRowTarget.expense,
  String groupId = 'g-eur',
  String? expenseId = 'e-dinner',
}) {
  return ActivityFeedRowData(
    id: id,
    groupId: groupId,
    type: 'expense_added',
    createdAt: localUtc(2026, 12, 19),
    groupName: meta,
    actorId: 'bob',
    actorName: actorName,
    actorInitials: actorInitials,
    actorAvatarColor: avatarColor,
    primaryText: primary,
    metaText: meta,
    amountText: amount,
    subText: sub,
    subTone: subTone,
    pending: pending,
    expenseId: expenseId,
    target: target,
  );
}

ActivityFeedData _goldenContentData({String? selectedGroupId}) {
  final lisbonOnly = selectedGroupId == 'g-eur';
  final groups = <ActivityGroupFilterData>[
    const ActivityGroupFilterData(id: 'g-eur', name: 'Lisbon Weekend'),
    const ActivityGroupFilterData(id: 'g-jpy', name: 'Tokyo 2027'),
  ];
  final today = ActivityDaySectionData(
    date: DateTime(2026, 12, 19),
    label: 'Today · 19 Dec',
    rows: <ActivityFeedRowData>[
      _goldenRow(
        id: 'g-added',
        primary: 'Bob added Dinner at Time Out Market',
        meta: 'Lisbon Weekend',
        actorName: 'Bob',
        actorInitials: 'BO',
        avatarColor: 1,
        amount: '€45.00',
        sub: '+€30.00',
        subTone: ActivitySubTone.positive,
      ),
      _goldenRow(
        id: 'g-settlement',
        primary: 'Alice paid Bob',
        meta: 'Lisbon Weekend · payment',
        actorName: 'Alice',
        actorInitials: 'AL',
        avatarColor: 0,
        amount: '€25.70',
        sub: '−€25.70',
        subTone: ActivitySubTone.negative,
        target: ActivityRowTarget.payments,
        expenseId: null,
      ),
      _goldenRow(
        id: 'g-comment',
        primary: 'Bob commented on Dinner at Time Out Market',
        meta: 'Lisbon Weekend · “Same table on Sunday? I can book it.”',
        actorName: 'Bob',
        actorInitials: 'BO',
        avatarColor: 1,
      ),
    ],
  );
  final yesterday = ActivityDaySectionData(
    date: DateTime(2026, 12, 18),
    label: 'Yesterday · 18 Dec',
    rows: <ActivityFeedRowData>[
      _goldenRow(
        id: 'g-updated',
        primary: 'Bob updated Fado night tickets',
        meta: 'Lisbon Weekend',
        actorName: 'Bob',
        actorInitials: 'BO',
        avatarColor: 1,
        amount: '€54.00',
        sub: '−€18.00',
        subTone: ActivitySubTone.negative,
      ),
      _goldenRow(
        id: 'g-joined',
        primary: 'Meera joined Lisbon Weekend',
        meta: 'Lisbon Weekend',
        actorName: 'Meera',
        actorInitials: 'ME',
        avatarColor: 2,
        target: ActivityRowTarget.group,
        expenseId: null,
      ),
      if (!lisbonOnly)
        _goldenRow(
          id: 'g-tokyo',
          primary: 'Kenji added Ryokan deposit',
          meta: 'Tokyo 2027',
          actorName: 'Kenji',
          actorInitials: 'KE',
          avatarColor: 3,
          amount: '¥18,000',
          sub: '+¥9,000',
          subTone: ActivitySubTone.positive,
          groupId: 'g-jpy',
          expenseId: 'e-ryokan',
        ),
    ],
  );
  return ActivityFeedData(
    groups: groups,
    sections: <ActivityDaySectionData>[today, yesterday],
    hasAnyEvents: true,
    selectedGroupId: selectedGroupId,
  );
}

ActivityFeedData _goldenFilterData() {
  final all = _goldenContentData();
  return ActivityFeedData(
    groups: all.groups,
    sections: <ActivityDaySectionData>[
      for (final section in all.sections)
        ActivityDaySectionData(
          date: section.date,
          label: section.label,
          rows: section.rows
              .where((row) => row.groupId == 'g-eur')
              .toList(growable: false),
        ),
    ],
    hasAnyEvents: true,
    selectedGroupId: 'g-eur',
  );
}

ActivityFeedRowData _goldenPendingRow({
  String id = 'g-pending',
  String primary = 'Alice paid Bob',
  String actorName = 'Alice',
  String actorInitials = 'AL',
  int? avatarColor = 0,
  String amount = '€25.70',
}) {
  return _goldenRow(
    id: id,
    primary: primary,
    meta: 'Lisbon Weekend · payment',
    actorName: actorName,
    actorInitials: actorInitials,
    avatarColor: avatarColor,
    amount: amount,
    sub: 'Syncing',
    subTone: ActivitySubTone.pending,
    pending: true,
    target: ActivityRowTarget.payments,
    expenseId: null,
  );
}

ActivityFeedData _goldenNoEventsFilterData() {
  final all = _goldenContentData();
  return ActivityFeedData(
    groups: all.groups,
    sections: const <ActivityDaySectionData>[],
    hasAnyEvents: true,
    selectedGroupId: 'g-jpy',
  );
}

ActivityFeedData _goldenPendingData() {
  final all = _goldenContentData();
  final today = all.sections.first;
  return ActivityFeedData(
    groups: all.groups,
    sections: <ActivityDaySectionData>[
      ActivityDaySectionData(
        date: today.date,
        label: today.label,
        rows: <ActivityFeedRowData>[
          _goldenPendingRow(),
          today.rows[0],
          today.rows[2],
        ],
      ),
    ],
    hasAnyEvents: true,
  );
}

ActivityFeedData _goldenOfflineData() {
  final all = _goldenContentData();
  final today = all.sections.first;
  return ActivityFeedData(
    groups: all.groups,
    sections: <ActivityDaySectionData>[
      ActivityDaySectionData(
        date: today.date,
        label: today.label,
        rows: <ActivityFeedRowData>[
          _goldenPendingRow(
            id: 'g-offline-pending',
            primary: 'Bob paid you',
            actorName: 'Bob',
            actorInitials: 'BO',
            avatarColor: 1,
            amount: '€12.00',
          ),
          ...today.rows,
        ],
      ),
      ...all.sections.skip(1),
    ],
    hasAnyEvents: true,
  );
}

Widget _goldenHost({
  required Map<String?, ActivityFeedData> feeds,
  Map<String, ActivityPager>? pagers,
  SyncState syncState = const SyncState(),
}) {
  return ProviderScope(
    overrides: <Override>[
      for (final entry in feeds.entries)
        activityFeedProvider(entry.key)
            .overrideWithValue(AsyncValue<ActivityFeedData>.data(entry.value)),
      for (final entry
          in pagers?.entries ?? const <String, ActivityPager>{}.entries)
        activityPagerProvider(entry.key).overrideWithValue(entry.value),
      syncControllerProvider.overrideWith(() => TestSyncController(syncState)),
    ],
    child: const ActivityScreen(),
  );
}

ActivityPager _noopPager() {
  final pager = ActivityPager(
    fetchPage: (before) async => const api.ActivityListResponse(
      items: <api.Activity>[],
      nextBefore: null,
    ),
  );
  addTearDown(pager.dispose);
  return pager;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CurrencyCatalog catalog;
  setUpAll(() async {
    catalog = await CurrencyCatalog.fromAsset();
  });

  group('activityFeedProvider', () {
    test('builds all event types with copy, signed effects, days, actors and '
        'excludes left groups, group_created and unknown settings', () async {
      final db = openGroupsTestDb();
      await seedRichActivityFixture(db);
      final container = createActivityContainer(
        db: db,
        catalog: catalog,
        clock: testActivityClock(),
      );
      addTearDown(container.dispose);
      final sub = container.listen(activityFeedProvider(null), (_, _) {});
      addTearDown(sub.close);

      final data = await container.read(activityFeedProvider(null).future);
      expect(data.hasAnyEvents, isTrue);
      expect(data.selectedGroupId, isNull);
      expect(data.isBlank, isFalse);
      expect(data.groups.map((group) => group.id).toList(), <String>[
        'g-eur',
        'g-jpy',
      ]);
      expect(data.groups.map((group) => group.name).toList(), <String>[
        'Lisbon Weekend',
        'Tokyo 2027',
      ]);
      expect(data.sections.map((section) => section.label).toList(), <String>[
        'Today · 19 Dec',
        'Yesterday · 18 Dec',
        'Thursday · 17 Dec',
        'Wednesday · 16 Dec',
      ]);

      final added = _rowById(data, 'a-added');
      expect(added.groupId, 'g-eur');
      expect(added.actorName, 'Bob');
      expect(added.actorInitials, 'BO');
      expect(added.actorAvatarColor, 0);
      expect(added.primaryText, 'Bob added Dinner at Time Out Market');
      expect(added.metaText, 'Lisbon Weekend');
      expect(added.amountText, '€45.00');
      expect(added.subText, '+€30.00');
      expect(added.subTone, ActivitySubTone.positive);
      expect(added.target, ActivityRowTarget.expense);
      expect(added.expenseId, 'e-dinner');
      expect(added.pending, isFalse);

      final updated = _rowById(data, 'a-updated');
      expect(updated.primaryText, 'Bob updated Fado night tickets');
      expect(updated.amountText, '€54.00');
      expect(updated.subText, '−€18.00');
      expect(updated.subTone, ActivitySubTone.negative);
      expect(updated.actorName, 'Bob');

      final deleted = _rowById(data, 'a-deleted');
      expect(deleted.primaryText, 'Meera deleted Airport snacks');
      expect(deleted.amountText, '€10.00');
      expect(deleted.subText, 'Square');
      expect(deleted.subTone, ActivitySubTone.neutral);

      final notInvolved = _rowById(data, 'a-not-involved');
      expect(notInvolved.primaryText, 'Meera added Tram 28 tickets');
      expect(notInvolved.amountText, '€18.00');
      expect(notInvolved.subText, 'Not involved');
      expect(notInvolved.subTone, ActivitySubTone.neutral);

      final comment = _rowById(data, 'a-comment');
      expect(comment.primaryText, 'Bob commented on Dinner at Time Out Market');
      expect(
        comment.metaText,
        'Lisbon Weekend · “Same table on Sunday? I can book it.”',
      );
      expect(comment.amountText, isNull);
      expect(comment.subText, isNull);
      expect(comment.target, ActivityRowTarget.expense);

      final joined = _rowById(data, 'a-joined');
      expect(joined.primaryText, 'Meera joined Lisbon Weekend');
      expect(joined.metaText, 'Lisbon Weekend');
      expect(joined.amountText, isNull);
      expect(joined.subText, isNull);
      expect(joined.target, ActivityRowTarget.group);

      final left = _rowById(data, 'a-left');
      expect(left.primaryText, 'Bob left Lisbon Weekend');
      expect(left.metaText, 'Lisbon Weekend');
      expect(left.actorId, 'bob');
      expect(left.actorName, 'Bob');
      expect(left.actorInitials, 'BO');
      expect(left.actorAvatarColor, 0);

      final simplifyOn = _rowById(data, 'a-simplify-on');
      expect(simplifyOn.primaryText, 'You turned on Simplify debts');
      final simplifyOff = _rowById(data, 'a-simplify-off');
      expect(simplifyOff.primaryText, 'Bob turned off Simplify debts');
      final currency = _rowById(data, 'a-currency');
      expect(currency.primaryText, 'You changed the currency to USD');

      final settlementIn = _rowById(data, 'a-settlement-in');
      expect(settlementIn.primaryText, 'Bob paid you');
      expect(settlementIn.metaText, 'Lisbon Weekend · payment');
      expect(settlementIn.amountText, '€10.00');
      expect(settlementIn.subText, '−€10.00');
      expect(settlementIn.subTone, ActivitySubTone.negative);
      expect(settlementIn.target, ActivityRowTarget.payments);
      expect(settlementIn.settlementId, 's-settlement-in');

      final settlementOut = _rowById(data, 'a-settlement-out');
      expect(settlementOut.primaryText, 'You paid Bob');
      expect(settlementOut.amountText, '€10.00');
      expect(settlementOut.subText, '+€10.00');
      expect(settlementOut.subTone, ActivitySubTone.positive);
      // The avatar shows the payer (viewer), using cached profile initials.
      expect(settlementOut.actorId, 'user-1');
      expect(settlementOut.actorName, 'You');
      expect(settlementOut.actorInitials, 'AL');
      expect(settlementOut.actorAvatarColor, 0);

      final settlementOther = _rowById(data, 'a-settlement-other');
      expect(settlementOther.primaryText, 'Bob paid Meera');
      expect(settlementOther.amountText, '€5.00');
      expect(settlementOther.subText, 'Not involved');
      expect(settlementOther.subTone, ActivitySubTone.neutral);

      final jpy = _rowById(data, 'a-jpy');
      expect(jpy.primaryText, 'Kenji added Ryokan deposit');
      expect(jpy.metaText, 'Tokyo 2027');
      expect(jpy.amountText, '¥18,000');
      expect(jpy.subText, '+¥9,000');
      expect(jpy.subTone, ActivitySubTone.positive);
      expect(jpy.groupId, 'g-jpy');

      final pending = _allRows(data)
          .firstWhere((row) => row.settlementId == 's-pending');
      expect(pending.id, 'pending-settlement-s-pending');
      expect(pending.type, 'settlement_recorded');
      expect(pending.primaryText, 'Bob paid you');
      expect(pending.metaText, 'Lisbon Weekend · payment');
      expect(pending.amountText, '€25.70');
      expect(pending.subText, 'Syncing');
      expect(pending.subTone, ActivitySubTone.pending);
      expect(pending.pending, isTrue);
      expect(pending.target, ActivityRowTarget.payments);
      expect(pending.actorId, 'bob');
      expect(pending.actorName, 'Bob');
      expect(pending.actorInitials, 'BO');
      expect(pending.actorAvatarColor, 0);

      // Group created, left-group and unknown settings events are omitted.
      final ids = _allRows(data).map((row) => row.id).toSet();
      expect(ids, isNot(contains('a-created')));
      expect(ids, isNot(contains('a-left-group')));
      expect(_allRows(data).where((row) => row.groupId == 'g-left'), isEmpty);
      expect(
        _allRows(data).where(
          (row) =>
              row.primaryText.contains('Tapas at El Born') ||
              row.metaText.contains('Barcelona'),
        ),
        isEmpty,
      );
    });

    test(
      'falls back to Someone and an expense for missing profiles/data',
      () async {
        final db = openGroupsTestDb();
        await seedActivityBaseFixture(db);
        await seedActivityRow(
          db,
          id: 'a-ghost',
          actorId: 'ghost',
          expenseId: 'e-ghost',
          payload: 'not-json',
          createdAt: localUtc(2026, 12, 19, 9),
        );
        await seedActivityRow(
          db,
          id: 'a-comment-missing',
          type: 'comment_added',
          actorId: 'ghost',
          expenseId: 'e-missing',
          payload: '{"expense_id":"e-missing"}',
          createdAt: localUtc(2026, 12, 19, 8),
        );
        await seedActivityRow(
          db,
          id: 'a-unknown',
          type: 'group_settings_changed',
          payload: '{"changed":["name"],"name":"Renamed"}',
          createdAt: localUtc(2026, 12, 19, 7),
        );
        await seedActivityRow(
          db,
          id: 'a-weird',
          type: 'something_new',
          createdAt: localUtc(2026, 12, 19, 6),
        );

        final repository = ActivityRepository(
          db: db,
          userId: 'user-1',
          clock: testActivityClock(),
          api: null,
        );
        final data = await repository.watchFeed(catalog).first;
        final rows = _allRows(data);
        expect(rows.map((row) => row.id).toList(), <String>[
          'a-ghost',
          'a-comment-missing',
        ]);

        final ghost = _rowById(data, 'a-ghost');
        expect(ghost.actorName, 'Someone');
        expect(ghost.actorInitials, 'SO');
        expect(ghost.actorAvatarColor, isNull);
        expect(ghost.primaryText, 'Someone added an expense');
        expect(ghost.amountText, '€0.00');
        expect(ghost.subText, isNull);

        final comment = _rowById(data, 'a-comment-missing');
        expect(comment.primaryText, 'Someone commented on an expense');
        expect(comment.metaText, 'Lisbon Weekend');
        expect(comment.amountText, isNull);
        expect(comment.subText, isNull);
      },
    );

    test(
      'prefers currency copy when both settings changed in one event',
      () async {
        final db = openGroupsTestDb();
        await seedActivityBaseFixture(db);
        await seedActivityRow(
          db,
          id: 'a-both',
          type: 'group_settings_changed',
          payload:
              '{"changed":["currency","simplify_debts"],'
              '"currency":"GBP","simplify_debts":false}',
        );
        final repository = ActivityRepository(
          db: db,
          userId: 'user-1',
          clock: testActivityClock(),
          api: null,
        );
        final data = await repository.watchFeed(catalog).first;
        expect(
          _rowById(data, 'a-both').primaryText,
          'Bob changed the currency to GBP',
        );
      },
    );

    test(
      'filters to one active group and excludes left groups from chips',
      () async {
        final db = openGroupsTestDb();
        await seedRichActivityFixture(db);
        final container = createActivityContainer(
          db: db,
          catalog: catalog,
          clock: testActivityClock(),
        );
        addTearDown(container.dispose);

        final tokyoSub = container.listen(
          activityFeedProvider('g-jpy'),
          (_, _) {},
        );
        addTearDown(tokyoSub.close);
        final tokyo = await container.read(
          activityFeedProvider('g-jpy').future,
        );
        expect(tokyo.selectedGroupId, 'g-jpy');
        expect(tokyo.hasAnyEvents, isTrue);
        expect(tokyo.groups.map((group) => group.id).toList(), <String>[
          'g-eur',
          'g-jpy',
        ]);
        expect(_allRows(tokyo), hasLength(1));
        expect(
          _allRows(tokyo).single.primaryText,
          'Kenji added Ryokan deposit',
        );

        final leftSub = container.listen(
          activityFeedProvider('g-left'),
          (_, _) {},
        );
        addTearDown(leftSub.close);
        final left = await container.read(
          activityFeedProvider('g-left').future,
        );
        expect(left.selectedGroupId, 'g-left');
        expect(left.sections, isEmpty);
        expect(left.isEmptyForFilter, isTrue);
        expect(left.groups.map((group) => group.id), isNot(contains('g-left')));
        expect(left.hasAnyEvents, isTrue);
      },
    );

    test('pending settlement is replaced by the server activity row without '
        'duplication', () async {
      final db = openGroupsTestDb();
      await seedActivityBaseFixture(db);
      await seedSettlement(
        db,
        id: 's-pending',
        groupId: 'g-eur',
        fromUserId: 'bob',
        toUserId: 'user-1',
        amountMinor: 2570,
        updatedAt: localUtc(2026, 12, 19, 11),
      );
      await seedPendingSettlementRow(
        db,
        groupId: 'g-eur',
        settlementId: 's-pending',
      );
      final repository = ActivityRepository(
        db: db,
        userId: 'user-1',
        clock: testActivityClock(),
        api: null,
      );

      var data = await repository.watchFeed(catalog).first;
      var pendingRows = _allRows(data)
          .where((row) => row.settlementId == 's-pending')
          .toList();
      expect(pendingRows, hasLength(1));
      expect(pendingRows.single.pending, isTrue);
      expect(pendingRows.single.subText, 'Syncing');

      await seedActivityRow(
        db,
        id: 'a-real-settlement',
        type: 'settlement_recorded',
        settlementId: 's-pending',
        payload:
            '{"from_user_id":"bob","to_user_id":"user-1",'
            '"amount_minor":2570,"currency":"EUR"}',
        createdAt: localUtc(2026, 12, 19, 11),
      );
      data = await repository.watchFeed(catalog).first;
      pendingRows = _allRows(data)
          .where((row) => row.settlementId == 's-pending')
          .toList();
      expect(pendingRows, hasLength(1));
      expect(pendingRows.single.id, 'a-real-settlement');
      expect(pendingRows.single.pending, isTrue);

      await db.outboxDao.deleteByScopeKey(
        OutboxScopeKeys.settlement('g-eur', 's-pending'),
      );
      data = await repository.watchFeed(catalog).first;
      final settled = _rowById(data, 'a-real-settlement');
      expect(settled.pending, isFalse);
      expect(settled.subText, '−€25.70');
      expect(settled.subTone, ActivitySubTone.negative);
    });

    test('omits payment activity for locally deleted settlements and pending '
        'deletes are not Syncing', () async {
      final db = openGroupsTestDb();
      await seedActivityBaseFixture(db);
      await seedSettlement(
        db,
        id: 's-delete',
        groupId: 'g-eur',
        fromUserId: 'bob',
        toUserId: 'user-1',
        amountMinor: 1000,
        updatedAt: localUtc(2026, 12, 19, 11),
      );
      await seedActivityRow(
        db,
        id: 'a-delete',
        type: 'settlement_recorded',
        settlementId: 's-delete',
        payload:
            '{"from_user_id":"bob","to_user_id":"user-1",'
            '"amount_minor":1000,"currency":"EUR"}',
        createdAt: localUtc(2026, 12, 19, 11),
      );
      final repository = ActivityRepository(
        db: db,
        userId: 'user-1',
        clock: testActivityClock(),
        api: null,
      );

      var data = await repository.watchFeed(catalog).first;
      expect(_rowById(data, 'a-delete').pending, isFalse);

      await seedPendingSettlementRow(
        db,
        groupId: 'g-eur',
        settlementId: 's-delete',
        op: OutboxOps.update,
      );
      data = await repository.watchFeed(catalog).first;
      expect(_rowById(data, 'a-delete').pending, isTrue);
      expect(_rowById(data, 'a-delete').subText, 'Syncing');

      await seedPendingSettlementRow(
        db,
        groupId: 'g-eur',
        settlementId: 's-delete',
        op: OutboxOps.delete,
      );
      data = await repository.watchFeed(catalog).first;
      expect(_rowById(data, 'a-delete').pending, isFalse);
      expect(_rowById(data, 'a-delete').subText, '−€10.00');

      // Local soft-delete while the delete is pending hides the row.
      await db.settlementsDao.softDeleteSettlement(
        's-delete',
        serverVersion: 1,
        updatedAt: localUtc(2026, 12, 19, 12),
      );
      data = await repository.watchFeed(catalog).first;
      expect(
        _allRows(data).where((row) => row.settlementId == 's-delete'),
        isEmpty,
      );

      // After sync removes the outbox row the soft-deleted settlement stays
      // hidden from Activity.
      await db.outboxDao.deleteByScopeKey(
        OutboxScopeKeys.settlement('g-eur', 's-delete'),
      );
      data = await repository.watchFeed(catalog).first;
      expect(
        _allRows(data).where((row) => row.settlementId == 's-delete'),
        isEmpty,
      );
    });

    test('ignores fractional minor-unit payload values', () async {
      final db = openGroupsTestDb();
      await seedActivityBaseFixture(db);
      await seedActivityRow(
        db,
        id: 'a-fraction',
        payload:
            '{"description":"Fractional","amount_minor":12.5,'
            ' "currency":"EUR","split_mode":"equal"}',
      );
      final repository = ActivityRepository(
        db: db,
        userId: 'user-1',
        clock: testActivityClock(),
        api: null,
      );
      final data = await repository.watchFeed(catalog).first;
      final row = _rowById(data, 'a-fraction');
      expect(row.amountText, '€0.00');
      expect(row.subText, isNull);
    });
  });

  group('ActivityScreen', () {
    testWidgets('renders content, chips, day headings, rows and semantics', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedRichActivityFixture(db);
      await pumpActivityScreen(
        tester,
        db: db,
        catalog: catalog,
        apiClient: ScriptedActivityApi(),
      );

      expect(find.byKey(const Key('activity-screen')), findsOneWidget);
      expect(find.text('ALL GROUPS'), findsOneWidget);
      expect(find.text('Activity'), findsOneWidget);
      expect(find.byKey(const Key('activity-filter-all')), findsOneWidget);
      expect(find.byKey(const Key('activity-filter-g-eur')), findsOneWidget);
      expect(find.byKey(const Key('activity-filter-g-jpy')), findsOneWidget);
      expect(find.byKey(const Key('activity-filter-g-left')), findsNothing);
      expect(find.text('BARCELONA 2025'), findsNothing);

      expect(find.text('TODAY · 19 DEC'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (widget) => widget is Semantics && widget.properties.header == true,
        ),
        findsWidgets,
      );

      expect(find.text('Bob added Dinner at Time Out Market'), findsOneWidget);
      expect(find.text('LISBON WEEKEND'), findsWidgets);
      expect(find.text('€45.00'), findsOneWidget);
      expect(find.text('+€30.00'), findsOneWidget);
      expect(
        find.text('LISBON WEEKEND · “SAME TABLE ON SUNDAY? I CAN BOOK IT.”'),
        findsOneWidget,
      );
      expect(find.text('SYNCING'), findsOneWidget);
      expect(find.byKey(const Key('activity-row-a-created')), findsNothing);
      expect(find.byKey(const Key('activity-row-a-left-group')), findsNothing);

      // Pending settlement subline uses the signal colour.
      final syncing = tester.widget<Text>(find.text('SYNCING'));
      expect(syncing.style?.color, TeiloColors.signal);
      final positive = tester.widget<Text>(find.text('+€30.00'));
      expect(positive.style?.color, TeiloColors.acid);

      expect(
        find.bySemanticsLabel(
          RegExp(r'Bob added Dinner at Time Out Market.*\+€30\.00'),
        ),
        findsOneWidget,
      );

      await scrollActivityUntilFound(tester, find.text('YESTERDAY · 18 DEC'));
      await scrollActivityUntilFound(
        tester,
        find.text('Bob updated Fado night tickets'),
      );
      final negative = tester.widget<Text>(find.text('−€18.00'));
      expect(negative.style?.color, TeiloColors.rose);

      await scrollActivityUntilFound(tester, find.text('THURSDAY · 17 DEC'));
      await scrollActivityUntilFound(tester, find.text('SQUARE'));
      await scrollActivityUntilFound(tester, find.text('NOT INVOLVED'));
      expect(find.text('NOT INVOLVED'), findsWidgets);
      await scrollActivityUntilFound(
        tester,
        find.text('LISBON WEEKEND · PAYMENT'),
      );
      expect(find.text('LISBON WEEKEND · PAYMENT'), findsWidgets);
      expect(find.byKey(const Key('activity-row-a-created')), findsNothing);
      expect(find.byKey(const Key('activity-row-a-left-group')), findsNothing);
    });

    testWidgets(
      'filter chips switch scope, show selected state and no-events line',
      (tester) async {
        final db = openGroupsTestDb();
        await seedActivityBaseFixture(db);
        await seedActivityRow(
          db,
          id: 'a-eur',
          expenseId: 'e-dinner',
          payload:
              '{"description":"Dinner at Time Out Market","amount_minor":4500,'
              ' "currency":"EUR","split_mode":"equal"}',
        );
        await pumpActivityScreen(
          tester,
          db: db,
          catalog: catalog,
          apiClient: ScriptedActivityApi(),
        );

        expect(find.text('ALL GROUPS'), findsOneWidget);
        expect(
          find.text('Bob added Dinner at Time Out Market'),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const Key('activity-filter-g-eur')));
        await tester.pumpAndSettle();
        expect(find.text('LISBON WEEKEND'), findsWidgets);
        expect(
          find.text('Bob added Dinner at Time Out Market'),
          findsOneWidget,
        );
        final lisbonChip = tester.widget<TeiloInteractive>(
          find.descendant(
            of: find.byKey(const Key('activity-filter-g-eur')),
            matching: find.byType(TeiloInteractive),
          ),
        );
        expect(lisbonChip.selected, isTrue);
        final selectedText = tester.widget<Text>(
          find.descendant(
            of: find.byKey(const Key('activity-filter-g-eur')),
            matching: find.text('LISBON WEEKEND'),
          ),
        );
        expect(selectedText.style?.color, TeiloColors.ink);
        expect(
          tester
              .widget<TeiloInteractive>(
                find.descendant(
                  of: find.byKey(const Key('activity-filter-all')),
                  matching: find.byType(TeiloInteractive),
                ),
              )
              .selected,
          isFalse,
        );

        await tester.ensureVisible(
          find.byKey(const Key('activity-filter-g-jpy')),
        );
        await tester.tap(find.byKey(const Key('activity-filter-g-jpy')));
        await tester.pumpAndSettle();
        expect(find.text('TOKYO 2027'), findsWidgets);
        expect(find.byKey(const Key('activity-no-events')), findsOneWidget);
        expect(find.text('Nothing in this group yet'), findsOneWidget);
        expect(find.text('Bob added Dinner at Time Out Market'), findsNothing);
        expect(
          tester
              .widget<TeiloInteractive>(
                find.descendant(
                  of: find.byKey(const Key('activity-filter-g-jpy')),
                  matching: find.byType(TeiloInteractive),
                ),
              )
              .selected,
          isTrue,
        );

        await tester.tap(find.byKey(const Key('activity-filter-all')));
        await tester.pumpAndSettle();
        expect(find.text('ALL GROUPS'), findsOneWidget);
        expect(
          find.text('Bob added Dinner at Time Out Market'),
          findsOneWidget,
        );
        expect(find.byKey(const Key('activity-no-events')), findsNothing);
      },
    );

    testWidgets('shows fresh blank state when there are no events', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await pumpActivityScreen(
        tester,
        db: db,
        catalog: catalog,
        apiClient: ScriptedActivityApi(),
      );

      expect(find.byKey(const Key('activity-empty')), findsOneWidget);
      expect(find.text('NO ACTIVITY YET'), findsOneWidget);
      expect(
        find.text(
          'Expenses, payments, comments and group changes appear here as '
          'they happen, across all your groups.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('activity-filter-all')), findsOneWidget);
      expect(find.byKey(const Key('activity-pager')), findsNothing);
    });

    testWidgets('shows blank state for active groups with no events', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedActivityBaseFixture(db);
      await pumpActivityScreen(
        tester,
        db: db,
        catalog: catalog,
        apiClient: ScriptedActivityApi(),
      );
      expect(find.byKey(const Key('activity-empty')), findsOneWidget);
      expect(find.byKey(const Key('activity-no-events')), findsNothing);
    });

    testWidgets(
      'offline local feed still renders and pull-to-refresh does not block '
      'content',
      (tester) async {
        final db = openGroupsTestDb();
        await seedActivityBaseFixture(db);
        await seedActivityRow(
          db,
          id: 'a-offline',
          expenseId: 'e-dinner',
          payload:
              '{"description":"Dinner at Time Out Market","amount_minor":4500,'
              ' "currency":"EUR","split_mode":"equal"}',
        );
        final gate = Completer<void>();
        final controller = BlockingSyncController(
          gate,
          initial: const SyncState(status: SyncStatus.offline()),
        );
        await pumpActivityScreen(
          tester,
          db: db,
          catalog: catalog,
          syncController: controller,
          apiClient: ScriptedActivityApi(),
        );

        expect(
          find.text('Bob added Dinner at Time Out Market'),
          findsOneWidget,
        );
        expect(find.byType(RefreshIndicator), findsOneWidget);

        final refresh = tester
            .widget<RefreshIndicator>(find.byType(RefreshIndicator))
            .onRefresh();
        await tester.pump();
        expect(controller.calls, <String>['syncNow']);
        expect(
          find.text('Bob added Dinner at Time Out Market'),
          findsOneWidget,
        );
        gate.complete();
        await refresh;
        await tester.pumpAndSettle();
        expect(
          find.text('Bob added Dinner at Time Out Market'),
          findsOneWidget,
        );
      },
    );

    testWidgets('renders at 200% text scale without overflow', (tester) async {
      final db = openGroupsTestDb();
      await seedRichActivityFixture(db);
      await pumpActivityScreen(
        tester,
        db: db,
        catalog: catalog,
        apiClient: ScriptedActivityApi(),
        textScale: 2,
      );
      expect(find.byType(ActivityScreen), findsOneWidget);
      expect(tester.takeException(), isNull);

      await scrollActivityToBottom(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders a large feed lazily with bounded row controllers', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedActivityBaseFixture(db);
      const payload =
          '{"description":"Bulk dinner","amount_minor":1000,'
          ' "currency":"EUR","split_mode":"equal"}';
      final base = localUtc(2026, 12, 19);
      for (var index = 0; index < 300; index++) {
        await seedActivityRow(
          db,
          id: 'a-many-$index',
          expenseId: 'e-dinner',
          payload: payload,
          createdAt: base.subtract(Duration(minutes: index)),
        );
      }
      await pumpActivityScreen(
        tester,
        db: db,
        catalog: catalog,
        apiClient: ScriptedActivityApi(),
      );

      expect(find.byType(ActivityRow), findsWidgets);
      expect(find.byType(ActivityRow).evaluate().length, lessThan(80));
      expect(
        find.byType(StaggeredEntrance).evaluate().length,
        lessThanOrEqualTo(12),
      );

      await scrollActivityUntilFound(
        tester,
        find.byKey(const ValueKey<String>('activity-row-a-many-299')),
      );
      expect(
        find.byKey(const ValueKey<String>('activity-row-a-many-299')),
        findsOneWidget,
      );
      expect(find.byType(ActivityRow).evaluate().length, lessThan(100));
    });

    testWidgets('deleted payment leaves Activity immediately and after sync', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedActivityBaseFixture(db);
      await seedSettlement(
        db,
        id: 's-delete',
        groupId: 'g-eur',
        fromUserId: 'bob',
        toUserId: 'user-1',
        amountMinor: 1000,
        updatedAt: localUtc(2026, 12, 19, 11),
      );
      await seedActivityRow(
        db,
        id: 'a-delete',
        type: 'settlement_recorded',
        settlementId: 's-delete',
        payload:
            '{"from_user_id":"bob","to_user_id":"user-1",'
            '"amount_minor":1000,"currency":"EUR"}',
        createdAt: localUtc(2026, 12, 19, 11),
      );
      await pumpActivityScreen(
        tester,
        db: db,
        catalog: catalog,
        apiClient: ScriptedActivityApi(),
      );

      expect(find.text('Bob paid you'), findsOneWidget);
      expect(find.text('SYNCING'), findsNothing);

      await db.settlementsDao.softDeleteSettlement(
        's-delete',
        serverVersion: 1,
        updatedAt: localUtc(2026, 12, 19, 12),
      );
      await seedPendingSettlementRow(
        db,
        groupId: 'g-eur',
        settlementId: 's-delete',
        op: OutboxOps.delete,
      );
      await tester.pumpAndSettle();
      expect(find.text('Bob paid you'), findsNothing);
      expect(find.text('SYNCING'), findsNothing);

      await db.outboxDao.deleteByScopeKey(
        OutboxScopeKeys.settlement('g-eur', 's-delete'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Bob paid you'), findsNothing);
      expect(find.text('SYNCING'), findsNothing);
    });

    testWidgets('leaving the selected group resets the filter to All groups', (
      tester,
    ) async {
      final db = openGroupsTestDb();
      await seedActivityBaseFixture(db);
      await seedActivityRow(
        db,
        id: 'a-eur',
        expenseId: 'e-dinner',
        payload:
            '{"description":"Dinner at Time Out Market","amount_minor":4500,'
            ' "currency":"EUR","split_mode":"equal"}',
      );
      await seedActivityRow(
        db,
        id: 'a-jpy',
        groupId: 'g-jpy',
        actorId: 'kenji',
        expenseId: 'e-ryokan',
        payload:
            '{"description":"Ryokan deposit","amount_minor":18000,'
            ' "currency":"JPY","split_mode":"equal"}',
      );
      await pumpActivityScreen(
        tester,
        db: db,
        catalog: catalog,
        apiClient: ScriptedActivityApi(),
      );

      await tester.tap(find.byKey(const Key('activity-filter-g-eur')));
      await tester.pumpAndSettle();
      expect(find.text('LISBON WEEKEND'), findsWidgets);
      expect(find.text('Bob added Dinner at Time Out Market'), findsOneWidget);

      await db.groupMembersDao.markLeft(
        'g-eur',
        'user-1',
        leftAt: localUtc(2026, 12, 19, 12),
      );
      await tester.pumpAndSettle();

      expect(find.text('ALL GROUPS'), findsOneWidget);
      expect(
        tester
            .widget<TeiloInteractive>(
              find.descendant(
                of: find.byKey(const Key('activity-filter-all')),
                matching: find.byType(TeiloInteractive),
              ),
            )
            .selected,
        isTrue,
      );
      expect(find.text('LISBON WEEKEND'), findsNothing);
      expect(find.text('TOKYO 2027'), findsWidgets);
      expect(find.text('Kenji added Ryokan deposit'), findsOneWidget);
    });

    testWidgets('pending dot restarts after reduced motion is disabled', (
      tester,
    ) async {
      final row = _goldenPendingRow();
      Widget host({required bool reducedMotion}) {
        return TeiloTestHost(
          reducedMotion: reducedMotion,
          child: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 390,
                child: ActivityRow(row: row, onTap: () {}),
              ),
            ),
          ),
        );
      }

      final fadeFinder = find.descendant(
        of: find.byType(SettlementPendingDot),
        matching: find.byType(FadeTransition),
      );

      await tester.pumpWidget(host(reducedMotion: false));
      await tester.pump();
      expect(find.byType(SettlementPendingDot), findsOneWidget);
      expect(fadeFinder, findsOneWidget);
      final firstBefore = tester
          .widget<FadeTransition>(fadeFinder)
          .opacity
          .value;
      await tester.pump(const Duration(milliseconds: 200));
      final firstAfter = tester
          .widget<FadeTransition>(fadeFinder)
          .opacity
          .value;
      expect(firstAfter, isNot(closeTo(firstBefore, 0.0001)));

      await tester.pumpWidget(host(reducedMotion: true));
      await tester.pump();
      expect(fadeFinder, findsNothing);

      await tester.pumpWidget(host(reducedMotion: false));
      await tester.pump();
      expect(fadeFinder, findsOneWidget);
      final restartedBefore = tester
          .widget<FadeTransition>(fadeFinder)
          .opacity
          .value;
      await tester.pump(const Duration(milliseconds: 200));
      final restartedAfter = tester
          .widget<FadeTransition>(fadeFinder)
          .opacity
          .value;
      expect(restartedAfter, isNot(closeTo(restartedBefore, 0.0001)));
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  group('Activity navigation', () {
    testWidgets(
      'row taps push expense, payments and group detail routes and left '
      'groups never appear',
      (tester) async {
        final db = openGroupsTestDb();
        await seedRichActivityFixture(db);
        final harness = await pumpTeiloRouter(
          tester,
          authState: const AuthState.signedIn('user-1'),
          bootState: const BootState.readyAuthenticated(testAuthUser),
          database: db,
          reducedMotion: true,
          extraOverrides: <Override>[
            syncApiClientProvider.overrideWithValue(ScriptedActivityApi()),
          ],
        );
        harness.router.go('/activity');
        await tester.pumpAndSettle();
        expect(harness.path, '/activity');
        expect(find.byType(ActivityScreen), findsOneWidget);
        expect(
          find.byKey(const Key('activity-row-a-left-group')),
          findsNothing,
        );
        expect(find.textContaining('Tapas at El Born'), findsNothing);

        await tester.tap(find.byKey(const Key('activity-row-a-added')));
        await tester.pumpAndSettle();
        expect(harness.path, '/groups/g-eur/expenses/e-dinner');
        expect(find.byType(ExpenseDetailScreen), findsOneWidget);

        harness.router.pop();
        await tester.pumpAndSettle();
        expect(harness.path, '/activity');
        expect(find.byType(ActivityScreen), findsOneWidget);

        await tester.tap(find.byKey(const Key('activity-row-a-settlement-in')));
        await tester.pumpAndSettle();
        expect(harness.path, '/groups/g-eur/payments');
        expect(find.byType(GroupDetailScreen), findsOneWidget);

        harness.router.pop();
        await tester.pumpAndSettle();
        expect(harness.path, '/activity');

        await tester.tap(find.byKey(const Key('activity-row-a-joined')));
        await tester.pumpAndSettle();
        expect(harness.path, '/groups/g-eur');
        expect(find.byType(GroupDetailScreen), findsOneWidget);
      },
    );
  });

  group('Activity goldens', () {
    const platforms = <TargetPlatform>[
      TargetPlatform.iOS,
      TargetPlatform.android,
    ];

    Future<void> revealPager(
      WidgetTester tester, {
      required bool settle,
    }) async {
      final scrollable = tester.state<ScrollableState>(
        find.descendant(
          of: find.byKey(const Key('activity-scroll')),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Scrollable &&
                widget.axisDirection == AxisDirection.down,
          ),
        ),
      );
      scrollable.position.jumpTo(scrollable.position.maxScrollExtent);
      await tester.pump();
      if (settle) {
        await tester.pumpAndSettle();
        final error = find.byKey(const Key('activity-pager-error'));
        if (error.evaluate().isNotEmpty) {
          await tester.ensureVisible(error);
          await tester.pumpAndSettle();
        }
      } else {
        await tester.pump();
        scrollable.position.jumpTo(scrollable.position.maxScrollExtent);
        await tester.pump();
      }
    }

    goldenTest(
      'activity_content',
      (context) => _goldenHost(
        feeds: <String?, ActivityFeedData>{null: _goldenContentData()},
        pagers: <String, ActivityPager>{'': _noopPager()},
      ),
      platforms: platforms,
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) async {
        await tester.pumpAndSettle();
      },
    );

    goldenTest(
      'activity_content_scale200',
      (context) => _goldenHost(
        feeds: <String?, ActivityFeedData>{null: _goldenContentData()},
        pagers: <String, ActivityPager>{'': _noopPager()},
      ),
      platforms: platforms,
      textScale: 2,
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) async {
        await tester.pumpAndSettle();
      },
    );

    goldenTest(
      'activity_filter',
      (context) => _goldenHost(
        feeds: <String?, ActivityFeedData>{
          null: _goldenContentData(),
          'g-eur': _goldenFilterData(),
        },
        pagers: <String, ActivityPager>{
          '': _noopPager(),
          'g-eur': _noopPager(),
        },
      ),
      platforms: platforms,
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) async {
        await tester.tap(find.byKey(const Key('activity-filter-g-eur')));
        await tester.pumpAndSettle();
      },
    );

    goldenTest(
      'activity_empty',
      (context) => _goldenHost(
        feeds: <String?, ActivityFeedData>{
          null: const ActivityFeedData(
            groups: <ActivityGroupFilterData>[],
            sections: <ActivityDaySectionData>[],
            hasAnyEvents: false,
          ),
        },
        pagers: <String, ActivityPager>{'': _noopPager()},
      ),
      platforms: platforms,
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) async {
        await tester.pumpAndSettle();
      },
    );

    goldenTest(
      'activity_loading',
      (context) {
        final completer = Completer<api.ActivityListResponse>();
        final pager = ActivityPager(fetchPage: (_) => completer.future);
        addTearDown(() {
          pager.dispose();
          if (!completer.isCompleted) {
            completer.complete(
              const api.ActivityListResponse(
                items: <api.Activity>[],
                nextBefore: null,
              ),
            );
          }
        });
        return _goldenHost(
          feeds: <String?, ActivityFeedData>{null: _goldenContentData()},
          pagers: <String, ActivityPager>{'': pager},
        );
      },
      platforms: platforms,
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) async {
        await revealPager(tester, settle: false);
      },
    );

    goldenTest(
      'activity_error',
      (context) {
        final pager = ActivityPager(
          fetchPage: (_) async => throw const NetworkFailure(),
        );
        addTearDown(pager.dispose);
        return _goldenHost(
          feeds: <String?, ActivityFeedData>{null: _goldenContentData()},
          pagers: <String, ActivityPager>{'': pager},
        );
      },
      platforms: platforms,
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) async {
        await revealPager(tester, settle: true);
      },
    );

    goldenTest(
      'activity_no_events_filter',
      (context) => _goldenHost(
        feeds: <String?, ActivityFeedData>{
          null: _goldenContentData(),
          'g-jpy': _goldenNoEventsFilterData(),
        },
        pagers: <String, ActivityPager>{
          '': _noopPager(),
          'g-jpy': _noopPager(),
        },
      ),
      platforms: platforms,
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) async {
        await tester.tap(find.byKey(const Key('activity-filter-g-jpy')));
        await tester.pumpAndSettle();
      },
    );

    goldenTest(
      'activity_pending',
      (context) => _goldenHost(
        feeds: <String?, ActivityFeedData>{null: _goldenPendingData()},
        pagers: <String, ActivityPager>{'': _noopPager()},
      ),
      platforms: platforms,
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) async {
        await tester.pumpAndSettle();
      },
    );

    goldenTest(
      'activity_offline',
      (context) => _goldenHost(
        feeds: <String?, ActivityFeedData>{null: _goldenOfflineData()},
        pagers: <String, ActivityPager>{'': _noopPager()},
        syncState: const SyncState(status: SyncStatus.offline()),
      ),
      platforms: platforms,
      reducedMotion: true,
      phases: const <double>[0],
      phaseAction: (tester, phase) async {
        await tester.pumpAndSettle();
      },
    );
  });
}
