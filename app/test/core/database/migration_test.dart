import 'dart:convert';
import 'dart:io';

import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teilo/core/database/app_database.dart';

import 'generated_migrations/schema.dart';

void main() {
  group('schema snapshot', () {
    test('drift schema v1 snapshot is committed in both layouts', () {
      final canonical = File('drift_schemas/app_database/drift_schema_v1.json');
      final mirrored = File('drift_schemas/app_database/v1/schema.json');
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
        ]),
      );
      expect(entities.where((entity) => entity['type'] == 'index'), isNotEmpty);
    });
  });

  group('migrations', () {
    late SchemaVerifier verifier;

    setUpAll(() {
      verifier = SchemaVerifier(GeneratedHelper());
    });

    test('schema v1 snapshot matches the current database schema', () async {
      expect(GeneratedHelper.versions, const <int>[1]);
      final connection = await verifier.startAt(1);
      final db = AppDatabase.forTesting(connection);
      addTearDown(db.close);

      await verifier.migrateAndValidate(db, 1);
      expect(db.schemaVersion, 1);
    });

    test('fresh v1 database validates against the generated schema', () async {
      final db = AppDatabase.forTesting(
        await verifier.schemaAt(1).then((schema) => schema.newConnection()),
      );
      addTearDown(db.close);

      await db.validateDatabaseSchema();
      expect(db.schemaVersion, 1);
    });
  });
}
