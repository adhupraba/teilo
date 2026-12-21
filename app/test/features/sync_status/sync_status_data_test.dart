import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/sync/outbox.dart';
import 'package:teilo/features/sync_status/presentation/sync_status_sheet.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

import '../../core/database/database_test_utils.dart';
import '../groups/groups_test_helpers.dart';

void main() {
  final l10n = lookupAppLocalizations(const Locale('en'));

  group('resolvePendingOutboxItems', () {
    test('resolves expense titles, settlement names, group and kind meta in '
        'localSeq order', () async {
      final db = openTestDatabase();
      addTearDown(db.close);
      await seedProfile(db, id: 'user-1', displayName: 'Alice');
      await seedProfile(db, id: 'bob', displayName: 'Bob');
      await seedGroup(db, id: 'g1', name: 'Lisbon Weekend');
      await seedMember(db, groupId: 'g1', userId: 'user-1', role: 'owner');
      await seedMember(db, groupId: 'g1', userId: 'bob');
      await seedExpense(
        db,
        id: 'e1',
        groupId: 'g1',
        description: 'Dinner at Time Out Market',
        amountMinor: 4500,
        payers: const <String, int>{'user-1': 4500},
        splits: const <String, int>{'user-1': 2250, 'bob': 2250},
      );
      await seedSettlement(
        db,
        id: 's1',
        groupId: 'g1',
        fromUserId: 'user-1',
        toUserId: 'bob',
        amountMinor: 2250,
      );
      await db.outboxDao.upsert(
        scopeKey: OutboxScopeKeys.settlement('g1', 's1'),
        entityType: OutboxEntityTypes.settlement,
        entityId: 's1',
        groupId: 'g1',
        op: OutboxOps.create,
        payload: '{}',
      );
      await db.outboxDao.upsert(
        scopeKey: OutboxScopeKeys.expense('g1', 'e1'),
        entityType: OutboxEntityTypes.expense,
        entityId: 'e1',
        groupId: 'g1',
        op: OutboxOps.update,
        payload: '{}',
      );

      final items = resolvePendingOutboxItems(
        l10n: l10n,
        outbox: await db.outboxDao.getAll(),
        expenses: await db.select(db.expenses).get(),
        settlements: await db.select(db.settlements).get(),
        groups: await db.select(db.groups).get(),
        profiles: await db.select(db.profiles).get(),
        comments: await db.select(db.comments).get(),
      );

      expect(items, hasLength(2));
      expect(items.first.localSeq, lessThan(items.last.localSeq));
      expect(
        items.map((item) => (item.label, item.meta, item.isPayment)).toList(),
        <(String, String, bool)>[
          ('Alice → Bob', 'Lisbon Weekend · Payment', true),
          ('Dinner at Time Out Market', 'Lisbon Weekend · Edit', false),
        ],
      );
    });

    test(
      'resolves comment, group_member and profile rows with fallbacks',
      () async {
        final db = openTestDatabase();
        addTearDown(db.close);
        await seedProfile(db, id: 'user-1', displayName: 'Alice');
        await seedProfile(db, id: 'bob', displayName: 'Bob');
        await seedGroup(db, id: 'g1', name: 'Lisbon Weekend');
        await seedExpense(
          db,
          id: 'e1',
          groupId: 'g1',
          description: 'Dinner at Time Out Market',
          amountMinor: 4500,
          payers: const <String, int>{'user-1': 4500},
          splits: const <String, int>{'user-1': 4500},
        );
        await db.commentsDao.upsertComment(
          CommentsCompanion.insert(
            id: 'c1',
            groupId: 'g1',
            expenseId: 'e1',
            authorId: 'user-1',
            body: 'Same table on Sunday?',
            serverVersion: 1,
            createdAt: DateTime.utc(2026, 12, 19),
            updatedAt: DateTime.utc(2026, 12, 19),
          ),
        );
        await db.outboxDao.upsert(
          scopeKey: OutboxScopeKeys.comment('g1', 'c1'),
          entityType: OutboxEntityTypes.comment,
          entityId: 'c1',
          groupId: 'g1',
          op: OutboxOps.create,
          payload: '{}',
        );
        await db.outboxDao.upsert(
          scopeKey: OutboxScopeKeys.groupMemberAdd('g1', 'bob'),
          entityType: OutboxEntityTypes.groupMember,
          entityId: 'bob',
          groupId: 'g1',
          op: OutboxOps.create,
          payload: '{}',
        );
        await db.outboxDao.upsert(
          scopeKey: OutboxScopeKeys.profile('user-1'),
          entityType: OutboxEntityTypes.profile,
          entityId: 'user-1',
          op: OutboxOps.update,
          payload: '{}',
        );

        final items = resolvePendingOutboxItems(
          l10n: l10n,
          outbox: await db.outboxDao.getAll(),
          expenses: await db.select(db.expenses).get(),
          settlements: await db.select(db.settlements).get(),
          groups: await db.select(db.groups).get(),
          profiles: await db.select(db.profiles).get(),
          comments: await db.select(db.comments).get(),
        );

        expect(items, hasLength(3));
        expect(items[0].label, 'Dinner at Time Out Market');
        expect(items[0].meta, 'Lisbon Weekend · Edit');
        expect(items[1].label, 'Bob');
        expect(items[1].meta, 'Lisbon Weekend · Edit');
        expect(items[2].label, 'Alice');
        expect(items[2].meta, 'Edit');
        expect(items[2].isPayment, isFalse);
      },
    );
  });

  group('formatLastSyncedLabel', () {
    final now = DateTime(2026, 12, 19, 12);

    test('formats just now, minutes, hours and never synced', () {
      expect(
        formatLastSyncedLabel(
          l10n,
          lastSyncedAt: DateTime(2026, 12, 19, 11, 59, 30),
          now: now,
        ),
        'Sat 19 Dec · just now',
      );
      expect(
        formatLastSyncedLabel(
          l10n,
          lastSyncedAt: DateTime(2026, 12, 19, 11, 55),
          now: now,
        ),
        'Sat 19 Dec · 5 min ago',
      );
      expect(
        formatLastSyncedLabel(
          l10n,
          lastSyncedAt: DateTime(2026, 12, 19, 10),
          now: now,
        ),
        'Sat 19 Dec · 2 hours ago',
      );
      expect(
        formatLastSyncedLabel(l10n, lastSyncedAt: null, now: now),
        'Not synced yet',
      );
    });
  });
}
