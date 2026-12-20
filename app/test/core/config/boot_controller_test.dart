import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teilo/core/api/api.dart';
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/auth/auth_gateway.dart';
import 'package:teilo/core/auth/secure_session_store.dart';
import 'package:teilo/core/auth/supabase_auth_gateway.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/core/config/config_repository.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/database/providers.dart';

import '../../support/fake_auth_gateway.dart';
import '../../support/fake_clock.dart';
import '../../support/fake_secure_storage.dart';
import '../api/test_helpers.dart';
import '../database/database_test_utils.dart';
import 'test_config_fixtures.dart';

const AuthSession _session = AuthSession(
  userId: 'user-1',
  accessToken: 'access-token-1',
  refreshToken: 'refresh-token-1',
  email: 'alice@example.com',
);

void main() {
  late AppDatabase db;
  late TestApiAdapter adapter;
  late ConfigRepository repository;
  late SecureSessionStore store;
  late List<({String baseUrl, String installationId, String accessToken})>
  unregisters;

  setUp(() {
    db = openTestDatabase();
    adapter = TestApiAdapter();
    final dio = Dio()..httpClientAdapter = adapter;
    repository = ConfigRepository(
      configDao: db.configDao,
      localMetaDao: db.localMetaDao,
      dio: dio,
      clock: FakeClock(),
    );
    store = SecureSessionStore(storage: InMemorySecureStorage());
    unregisters =
        <({String baseUrl, String installationId, String accessToken})>[];
  });

  tearDown(() async {
    await db.close();
  });

  ProviderContainer createContainer({
    required AuthGatewayFactory gatewayFactory,
    BootstrapRunner? bootstrapRunner,
    String baseUrl = apiBaseUrl,
  }) {
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        configRepositoryProvider.overrideWithValue(repository),
        secureSessionStoreProvider.overrideWithValue(store),
        authGatewayFactoryProvider.overrideWithValue(gatewayFactory),
        apiBaseUrlProvider.overrideWithValue(baseUrl),
        deviceUnregistererProvider.overrideWithValue(({
          required baseUrl,
          required installationId,
          required accessToken,
        }) async {
          unregisters.add((
            baseUrl: baseUrl,
            installationId: installationId,
            accessToken: accessToken,
          ));
        }),
        bootstrapRunnerProvider.overrideWithValue(
          bootstrapRunner ?? () async {},
        ),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  Future<void> seedUserData() async {
    final now = DateTime.utc(2026, 6);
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
    await db.outboxDao.upsert(
      scopeKey: 'group:g1',
      entityType: 'group',
      entityId: 'g1',
      op: 'update',
    );
    await db.localMetaDao.set(LocalMetaKeys.userId, 'user-1');
    await db.localMetaDao.set(LocalMetaKeys.cursor, '10');
    await db.localMetaDao.set(LocalMetaKeys.bootstrapDone, 'true');
    await db.localMetaDao.set(LocalMetaKeys.resyncGroupIds, '["g1"]');
    await db.localMetaDao.set(LocalMetaKeys.lastSyncAt, '123');
    await db.localMetaDao.set(LocalMetaKeys.outboxLocalSeq, '5');
  }

  group('BootController boot order', () {
    test('uses saved server URL when present', () async {
      await db.localMetaDao.set(
        LocalMetaKeys.serverUrl,
        'https://saved.example.com/',
      );
      adapter.enqueueJson(
        validConfigJson(authUrl: 'https://auth.saved.example.com'),
      );
      final factory = FakeAuthGatewayFactory();
      final container = createContainer(gatewayFactory: factory);

      await container.read(bootControllerProvider.notifier).boot();

      expect(
        adapter.requests.single.uri,
        'https://saved.example.com/v1/config',
      );
      expect(factory.createdConfigs, hasLength(1));
      expect(
        factory.createdConfigs.single.authUrl,
        Uri.parse('https://auth.saved.example.com'),
      );
      expect(
        container.read(bootControllerProvider),
        const BootState.readySignedOut(),
      );
      expect(factory.active!.isDisposed, isFalse);
    });

    test('falls back to compile-time default server URL', () async {
      adapter.enqueueJson(validConfigJson());
      final factory = FakeAuthGatewayFactory();
      final container = createContainer(
        gatewayFactory: factory,
        baseUrl: 'https://default.example.com',
      );

      await container.read(bootControllerProvider.notifier).boot();

      expect(
        adapter.requests.single.uri,
        'https://default.example.com/v1/config',
      );
      expect(
        container.read(bootControllerProvider),
        const BootState.readySignedOut(),
      );
    });

    test('falls back to cached config on network failure', () async {
      adapter.enqueueJson(
        validConfigJson(
          authUrl: 'https://auth.cached.example.com',
          publishableKey: 'cached-key',
        ),
      );
      await repository.fetchConfig(Uri.parse(apiBaseUrl));
      adapter
        ..requests.clear()
        ..enqueueThrow(DioExceptionType.connectionError);
      final factory = FakeAuthGatewayFactory();
      final container = createContainer(gatewayFactory: factory);

      await container.read(bootControllerProvider.notifier).boot();

      expect(adapter.requests, hasLength(1));
      expect(factory.createdConfigs, hasLength(1));
      expect(
        factory.createdConfigs.single.authUrl,
        Uri.parse('https://auth.cached.example.com'),
      );
      expect(factory.createdConfigs.single.publishableKey, 'cached-key');
      expect(factory.createdConfigs.single.stale, isTrue);
      expect(
        container.read(bootControllerProvider),
        const BootState.readySignedOut(),
      );
    });

    test('offline with no cached config exposes serverUnreachable', () async {
      adapter.enqueueThrow(DioExceptionType.connectionError);
      final factory = FakeAuthGatewayFactory();
      var bootstrapCalls = 0;
      final container = createContainer(
        gatewayFactory: factory,
        bootstrapRunner: () async {
          bootstrapCalls++;
        },
      );

      await container.read(bootControllerProvider.notifier).boot();

      final state = container.read(bootControllerProvider);
      expect(state, isA<BootServerUnreachable>());
      expect((state as BootServerUnreachable).error, isA<NetworkFailure>());
      expect(factory.createdConfigs, isEmpty);
      expect(bootstrapCalls, 0);
    });

    test('signed-in boot awaits ensureBootstrapped before ready', () async {
      adapter.enqueueJson(validConfigJson());
      final bootstrapStarted = Completer<void>();
      final bootstrapRelease = Completer<void>();
      final order = <String>[];
      final factory = FakeAuthGatewayFactory(
        builder: (_) => FakeAuthGateway(restoredSession: _session),
      );
      final container = createContainer(
        gatewayFactory: factory,
        bootstrapRunner: () async {
          order.add('bootstrap:start');
          bootstrapStarted.complete();
          await bootstrapRelease.future;
          order.add('bootstrap:end');
        },
      );
      final controller = container.read(bootControllerProvider.notifier);

      final bootFuture = controller.boot();
      await bootstrapStarted.future;

      expect(order, ['bootstrap:start']);
      expect(container.read(bootControllerProvider), const BootState.loading());

      bootstrapRelease.complete();
      await bootFuture;

      expect(order, ['bootstrap:start', 'bootstrap:end']);
      final state = container.read(bootControllerProvider);
      expect(state, isA<BootReadyAuthenticated>());
      final user = (state as BootReadyAuthenticated).user;
      expect(user.userId, 'user-1');
      expect(user.email, 'alice@example.com');
      expect(user.displayName, 'alice');
      expect(
        container.read(authControllerProvider),
        const AuthState.signedIn('user-1'),
      );
    });

    test('signed-out boot skips bootstrap and goes readySignedOut', () async {
      adapter.enqueueJson(validConfigJson());
      var bootstrapCalls = 0;
      final factory = FakeAuthGatewayFactory();
      final container = createContainer(
        gatewayFactory: factory,
        bootstrapRunner: () async {
          bootstrapCalls++;
        },
      );

      await container.read(bootControllerProvider.notifier).boot();

      expect(bootstrapCalls, 0);
      expect(
        container.read(bootControllerProvider),
        const BootState.readySignedOut(),
      );
      expect(factory.active!.calls, contains('restoreSession'));
    });

    test(
      'interactive sign-in after signed-out boot awaits bootstrap runner',
      () async {
        adapter.enqueueJson(validConfigJson());
        final bootstrapStarted = Completer<void>();
        final bootstrapRelease = Completer<void>();
        final factory = FakeAuthGatewayFactory();
        final container = createContainer(
          gatewayFactory: factory,
          bootstrapRunner: () async {
            bootstrapStarted.complete();
            await bootstrapRelease.future;
          },
        );
        await container.read(bootControllerProvider.notifier).boot();
        expect(
          container.read(bootControllerProvider),
          const BootState.readySignedOut(),
        );

        await factory.active!.signInWithPassword(
          'demo@example.com',
          'synthetic-password',
        );
        await bootstrapStarted.future.timeout(const Duration(seconds: 2));

        expect(
          container.read(authControllerProvider),
          const AuthState.signedIn('user-1'),
        );
        expect(
          container.read(bootControllerProvider),
          const BootState.loading(),
        );

        bootstrapRelease.complete();
        for (
          var i = 0;
          i < 100 &&
              container.read(bootControllerProvider) is! BootReadyAuthenticated;
          i++
        ) {
          await pumpEventQueue();
        }
        final state = container.read(bootControllerProvider);
        expect(state, isA<BootReadyAuthenticated>());
        expect((state as BootReadyAuthenticated).user.userId, 'user-1');
      },
    );

    test(
      'interactive sign-in bootstrap failure exposes serverUnreachable',
      () async {
        adapter.enqueueJson(validConfigJson());
        final failure = StateError('bootstrap failed');
        final factory = FakeAuthGatewayFactory();
        final container = createContainer(
          gatewayFactory: factory,
          bootstrapRunner: () async => throw failure,
        );
        await container.read(bootControllerProvider.notifier).boot();
        expect(
          container.read(bootControllerProvider),
          const BootState.readySignedOut(),
        );

        await factory.active!.signInWithPassword(
          'demo@example.com',
          'synthetic-password',
        );
        for (
          var i = 0;
          i < 100 &&
              container.read(bootControllerProvider) is! BootServerUnreachable;
          i++
        ) {
          await pumpEventQueue();
        }
        final state = container.read(bootControllerProvider);
        expect(state, isA<BootServerUnreachable>());
        expect((state as BootServerUnreachable).error, same(failure));
        expect(
          container.read(authControllerProvider),
          const AuthState.signedIn('user-1'),
        );
      },
    );

    test(
      'bootstrap failure exposes serverUnreachable and does not become ready',
      () async {
        adapter.enqueueJson(validConfigJson());
        final failure = StateError('bootstrap failed');
        final factory = FakeAuthGatewayFactory(
          builder: (_) => FakeAuthGateway(restoredSession: _session),
        );
        final container = createContainer(
          gatewayFactory: factory,
          bootstrapRunner: () async => throw failure,
        );

        await container.read(bootControllerProvider.notifier).boot();

        final state = container.read(bootControllerProvider);
        expect(state, isA<BootServerUnreachable>());
        expect((state as BootServerUnreachable).error, same(failure));
      },
    );
  });

  group('Sign out', () {
    test(
      'wipes DB/outbox/session, unregisters device and preserves device meta',
      () async {
        await db.localMetaDao.set(
          LocalMetaKeys.serverUrl,
          'https://selfhosted.example.com',
        );
        await db.localMetaDao.set(LocalMetaKeys.installationId, 'install-1');
        adapter.enqueueJson(validConfigJson());
        final factory = FakeAuthGatewayFactory(
          builder: (_) => FakeAuthGateway(restoredSession: _session),
        );
        final container = createContainer(gatewayFactory: factory);
        final boot = container.read(bootControllerProvider.notifier);
        await boot.boot();
        await seedUserData();
        await store.persistSession('stored-session');
        final gateway = factory.active!;

        await boot.completeSignOut(discardPending: true);

        expect(gateway.clearLocalSessionCalls, greaterThanOrEqualTo(1));
        expect(await store.accessToken(), isNull);
        expect(await db.select(db.profiles).get(), isEmpty);
        expect(await db.select(db.groups).get(), isEmpty);
        expect(await db.outboxDao.getAll(), isEmpty);
        expect(
          await db.localMetaDao.get(LocalMetaKeys.serverUrl),
          'https://selfhosted.example.com',
        );
        expect(
          await db.localMetaDao.get(LocalMetaKeys.installationId),
          'install-1',
        );
        expect(await db.localMetaDao.get(LocalMetaKeys.userId), isNull);
        expect(await db.localMetaDao.get(LocalMetaKeys.cursor), isNull);
        expect(await db.localMetaDao.get(LocalMetaKeys.bootstrapDone), isNull);
        expect(await db.localMetaDao.get(LocalMetaKeys.resyncGroupIds), isNull);
        expect(await db.configDao.get(), isNotNull);
        expect(
          await db.localMetaDao.get(LocalMetaKeys.cachedConfigServerUrl),
          'https://selfhosted.example.com',
        );
        expect(unregisters, hasLength(1));
        expect(unregisters.single.installationId, 'install-1');
        expect(unregisters.single.accessToken, 'access-token-1');
        expect(
          container.read(bootControllerProvider),
          const BootState.readySignedOut(),
        );
        expect(
          container.read(authControllerProvider),
          const AuthState.signedOut(),
        );
      },
    );

    test(
      'completeSignOut discards pending outbox even without discardPending',
      () async {
        adapter.enqueueJson(validConfigJson());
        final factory = FakeAuthGatewayFactory(
          builder: (_) => FakeAuthGateway(restoredSession: _session),
        );
        final container = createContainer(gatewayFactory: factory);
        final boot = container.read(bootControllerProvider.notifier);
        await boot.boot();
        await seedUserData();

        await boot.completeSignOut();

        expect(await db.outboxDao.getAll(), isEmpty);
        expect(
          container.read(bootControllerProvider),
          const BootState.readySignedOut(),
        );
      },
    );

    test('device unregister failure is best effort', () async {
      adapter.enqueueJson(validConfigJson());
      final factory = FakeAuthGatewayFactory(
        builder: (_) => FakeAuthGateway(restoredSession: _session),
      );
      final container = createContainer(gatewayFactory: factory);
      final boot = container.read(bootControllerProvider.notifier);
      await boot.boot();
      await db.localMetaDao.set(LocalMetaKeys.installationId, 'install-1');

      await boot.completeSignOut(discardPending: true);
      await pumpEventQueue();

      expect(unregisters, hasLength(1));
      expect(
        container.read(bootControllerProvider),
        const BootState.readySignedOut(),
      );
    });
  });

  group('Server change', () {
    test(
      'signs out, wipes, disposes old gateway and creates new gateway',
      () async {
        await db.localMetaDao.set(LocalMetaKeys.serverUrl, apiBaseUrl);
        await db.localMetaDao.set(LocalMetaKeys.installationId, 'install-1');
        adapter.enqueueJson(validConfigJson());
        final factory = FakeAuthGatewayFactory(
          builder: (_) => FakeAuthGateway(restoredSession: _session),
        );
        final container = createContainer(gatewayFactory: factory);
        final boot = container.read(bootControllerProvider.notifier);
        await boot.boot();
        await seedUserData();
        await store.persistSession('stored-session');
        final oldGateway = factory.active!;

        adapter.enqueueJson(
          validConfigJson(
            authUrl: 'https://auth.new.example.com',
            publishableKey: 'new-key',
          ),
        );
        await boot.changeServer(Uri.parse('https://new.example.com/'));

        expect(adapter.requests.last.uri, 'https://new.example.com/v1/config');
        expect(factory.createdConfigs, hasLength(2));
        expect(
          factory.createdConfigs.last.authUrl,
          Uri.parse('https://auth.new.example.com'),
        );
        expect(factory.createdConfigs.last.publishableKey, 'new-key');
        expect(oldGateway.signOutCalls, 1);
        expect(oldGateway.clearLocalSessionCalls, greaterThanOrEqualTo(1));
        expect(oldGateway.isDisposed, isTrue);
        expect(factory.active, isNot(same(oldGateway)));
        expect(factory.active!.isDisposed, isFalse);
        expect(
          container.read(authControllerProvider.notifier).gateway(),
          same(factory.active),
        );

        expect(await store.accessToken(), isNull);
        expect(await db.select(db.profiles).get(), isEmpty);
        expect(await db.select(db.groups).get(), isEmpty);
        expect(await db.outboxDao.getAll(), isEmpty);
        expect(
          await db.localMetaDao.get(LocalMetaKeys.serverUrl),
          'https://new.example.com',
        );
        expect(
          await db.localMetaDao.get(LocalMetaKeys.installationId),
          'install-1',
        );
        expect(await db.localMetaDao.get(LocalMetaKeys.userId), isNull);
        final cached = await db.configDao.get();
        expect(cached, isNotNull);
        final cachedJson = jsonDecode(cached!.json) as Map<String, dynamic>;
        expect(
          cachedJson['auth'],
          containsPair('url', 'https://auth.new.example.com'),
        );
        expect(
          await db.localMetaDao.get(LocalMetaKeys.cachedConfigServerUrl),
          'https://new.example.com',
        );
        expect(
          container.read(bootControllerProvider),
          const BootState.readySignedOut(),
        );
        expect(
          container.read(authControllerProvider),
          const AuthState.signedOut(),
        );
      },
    );

    test(
      'failed server config fetch leaves current server and data intact',
      () async {
        await db.localMetaDao.set(LocalMetaKeys.serverUrl, apiBaseUrl);
        await db.localMetaDao.set(LocalMetaKeys.installationId, 'install-1');
        adapter.enqueueJson(validConfigJson());
        final factory = FakeAuthGatewayFactory(
          builder: (_) => FakeAuthGateway(restoredSession: _session),
        );
        final container = createContainer(gatewayFactory: factory);
        final boot = container.read(bootControllerProvider.notifier);
        await boot.boot();
        await seedUserData();
        await store.persistSession('stored-session');
        final oldGateway = factory.active!;

        adapter.enqueueThrow(DioExceptionType.connectionError);
        await expectLater(
          boot.changeServer(Uri.parse('https://new.example.com')),
          throwsA(isA<NetworkFailure>()),
        );

        expect(factory.createdConfigs, hasLength(1));
        expect(factory.active, same(oldGateway));
        expect(oldGateway.isDisposed, isFalse);
        expect(await store.accessToken(), 'stored-session');
        expect(await db.localMetaDao.get(LocalMetaKeys.serverUrl), apiBaseUrl);
        expect(await db.select(db.profiles).get(), hasLength(1));
        expect(await db.select(db.groups).get(), hasLength(1));
        expect(await db.outboxDao.getAll(), hasLength(1));
        expect(
          container.read(authControllerProvider),
          const AuthState.signedIn('user-1'),
        );
        expect(
          container.read(bootControllerProvider),
          isA<BootReadyAuthenticated>(),
        );
      },
    );
  });
}
