import 'package:flutter_test/flutter_test.dart';
import 'package:teilo/core/database/app_database.dart';

import 'database_test_utils.dart';

void main() {
  late AppDatabase db;
  final now = DateTime.utc(2026, 6, 1, 12);

  setUp(() {
    db = openTestDatabase();
  });

  tearDown(() async {
    await db.close();
  });

  group('LocalMetaKeys', () {
    test('uses the normative persisted key names', () {
      expect(LocalMetaKeys.cursor, 'cursor');
      expect(LocalMetaKeys.serverUrl, 'server_url');
      expect(LocalMetaKeys.installationId, 'installation_id');
      expect(LocalMetaKeys.userId, 'user_id');
      expect(LocalMetaKeys.lastSyncAt, 'last_sync_at');
      expect(LocalMetaKeys.pushPromptRequested, 'push_prompt_requested');
      expect(LocalMetaKeys.bootstrapDone, 'bootstrap_done');
      expect(LocalMetaKeys.outboxLocalSeq, 'outbox_local_seq');
      expect(LocalMetaKeys.resyncGroupIds, 'resync_group_ids');
    });
  });

  group('LocalMetaDao', () {
    test('sets, reads, updates and removes values', () async {
      expect(await db.localMetaDao.get(LocalMetaKeys.cursor), isNull);
      await db.localMetaDao.set(LocalMetaKeys.cursor, '10');
      expect(await db.localMetaDao.get(LocalMetaKeys.cursor), '10');
      await db.localMetaDao.set(LocalMetaKeys.cursor, '11');
      expect(await db.localMetaDao.get(LocalMetaKeys.cursor), '11');
      expect(await db.localMetaDao.getAll(), <String, String>{'cursor': '11'});
      await db.localMetaDao.remove(LocalMetaKeys.cursor);
      expect(await db.localMetaDao.get(LocalMetaKeys.cursor), isNull);
    });

    test('watchValue and watchAll emit changes', () async {
      final watch = db.localMetaDao
          .watchValue(LocalMetaKeys.serverUrl)
          .firstWhere((value) => value == 'https://api.example.com');
      await db.localMetaDao.set(
        LocalMetaKeys.serverUrl,
        'https://api.example.com',
      );
      expect(await watch, 'https://api.example.com');

      final all = db.localMetaDao.watchAll().firstWhere(
        (values) =>
            values[LocalMetaKeys.serverUrl] == 'https://api.example.com',
      );
      expect(await all, contains(LocalMetaKeys.serverUrl));
    });

    test('nextOutboxLocalSeq increments a single global counter', () async {
      expect(await db.localMetaDao.nextOutboxLocalSeq(), 1);
      expect(await db.localMetaDao.nextOutboxLocalSeq(), 2);
      expect(await db.localMetaDao.get(LocalMetaKeys.outboxLocalSeq), '2');
      expect(await db.localMetaDao.nextOutboxLocalSeq(), 3);
    });

    test('reads and writes integer and boolean helpers', () async {
      await db.localMetaDao.setInt(LocalMetaKeys.lastSyncAt, 12345);
      expect(await db.localMetaDao.getInt(LocalMetaKeys.lastSyncAt), 12345);
      expect(await db.localMetaDao.getInt('missing'), isNull);
      await db.localMetaDao.set(LocalMetaKeys.pushPromptRequested, 'false');
      expect(
        await db.localMetaDao.get(LocalMetaKeys.pushPromptRequested),
        'false',
      );
    });
  });

  group('ConfigDao', () {
    test('stores a singleton cached config and clears it', () async {
      expect(await db.configDao.get(), isNull);
      await db.configDao.save(json: '{"api_version":"v1"}', fetchedAt: now);
      final saved = await db.configDao.get();
      expect(saved, isNotNull);
      expect(saved!.id, 1);
      expect(saved.json, '{"api_version":"v1"}');
      expect(saved.fetchedAt.toUtc(), now);

      await db.configDao.save(
        json: '{"api_version":"v1","limit":1}',
        fetchedAt: now,
      );
      expect(await db.select(db.cachedConfig).get(), hasLength(1));
      expect(
        (await db.configDao.get())!.json,
        '{"api_version":"v1","limit":1}',
      );

      await db.configDao.clear();
      expect(await db.configDao.get(), isNull);
    });

    test('watch emits config changes', () async {
      final watch = db.configDao.watch().firstWhere((config) => config != null);
      await db.configDao.save(json: '{}', fetchedAt: now);
      final config = await watch;
      expect(config!.json, '{}');
    });
  });
}
