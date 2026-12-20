import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teilo/core/api/api.dart';
import 'package:teilo/core/config/cached_config.dart';
import 'package:teilo/core/config/config_repository.dart';
import 'package:teilo/core/database/app_database.dart';

import '../../support/fake_clock.dart';
import '../api/test_helpers.dart';
import '../database/database_test_utils.dart';
import 'test_config_fixtures.dart';

void main() {
  late AppDatabase db;
  late TestApiAdapter adapter;
  late FakeClock clock;
  late ConfigRepository repository;

  setUp(() {
    db = openTestDatabase();
    adapter = TestApiAdapter();
    clock = FakeClock();
    final dio = Dio()..httpClientAdapter = adapter;
    repository = ConfigRepository(
      configDao: db.configDao,
      localMetaDao: db.localMetaDao,
      dio: dio,
      clock: clock,
    );
  });

  tearDown(() async {
    await db.close();
  });

  group('normalizeServerUrl', () {
    test('normalizes scheme, host, default port and trailing slashes', () {
      expect(
        normalizeServerUrl(Uri.parse('HTTPS://API.Example.COM:443/')),
        'https://api.example.com',
      );
      expect(
        normalizeServerUrl(Uri.parse('https://api.example.com/')),
        'https://api.example.com',
      );
      expect(
        normalizeServerUrl(Uri.parse('http://localhost:8080/')),
        'http://localhost:8080',
      );
      expect(
        normalizeServerUrl(Uri.parse('http://localhost:80')),
        'http://localhost',
      );
      expect(
        normalizeServerUrl(Uri.parse('https://api.example.com/prefix/')),
        'https://api.example.com/prefix',
      );
    });

    test('rejects unsupported schemes, missing host and query data', () {
      for (final raw in <String>[
        'ftp://api.example.com',
        'https:///path',
        'https://api.example.com/?x=1',
        'https://api.example.com/#frag',
        'https://user:pass@api.example.com',
      ]) {
        expect(
          () => normalizeServerUrl(Uri.parse(raw)),
          throwsFormatException,
          reason: raw,
        );
      }
    });

    test('allows cleartext http only for loopback hosts', () {
      expect(
        normalizeServerUrl(Uri.parse('HTTP://LOCALHOST:8080/')),
        'http://localhost:8080',
      );
      expect(
        normalizeServerUrl(Uri.parse('http://127.0.0.1:8080/')),
        'http://127.0.0.1:8080',
      );
      expect(
        normalizeServerUrl(Uri.parse('http://[::1]:8080/')),
        'http://[::1]:8080',
      );
      for (final raw in <String>[
        'http://example.com',
        'http://api.teilo.app',
        'http://192.168.1.5:8080',
        'http://localhost.example.com',
      ]) {
        expect(
          () => normalizeServerUrl(Uri.parse(raw)),
          throwsFormatException,
          reason: raw,
        );
      }
    });

    test('rejects cleartext non-loopback auth URL in server config', () {
      expect(
        () => ServerConfig.fromJson(
          validConfigJson(authUrl: 'http://example.com'),
        ),
        throwsA(isA<InvalidConfigException>()),
      );
      final config = ServerConfig.fromJson(
        validConfigJson(authUrl: 'http://localhost:54321/'),
      );
      expect(config.authUrl, Uri.parse('http://localhost:54321'));
    });
  });

  group('ConfigRepository', () {
    test('fetches /v1/config without auth and parses limits', () async {
      adapter.enqueueJson(validConfigJson());

      final config = await repository.fetchConfig(
        Uri.parse('HTTPS://API.Example.COM:443/'),
      );

      expect(config.apiVersion, 'v1');
      expect(config.authUrl, Uri.parse('https://auth.example.com'));
      expect(config.authUrl.toString(), 'https://auth.example.com');
      expect(config.publishableKey, 'sb_publishable_placeholder');
      expect(config.limits.maxGroupMembers, 64);
      expect(config.limits.maxNameLength, 80);
      expect(config.limits.maxDescriptionLength, 200);
      expect(config.limits.maxNotesLength, 2000);
      expect(config.limits.maxCommentLength, 2000);
      expect(config.limits.maxSettlementNoteLength, 200);
      expect(config.limits.maxExpenseAmountMinor, 999999999999);
      expect(config.limits.inviteDefaultExpiryDays, 7);
      expect(config.limits.inviteMaxUses, 10);
      expect(config.stale, isFalse);

      final request = adapter.requests.single;
      expect(request.method, 'GET');
      expect(request.uri, 'https://api.example.com/v1/config');
      expect(request.header('Authorization'), isNull);

      final cached = await db.configDao.get();
      expect(cached, isNotNull);
      expect(jsonDecode(cached!.json), validConfigJson());
      expect(cached.fetchedAt.toUtc(), clock.now());
      expect(
        await db.localMetaDao.get(LocalMetaKeys.cachedConfigServerUrl),
        'https://api.example.com',
      );
    });

    test('falls back to matching cached config on network failure', () async {
      adapter.enqueueJson(validConfigJson());
      await repository.fetchConfig(Uri.parse(apiBaseUrl));

      adapter.enqueueThrow(DioExceptionType.connectionError);
      final config = await repository.fetchConfig(Uri.parse('$apiBaseUrl/'));

      expect(config.apiVersion, 'v1');
      expect(config.authUrl, Uri.parse('https://auth.example.com'));
      expect(config.authUrl.toString(), 'https://auth.example.com');
      expect(config.stale, isTrue);
    });

    test('falls back to cached config on server failure too', () async {
      adapter.enqueueJson(validConfigJson());
      await repository.fetchConfig(Uri.parse(apiBaseUrl));

      adapter.enqueueProblem(<String, dynamic>{
        'type': 'https://teilo.app/problems/internal_error',
        'title': 'Internal error',
        'status': 500,
        'code': 'internal_error',
      });
      final config = await repository.fetchConfig(Uri.parse(apiBaseUrl));

      expect(config.stale, isTrue);
    });

    test(
      'ignores cached config for a different normalized server URL',
      () async {
        adapter.enqueueJson(validConfigJson());
        await repository.fetchConfig(Uri.parse(apiBaseUrl));

        adapter.enqueueThrow(DioExceptionType.connectionError);
        await expectLater(
          repository.fetchConfig(Uri.parse(otherApiBaseUrl)),
          throwsA(isA<NetworkFailure>()),
        );
      },
    );

    test('throws failure when offline with no cached config', () async {
      adapter.enqueueThrow(DioExceptionType.connectionError);

      await expectLater(
        repository.fetchConfig(Uri.parse(apiBaseUrl)),
        throwsA(isA<NetworkFailure>()),
      );
    });

    test(
      'throws InvalidConfigException for wrong api version or provider',
      () async {
        adapter.enqueueJson(validConfigJson(apiVersion: 'v2'));
        await expectLater(
          repository.fetchConfig(Uri.parse(apiBaseUrl)),
          throwsA(isA<InvalidConfigException>()),
        );

        adapter.enqueueJson(validConfigJson(provider: 'oidc'));
        await expectLater(
          repository.fetchConfig(Uri.parse(apiBaseUrl)),
          throwsA(isA<InvalidConfigException>()),
        );

        expect(await db.configDao.get(), isNull);
      },
    );

    test(
      'throws InvalidConfigException for bad auth URL, key or limits',
      () async {
        for (final body in <Map<String, dynamic>>[
          validConfigJson(authUrl: ''),
          validConfigJson(authUrl: 'not-a-url'),
          validConfigJson(publishableKey: ''),
          validConfigJson(
            limits: <String, dynamic>{
              ...validConfigJson()['limits']! as Map<String, dynamic>,
              'max_group_members': 0,
            },
          ),
          validConfigJson(
            limits: <String, dynamic>{
              ...validConfigJson()['limits']! as Map<String, dynamic>,
            }..remove('invite_max_uses'),
          ),
          validConfigJson(
            limits: <String, dynamic>{
              ...validConfigJson()['limits']! as Map<String, dynamic>,
              'max_name_length': '80',
            },
          ),
        ]) {
          adapter.enqueueJson(body);
          await expectLater(
            repository.fetchConfig(Uri.parse(apiBaseUrl)),
            throwsA(isA<InvalidConfigException>()),
            reason: body.toString(),
          );
        }
        expect(await db.configDao.get(), isNull);
      },
    );

    test('does not silently use stale cache when config is invalid', () async {
      adapter.enqueueJson(validConfigJson());
      await repository.fetchConfig(Uri.parse(apiBaseUrl));

      adapter.enqueueJson(validConfigJson(apiVersion: 'v2'));
      await expectLater(
        repository.fetchConfig(Uri.parse(apiBaseUrl)),
        throwsA(isA<InvalidConfigException>()),
      );
    });

    test('fetching a new server overwrites cache and key', () async {
      adapter
        ..enqueueJson(validConfigJson())
        ..enqueueJson(
          validConfigJson(
            authUrl: 'https://auth.other.example.com',
            publishableKey: 'key-other',
          ),
        );

      await repository.fetchConfig(Uri.parse(apiBaseUrl));
      final other = await repository.fetchConfig(Uri.parse(otherApiBaseUrl));

      expect(other.authUrl, Uri.parse('https://auth.other.example.com'));
      expect(
        await db.localMetaDao.get(LocalMetaKeys.cachedConfigServerUrl),
        otherApiBaseUrl,
      );
      final cached = await db.configDao.get();
      expect(
        (jsonDecode(cached!.json) as Map<String, dynamic>)['auth'],
        containsPair('publishable_key', 'key-other'),
      );
    });

    test('clearCache removes cached config and server key', () async {
      adapter.enqueueJson(validConfigJson());
      await repository.fetchConfig(Uri.parse(apiBaseUrl));

      await repository.clearCache();

      expect(await db.configDao.get(), isNull);
      expect(
        await db.localMetaDao.get(LocalMetaKeys.cachedConfigServerUrl),
        isNull,
      );
    });

    test(
      'error messages never contain emails, tokens or server URLs',
      () async {
        adapter.enqueueJson(validConfigJson(publishableKey: 'secret-token'));
        await repository.fetchConfig(Uri.parse(apiBaseUrl));

        adapter.enqueueJson(validConfigJson(provider: 'bad-provider'));
        try {
          await repository.fetchConfig(Uri.parse(apiBaseUrl));
          fail('expected failure');
        } on InvalidConfigException catch (error) {
          expect(error.toString(), isNot(contains('example.com')));
          expect(error.toString(), isNot(contains('secret-token')));
          expect(error.message, isNot(contains('example.com')));
        }
      },
    );
  });
}
