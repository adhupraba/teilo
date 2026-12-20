import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:teilo/core/database/app_database.dart';

import '../database/database_test_utils.dart';

void main() {
  late AppDatabase db;
  final now = DateTime.utc(2026, 6, 1, 12);

  setUp(() {
    db = openTestDatabase();
  });

  tearDown(() async {
    await db.close();
  });

  Future<void> seedAllTables() async {
    await db
        .into(db.profiles)
        .insert(
          ProfilesCompanion.insert(
            id: 'user-1',
            email: 'alice@example.com',
            displayName: 'Alice',
            avatarColor: 1,
            locale: 'en',
            notificationPrefs: '{}',
            serverVersion: 1,
            updatedAt: now,
          ),
        );
    await db
        .into(db.groups)
        .insert(
          GroupsCompanion.insert(
            id: 'g1',
            name: 'Trip',
            currency: 'EUR',
            icon: 'plane',
            color: 1,
            simplifyDebts: const Value(false),
            createdBy: 'user-1',
            serverVersion: 1,
            updatedAt: now,
          ),
        );
    await db
        .into(db.groupMembers)
        .insert(
          GroupMembersCompanion.insert(
            groupId: 'g1',
            userId: 'user-1',
            role: 'owner',
            joinedAt: now,
            serverVersion: 1,
            updatedAt: now,
          ),
        );
    await db
        .into(db.expenses)
        .insert(
          ExpensesCompanion.insert(
            id: 'e1',
            groupId: 'g1',
            description: 'Dinner',
            amountMinor: 1000,
            currency: 'EUR',
            category: 'food',
            expenseDate: '2026-06-01',
            splitMode: 'equal',
            createdBy: 'user-1',
            serverVersion: 1,
            updatedAt: now,
          ),
        );
    await db
        .into(db.expensePayers)
        .insert(
          ExpensePayersCompanion.insert(
            expenseId: 'e1',
            userId: 'user-1',
            amountMinor: 1000,
          ),
        );
    await db
        .into(db.expenseSplits)
        .insert(
          ExpenseSplitsCompanion.insert(
            expenseId: 'e1',
            userId: 'user-1',
            amountMinor: 1000,
          ),
        );
    await db
        .into(db.settlements)
        .insert(
          SettlementsCompanion.insert(
            id: 's1',
            groupId: 'g1',
            fromUserId: 'user-1',
            toUserId: 'user-2',
            amountMinor: 500,
            currency: 'EUR',
            settlementDate: '2026-06-01',
            createdBy: 'user-1',
            serverVersion: 1,
            updatedAt: now,
          ),
        );
    await db
        .into(db.comments)
        .insert(
          CommentsCompanion.insert(
            id: 'c1',
            groupId: 'g1',
            expenseId: 'e1',
            authorId: 'user-1',
            body: 'Thanks',
            serverVersion: 1,
            createdAt: now,
            updatedAt: now,
          ),
        );
    await db
        .into(db.activities)
        .insert(
          ActivitiesCompanion.insert(
            id: 'a1',
            groupId: 'g1',
            type: 'expense_created',
            actorId: 'user-1',
            payload: '{}',
            createdAt: now,
          ),
        );
    await db.outboxDao.upsert(
      scopeKey: 'group:g1',
      entityType: 'group',
      entityId: 'g1',
      op: 'update',
    );
    await db.localMetaDao.set(
      LocalMetaKeys.serverUrl,
      'https://api.example.com',
    );
    await db.localMetaDao.set(LocalMetaKeys.installationId, 'install-1');
    await db.localMetaDao.set(LocalMetaKeys.userId, 'user-1');
    await db.localMetaDao.set(LocalMetaKeys.cursor, '10');
    await db.localMetaDao.set(LocalMetaKeys.bootstrapDone, 'true');
    await db.localMetaDao.set(LocalMetaKeys.resyncGroupIds, '["g1"]');
    await db.localMetaDao.set(LocalMetaKeys.lastSyncAt, '123');
    await db.localMetaDao.set(LocalMetaKeys.outboxLocalSeq, '5');
    await db.localMetaDao.set(LocalMetaKeys.pushPromptRequested, 'true');
    await db.localMetaDao.set(
      LocalMetaKeys.cachedConfigServerUrl,
      'https://api.example.com',
    );
    await db.configDao.save(json: '{"api_version":"v1"}', fetchedAt: now);
    await db.localInvitesDao.upsert(
      LocalInvitesCompanion.insert(
        id: 'inv-1',
        groupId: 'g1',
        url: const Value('https://teilo.example.com/join/tok'),
        expiresAt: now.add(const Duration(days: 7)),
        maxUses: 10,
        uses: 0,
        createdAt: now,
      ),
    );
  }

  test(
    'wipeUserData clears all user tables and outbox, preserving device meta',
    () async {
      await seedAllTables();

      await db.wipeUserData();

      expect(await db.select(db.profiles).get(), isEmpty);
      expect(await db.select(db.groups).get(), isEmpty);
      expect(await db.select(db.groupMembers).get(), isEmpty);
      expect(await db.select(db.expenses).get(), isEmpty);
      expect(await db.select(db.expensePayers).get(), isEmpty);
      expect(await db.select(db.expenseSplits).get(), isEmpty);
      expect(await db.select(db.settlements).get(), isEmpty);
      expect(await db.select(db.comments).get(), isEmpty);
      expect(await db.select(db.activities).get(), isEmpty);
      expect(await db.select(db.localInvites).get(), isEmpty);
      expect(await db.select(db.outbox).get(), isEmpty);

      final meta = await db.localMetaDao.getAll();
      expect(meta, <String, String>{
        LocalMetaKeys.serverUrl: 'https://api.example.com',
        LocalMetaKeys.installationId: 'install-1',
        LocalMetaKeys.pushPromptRequested: 'true',
        LocalMetaKeys.cachedConfigServerUrl: 'https://api.example.com',
      });
      expect(await db.configDao.get(), isNotNull);
    },
  );

  test('wipeUserData is idempotent on an empty database', () async {
    await db.wipeUserData();
    await db.wipeUserData();
    expect(await db.localMetaDao.getAll(), isEmpty);
  });
}
