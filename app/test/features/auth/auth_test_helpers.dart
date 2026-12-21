import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/app.dart';
import 'package:teilo/app/deeplinks.dart';
import 'package:teilo/app/router.dart';
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/auth/secure_session_store.dart';
import 'package:teilo/core/auth/supabase_auth_gateway.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/core/config/config_repository.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/database/providers.dart';
import 'package:teilo/core/push/push_service.dart';
import 'package:teilo/core/sync/connectivity_gateway.dart';
import 'package:teilo/core/sync/triggers.dart';

import '../../core/api/test_helpers.dart';
import '../../core/config/test_config_fixtures.dart';
import '../../core/database/database_test_utils.dart';
import '../../support/fake_api.dart';
import '../../support/fake_auth_gateway.dart';
import '../../support/fake_clock.dart';
import '../../support/fake_connectivity.dart';
import '../../support/fake_push_service.dart';
import '../../support/fake_secure_storage.dart';

/// Test context wiring real auth/boot controllers with a scripted
/// [FakeAuthGateway], in-memory Drift DB and test `/v1/config` adapter.
class AuthHarness {
  new({
    required this.db,
    required this.adapter,
    required this.configRepository,
    required this.factory,
    required this.store,
    required this.container,
  });

  /// In-memory Drift database.
  final AppDatabase db;

  /// Scripted Dio adapter serving `/v1/config`.
  final TestApiAdapter adapter;

  /// Real config repository backed by [adapter].
  final ConfigRepository configRepository;

  /// Factory creating the active fake gateway.
  final FakeAuthGatewayFactory factory;

  /// In-memory secure session store.
  final SecureSessionStore store;

  /// Riverpod container with production auth/boot providers.
  final ProviderContainer container;

  /// Active fake auth gateway attached after boot.
  FakeAuthGateway get gateway => factory.active!;

  /// Starts a harness. Pass [initialGateway] to script failures/restored
  /// sessions before boot, [boot] to run boot immediately, and [queueConfig]
  /// to script the default valid `/v1/config` response.
  static Future<AuthHarness> start({
    FakeAuthGateway? initialGateway,
    bool boot = false,
    bool queueConfig = true,
    List<Override> extraOverrides = const <Override>[],
    String baseUrl = apiBaseUrl,
    BootstrapRunner? bootstrapRunner,
    AppLinkListener? appLinkListener,
    ApiClientFactory? apiClientFactory,
    DeviceUnregisterer? deviceUnregisterer,
    PushService? pushService,
  }) async {
    final db = openTestDatabase();
    final adapter = TestApiAdapter();
    if (queueConfig) {
      adapter.enqueueJson(validConfigJson());
    }
    final clock = FakeClock();
    final configRepository = ConfigRepository(
      configDao: db.configDao,
      localMetaDao: db.localMetaDao,
      dio: Dio()..httpClientAdapter = adapter,
      clock: clock,
    );
    final store = SecureSessionStore(storage: InMemorySecureStorage());
    final connectivity = FakeConnectivity();
    addTearDown(connectivity.dispose);
    final activePush =
        pushService ?? FakePushService(initializeResult: false, enabled: false);
    if (pushService == null) {
      addTearDown(() => (activePush as FakePushService).dispose());
    }
    var first = true;
    final factory = FakeAuthGatewayFactory(
      builder: (_) {
        if (first) {
          first = false;
          if (initialGateway != null) {
            return initialGateway;
          }
        }
        return FakeAuthGateway();
      },
    );
    final container = ProviderContainer(
      overrides: <Override>[
        appDatabaseProvider.overrideWithValue(db),
        connectivityGatewayProvider.overrideWithValue(connectivity),
        configRepositoryProvider.overrideWithValue(configRepository),
        secureSessionStoreProvider.overrideWithValue(store),
        authGatewayFactoryProvider.overrideWithValue(factory),
        apiBaseUrlProvider.overrideWithValue(baseUrl),
        apiClientFactoryProvider.overrideWithValue(
          apiClientFactory ??
              (baseUrl, tokenProvider, onSignOut) {
                return FakeApi();
              },
        ),
        deviceUnregistererProvider.overrideWithValue(
          deviceUnregisterer ??
              ({
                required baseUrl,
                required installationId,
                required accessToken,
              }) async {},
        ),
        bootstrapRunnerProvider.overrideWithValue(
          bootstrapRunner ?? () async {},
        ),
        pushServiceProvider.overrideWithValue(activePush),
        appLinkListenerProvider.overrideWithValue(appLinkListener),
        ...extraOverrides,
      ],
    );
    final harness = AuthHarness(
      db: db,
      adapter: adapter,
      configRepository: configRepository,
      factory: factory,
      store: store,
      container: container,
    );
    addTearDown(harness.dispose);
    if (boot) {
      await container.read(bootControllerProvider.notifier).boot();
    }
    return harness;
  }

  /// Disposes the container and database.
  Future<void> dispose() async {
    container.dispose();
    await db.close();
  }

  /// Current router of the app container.
  GoRouter get router => container.read(teiloRouterProvider);

  /// Current top location path, including imperative pushed routes.
  String get path {
    final configuration = router.routerDelegate.currentConfiguration;
    if (configuration.matches.isEmpty) {
      return configuration.uri.path;
    }
    return configuration.last.matchedLocation;
  }

  /// Current top location URI, including imperative pushed routes.
  Uri get uri {
    final configuration = router.routerDelegate.currentConfiguration;
    if (configuration.matches.isNotEmpty &&
        configuration.matches.last is ImperativeRouteMatch) {
      return (configuration.matches.last as ImperativeRouteMatch).matches.uri;
    }
    return configuration.uri;
  }

  /// Pumps the real [TeiloApp] on a 390×844 phone surface and optionally
  /// navigates to [route] after the first frame.
  Future<void> pumpApp(
    WidgetTester tester, {
    String? route,
    TargetPlatform platform = TargetPlatform.iOS,
    bool autoBoot = false,
    bool settle = true,
    bool preBoot = true,
  }) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(390, 844);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    debugDefaultTargetPlatformOverride = platform;
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
    });
    if (preBoot &&
        !autoBoot &&
        container.read(bootControllerProvider) is BootLoading) {
      unawaited(container.read(bootControllerProvider.notifier).boot());
    }
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: TeiloApp(autoBoot: autoBoot),
      ),
    );
    if (route != null) {
      router.go(route);
    }
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
    }
  }
}
