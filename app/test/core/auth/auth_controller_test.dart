import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/auth/auth_gateway.dart';
import 'package:teilo/core/auth/secure_session_store.dart';
import 'package:teilo/core/config/cached_config.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/database/providers.dart';

import '../../support/fake_api.dart';
import '../../support/fake_auth_gateway.dart';
import '../../support/fake_secure_storage.dart';
import '../database/database_test_utils.dart';

const ServerLimits _limits = ServerLimits(
  maxGroupMembers: 64,
  maxNameLength: 80,
  maxDescriptionLength: 200,
  maxNotesLength: 2000,
  maxCommentLength: 2000,
  maxSettlementNoteLength: 200,
  maxExpenseAmountMinor: 999999999999,
  inviteDefaultExpiryDays: 7,
  inviteMaxUses: 10,
);

final ServerConfig _config = ServerConfig(
  apiVersion: 'v1',
  authUrl: Uri.parse('https://auth.example.com'),
  publishableKey: 'sb_publishable_placeholder',
  limits: _limits,
);

const String _serverUrl = 'https://api.example.com';
const AuthSession _session = AuthSession(
  userId: 'user-1',
  accessToken: 'access-token-1',
  refreshToken: 'refresh-token-1',
  email: 'alice@example.com',
);

void main() {
  late AppDatabase db;
  late ProviderContainer container;
  late FakeAuthGateway gateway;
  late FakeApi fakeApi;
  late SecureSessionStore store;

  setUp(() {
    db = openTestDatabase();
    gateway = FakeAuthGateway();
    fakeApi = FakeApi();
    store = SecureSessionStore(storage: InMemorySecureStorage());
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        secureSessionStoreProvider.overrideWithValue(store),
        apiClientFactoryProvider.overrideWithValue(
          (baseUrl, tokenProvider, onSignOut) => fakeApi,
        ),
      ],
    );
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  AuthController controller() =>
      container.read(authControllerProvider.notifier);

  Future<void> attach(AuthGateway target) {
    return controller().attachGateway(
      gateway: target,
      config: _config,
      serverUrl: _serverUrl,
    );
  }

  group('AuthController', () {
    test(
      'resolveSession moves bootstrapping to signedIn with a user',
      () async {
        gateway = FakeAuthGateway(restoredSession: _session);
        await attach(gateway);
        final seen = <AuthState>[];
        container.listen<AuthState>(
          authControllerProvider,
          (_, next) => seen.add(next),
        );

        final user = await controller().resolveSession();

        expect(user, isNotNull);
        expect(user!.userId, 'user-1');
        expect(user.email, 'alice@example.com');
        expect(user.displayName, 'alice');
        expect(seen, hasLength(2));
        expect(seen.first, isA<AuthBootstrapping>());
        expect(seen.last, const AuthState.signedIn('user-1'));
        expect(
          await controller().tokenProvider()!.accessToken(),
          'access-token-1',
        );
        expect(
          gateway.calls,
          containsAllInOrder(<String>['authStateChanges', 'restoreSession']),
        );
      },
    );

    test('resolveSession without a restored session is signed out', () async {
      await attach(gateway);
      final seen = <AuthState>[];
      container.listen<AuthState>(
        authControllerProvider,
        (_, next) => seen.add(next),
      );

      final user = await controller().resolveSession();

      expect(user, isNull);
      expect(seen, <AuthState>[
        const AuthState.bootstrapping(),
        const AuthState.signedOut(),
      ]);
      expect(controller().currentUser(), isNull);
    });

    test('auth state stream updates sign-in and sign-out state', () async {
      await attach(gateway);
      await controller().resolveSession();

      gateway.emitAuthState(_session);
      await pumpEventQueue();
      expect(
        container.read(authControllerProvider),
        const AuthState.signedIn('user-1'),
      );
      expect(controller().currentUser()!.email, 'alice@example.com');

      await db.localMetaDao.set(LocalMetaKeys.installationId, 'install-1');
      await db.localMetaDao.set(LocalMetaKeys.userId, 'user-1');
      await db.localMetaDao.set(LocalMetaKeys.serverUrl, _serverUrl);
      await store.persistSession('stored-session');
      fakeApi.enqueueResult('deleteDevice', null);

      gateway.emitAuthState(null);
      await pumpEventQueue();

      expect(
        container.read(authControllerProvider),
        const AuthState.signedOut(),
      );
      expect(await store.accessToken(), isNull);
      expect(await db.localMetaDao.get(LocalMetaKeys.userId), isNull);
      expect(await db.localMetaDao.get(LocalMetaKeys.serverUrl), _serverUrl);
      expect(
        await db.localMetaDao.get(LocalMetaKeys.installationId),
        'install-1',
      );
      expect(
        fakeApi.calls.map((call) => call.operation),
        contains('deleteDevice'),
      );
    });

    test(
      'signOut clears gateway session, wipes data and preserves device meta',
      () async {
        gateway = FakeAuthGateway(restoredSession: _session);
        await attach(gateway);
        expect(await controller().resolveSession(), isNotNull);

        await db.localMetaDao.set(LocalMetaKeys.installationId, 'install-1');
        await db.localMetaDao.set(LocalMetaKeys.userId, 'user-1');
        await db.localMetaDao.set(LocalMetaKeys.serverUrl, _serverUrl);
        await db.localMetaDao.set(LocalMetaKeys.cursor, '10');
        await db.localMetaDao.set(LocalMetaKeys.bootstrapDone, 'true');
        await db.localMetaDao.set(LocalMetaKeys.outboxLocalSeq, '2');
        await db.configDao.save(
          json: '{"api_version":"v1"}',
          fetchedAt: DateTime.utc(2026),
        );
        await db.localMetaDao.set(
          LocalMetaKeys.cachedConfigServerUrl,
          _serverUrl,
        );
        await db.outboxDao.upsert(
          scopeKey: 'group:g1',
          entityType: 'group',
          entityId: 'g1',
          op: 'create',
        );
        await store.persistSession('stored-session');
        fakeApi.enqueueResult('deleteDevice', null);

        await controller().signOut(discardPending: true);

        expect(gateway.signOutCalls, 1);
        expect(await store.accessToken(), isNull);
        expect(await db.outboxDao.getAll(), isEmpty);
        expect(await db.localMetaDao.get(LocalMetaKeys.serverUrl), _serverUrl);
        expect(
          await db.localMetaDao.get(LocalMetaKeys.installationId),
          'install-1',
        );
        expect(await db.localMetaDao.get(LocalMetaKeys.userId), isNull);
        expect(await db.localMetaDao.get(LocalMetaKeys.cursor), isNull);
        expect(await db.localMetaDao.get(LocalMetaKeys.bootstrapDone), isNull);
        expect(await db.localMetaDao.get(LocalMetaKeys.outboxLocalSeq), isNull);
        expect(await db.configDao.get(), isNotNull);
        expect(
          await db.localMetaDao.get(LocalMetaKeys.cachedConfigServerUrl),
          _serverUrl,
        );
        expect(
          container.read(authControllerProvider),
          const AuthState.signedOut(),
        );
        expect(fakeApi.calls.single.operation, 'deleteDevice');
        expect(fakeApi.calls.single.path, '/v1/devices/install-1');
      },
    );

    test(
      'concurrent signOut calls share one gateway sign-out and wipe',
      () async {
        gateway = FakeAuthGateway(restoredSession: _session);
        await attach(gateway);
        await controller().resolveSession();
        await db.localMetaDao.set(LocalMetaKeys.installationId, 'install-1');
        fakeApi.enqueueResult('deleteDevice', null);

        await Future.wait([
          controller().signOut(discardPending: true),
          controller().signOut(discardPending: true),
        ]);

        expect(gateway.signOutCalls, 1);
        expect(
          fakeApi.calls.where((call) => call.operation == 'deleteDevice'),
          hasLength(1),
        );
      },
    );

    test(
      'completeSignOut wipes outbox even when discardPending is false',
      () async {
        await attach(gateway);
        await db.outboxDao.upsert(
          scopeKey: 'expense:g1:e1',
          entityType: 'expense',
          entityId: 'e1',
          op: 'create',
        );

        await controller().completeSignOut();

        expect(await db.outboxDao.getAll(), isEmpty);
        expect(await db.localMetaDao.get(LocalMetaKeys.outboxLocalSeq), isNull);
        expect(gateway.signOutCalls, 0);
      },
    );

    test('completeSignOut continues when device unregister fails', () async {
      gateway = FakeAuthGateway(restoredSession: _session);
      await attach(gateway);
      await controller().resolveSession();
      await db.localMetaDao.set(LocalMetaKeys.installationId, 'install-1');
      // FakeApi has no scripted deleteDevice response, so it throws.

      await controller().completeSignOut(discardPending: true);

      expect(
        container.read(authControllerProvider),
        const AuthState.signedOut(),
      );
      expect(await db.outboxDao.getAll(), isEmpty);
      expect(
        fakeApi.calls.where((call) => call.operation == 'deleteDevice'),
        hasLength(1),
      );
    });

    test(
      'completeSignOut with pending rows wipes even when discarding',
      () async {
        await attach(gateway);
        await db.outboxDao.upsert(
          scopeKey: 'profile:u1',
          entityType: 'profile',
          entityId: 'u1',
          op: 'update',
        );

        await controller().completeSignOut(discardPending: true);

        expect(await db.outboxDao.getAll(), isEmpty);
      },
    );

    test('onAuthStateChanged handles null defensively', () async {
      await attach(gateway);
      await db.localMetaDao.set(LocalMetaKeys.serverUrl, _serverUrl);

      await controller().onAuthStateChanged(_session);
      expect(
        container.read(authControllerProvider),
        const AuthState.signedIn('user-1'),
      );
      expect(
        await controller().tokenProvider()!.accessToken(),
        'access-token-1',
      );

      await controller().onAuthStateChanged(null);
      expect(
        container.read(authControllerProvider),
        const AuthState.signedOut(),
      );
      expect(await controller().tokenProvider()!.accessToken(), isNull);
      expect(await db.localMetaDao.get(LocalMetaKeys.serverUrl), _serverUrl);
    });
  });
}
