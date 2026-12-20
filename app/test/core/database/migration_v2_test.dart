import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teilo/core/database/app_database.dart';

import 'generated_migrations/schema.dart';

void main() {
  group('schema v2 snapshot', () {
    test(
      'v2 snapshot files exist, mirror each other and include local_invites',
      () {
        final v1 = File('drift_schemas/app_database/drift_schema_v1.json');
        final canonical = File(
          'drift_schemas/app_database/drift_schema_v2.json',
        );
        final mirrored = File('drift_schemas/app_database/v2/schema.json');
        expect(v1.existsSync(), isTrue);
        expect(canonical.existsSync(), isTrue);
        expect(mirrored.existsSync(), isTrue);
        expect(mirrored.readAsStringSync(), canonical.readAsStringSync());

        final json =
            jsonDecode(canonical.readAsStringSync()) as Map<String, dynamic>;
        final entities = (json['entities'] as List<dynamic>)
            .cast<Map<String, dynamic>>();
        final tables = entities
            .where((entity) => entity['type'] == 'table')
            .map(
              (entity) =>
                  (entity['data'] as Map<String, dynamic>)['name'] as String,
            )
            .toSet();
        expect(
          tables,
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

        final invitesEntity = entities.firstWhere(
          (entity) =>
              entity['type'] == 'table' &&
              (entity['data'] as Map<String, dynamic>)['name'] ==
                  'local_invites',
        );
        final columns =
            ((invitesEntity['data'] as Map<String, dynamic>)['columns']
                    as List<dynamic>)
                .cast<Map<String, dynamic>>()
                .map((column) => column['name'] as String)
                .toSet();
        expect(columns, <String>{
          'id',
          'group_id',
          'url',
          'expires_at',
          'max_uses',
          'uses',
          'created_at',
          'revoked',
        });
      },
    );
  });

  group('v1 to v2 migration', () {
    late SchemaVerifier verifier;

    setUpAll(() {
      verifier = SchemaVerifier(GeneratedHelper());
    });

    test('schema helper and constant cover versions 1 and 2', () {
      expect(GeneratedHelper.versions, const <int>[1, 2]);
      expect(appDatabaseSchemaVersion, 2);
    });

    test(
      'upgrades a v1 database to v2 and makes local_invites usable',
      () async {
        final connection = await verifier.startAt(1);
        final db = AppDatabase.forTesting(connection);
        addTearDown(db.close);

        await verifier.migrateAndValidate(db, 2);
        expect(db.schemaVersion, 2);

        final now = DateTime.utc(2026, 12, 19, 12);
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
        final row = await db.localInvitesDao.getById('inv-1');
        expect(row, isNotNull);
        expect(row!.groupId, 'g1');
        expect(row.url, 'https://teilo.example.com/join/tok');
        expect(row.maxUses, 10);
        expect(row.revoked, isFalse);

        await db.localInvitesDao.markRevoked('inv-1');
        final revoked = await db.localInvitesDao.getById('inv-1');
        expect(revoked!.revoked, isTrue);
        expect(revoked.url, isNull);
      },
    );

    test('fresh v2 database validates against the generated schema', () async {
      final connection = await verifier
          .schemaAt(2)
          .then((schema) => schema.newConnection());
      final db = AppDatabase.forTesting(connection);
      addTearDown(db.close);

      await db.validateDatabaseSchema();
      expect(db.schemaVersion, 2);
    });
  });
}
