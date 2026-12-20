import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:teilo/core/database/app_database.dart';

import 'database_test_utils.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = openTestDatabase();
  });

  tearDown(() async {
    await db.close();
  });

  test('opens with schema version 2 and foreign keys enabled', () async {
    expect(db.schemaVersion, 2);
    final fk = await db.customSelect('PRAGMA foreign_keys').getSingle();
    expect(fk.data.values.first, 1);

    final tables = await db
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type = 'table' "
          "AND name NOT LIKE 'sqlite_%'",
        )
        .get();
    final names = tables.map((row) => row.read<String>('name')).toSet();
    expect(
      names,
      containsAll(<String>[
        'profiles',
        'groups',
        'group_members',
        'expenses',
        'expense_payers',
        'expense_splits',
        'settlements',
        'comments',
        'activities',
        'outbox',
        'local_meta',
        'cached_config',
        'local_invites',
      ]),
    );

    final indexes = await db
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type = 'index' "
          "AND tbl_name = 'outbox'",
        )
        .get();
    expect(indexes, isNotEmpty);
  });

  test('stores and reloads every synced entity table', () async {
    final now = DateTime.utc(2026, 6, 1, 10);
    await db
        .into(db.profiles)
        .insert(
          ProfilesCompanion.insert(
            id: 'u1',
            email: 'u1@example.com',
            displayName: 'Ada',
            avatarColor: 3,
            locale: 'en',
            notificationPrefs: '{"push":true}',
            serverVersion: 2,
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
            color: 4,
            simplifyDebts: const Value(true),
            createdBy: 'u1',
            serverVersion: 1,
            updatedAt: now,
          ),
        );
    await db
        .into(db.groupMembers)
        .insert(
          GroupMembersCompanion.insert(
            groupId: 'g1',
            userId: 'u1',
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
            amountMinor: 4500,
            currency: 'EUR',
            category: 'food',
            expenseDate: '2026-06-01',
            splitMode: 'equal',
            createdBy: 'u1',
            serverVersion: 1,
            updatedAt: now,
          ),
        );
    await db
        .into(db.expensePayers)
        .insert(
          const ExpensePayersCompanion(
            expenseId: Value('e1'),
            userId: Value('u1'),
            amountMinor: Value(4500),
          ),
        );
    await db
        .into(db.expenseSplits)
        .insert(
          const ExpenseSplitsCompanion(
            expenseId: Value('e1'),
            userId: Value('u1'),
            amountMinor: Value(2250),
            inputValue: Value(1),
          ),
        );
    await db
        .into(db.settlements)
        .insert(
          SettlementsCompanion.insert(
            id: 's1',
            groupId: 'g1',
            fromUserId: 'u2',
            toUserId: 'u1',
            amountMinor: 500,
            currency: 'EUR',
            settlementDate: '2026-06-01',
            createdBy: 'u2',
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
            authorId: 'u1',
            body: 'Thanks!',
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
            actorId: 'u1',
            expenseId: const Value('e1'),
            payload: '{}',
            createdAt: now,
          ),
        );
    await db
        .into(db.localMeta)
        .insert(
          const LocalMetaCompanion(key: Value('cursor'), value: Value('42')),
        );
    await db
        .into(db.cachedConfig)
        .insert(CachedConfigCompanion.insert(json: '{}', fetchedAt: now));

    expect((await db.select(db.profiles).getSingle()).email, 'u1@example.com');
    expect((await db.select(db.groups).getSingle()).simplifyDebts, isTrue);
    expect((await db.select(db.groupMembers).getSingle()).leftAt, isNull);
    expect((await db.select(db.expenses).getSingle()).notes, isNull);
    expect((await db.select(db.expensePayers).getSingle()).amountMinor, 4500);
    expect((await db.select(db.expenseSplits).getSingle()).inputValue, 1);
    expect((await db.select(db.settlements).getSingle()).note, isNull);
    expect((await db.select(db.comments).getSingle()).body, 'Thanks!');
    expect((await db.select(db.activities).getSingle()).settlementId, isNull);
    expect((await db.select(db.localMeta).getSingle()).value, '42');
    final config = await db.select(db.cachedConfig).getSingle();
    expect(config.id, 1);
    expect(config.json, '{}');
  });

  test('composite primary keys reject duplicate rows', () async {
    final now = DateTime.utc(2026, 6);
    await db
        .into(db.groupMembers)
        .insert(
          GroupMembersCompanion.insert(
            groupId: 'g1',
            userId: 'u1',
            role: 'owner',
            joinedAt: now,
            serverVersion: 1,
            updatedAt: now,
          ),
        );
    expect(
      () => db
          .into(db.groupMembers)
          .insert(
            GroupMembersCompanion.insert(
              groupId: 'g1',
              userId: 'u1',
              role: 'member',
              joinedAt: now,
              serverVersion: 2,
              updatedAt: now,
            ),
          ),
      throwsA(isA<Exception>()),
    );

    await db
        .into(db.expenses)
        .insert(
          ExpensesCompanion.insert(
            id: 'e1',
            groupId: 'g1',
            description: 'Dinner',
            amountMinor: 100,
            currency: 'EUR',
            category: 'food',
            expenseDate: '2026-06-01',
            splitMode: 'equal',
            createdBy: 'u1',
            serverVersion: 1,
            updatedAt: now,
          ),
        );
    await db
        .into(db.expensePayers)
        .insert(
          const ExpensePayersCompanion(
            expenseId: Value('e1'),
            userId: Value('u1'),
            amountMinor: Value(100),
          ),
        );
    expect(
      () => db
          .into(db.expensePayers)
          .insert(
            const ExpensePayersCompanion(
              expenseId: Value('e1'),
              userId: Value('u1'),
              amountMinor: Value(50),
            ),
          ),
      throwsA(isA<Exception>()),
    );

    await db
        .into(db.expenseSplits)
        .insert(
          const ExpenseSplitsCompanion(
            expenseId: Value('e1'),
            userId: Value('u1'),
            amountMinor: Value(100),
          ),
        );
    expect(
      () => db
          .into(db.expenseSplits)
          .insert(
            const ExpenseSplitsCompanion(
              expenseId: Value('e1'),
              userId: Value('u1'),
              amountMinor: Value(50),
            ),
          ),
      throwsA(isA<Exception>()),
    );
  });

  test('writeSyncEntities runs atomically and rolls back on failure', () async {
    final now = DateTime.utc(2026, 6);
    await expectLater(
      db.writeSyncEntities((database) async {
        await database
            .into(database.groups)
            .insert(
              GroupsCompanion.insert(
                id: 'g1',
                name: 'Trip',
                currency: 'EUR',
                icon: 'plane',
                color: 4,
                simplifyDebts: const Value(false),
                createdBy: 'u1',
                serverVersion: 1,
                updatedAt: now,
              ),
            );
        throw StateError('boom');
      }),
      throwsStateError,
    );

    expect(await db.select(db.groups).get(), isEmpty);
  });
}
