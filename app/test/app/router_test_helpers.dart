import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/app.dart';
import 'package:teilo/app/app_links_service.dart';
import 'package:teilo/app/deeplinks.dart';
import 'package:teilo/app/router.dart';
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/auth/auth_gateway.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/database/providers.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/push/push_service.dart';
import 'package:teilo/core/sync/sync_controller.dart';
import 'package:teilo/core/sync/sync_state.dart';
import 'package:teilo/core/sync/triggers.dart';
import 'package:teilo/features/groups/data/groups_repository.dart';

import '../core/database/database_test_utils.dart';
import '../support/fake_clock.dart';
import '../support/fake_push_service.dart';

/// Mutable auth controller used by router and shell widget tests.
class TestAuthController extends AuthController {
  /// Creates the controller with [initial].
  new(this.initial);

  /// Initial auth state returned from [build].
  final AuthState initial;

  @override
  AuthState build() => initial;

  /// Replaces the current auth state and notifies listeners.
  void emit(AuthState next) {
    if (state == next) {
      return;
    }
    state = next;
  }
}

/// Mutable boot controller used by router and shell widget tests.
class TestBootController extends BootController {
  /// Creates the controller with [initial].
  new(this.initial);

  /// Initial boot state returned from [build].
  final BootState initial;

  @override
  BootState build() => initial;

  /// Replaces the current boot state and notifies listeners.
  void emit(BootState next) {
    if (state == next) {
      return;
    }
    state = next;
  }
}

/// Scriptable [AppLinkListener] for listener-hook tests.
class TestAppLinkListener implements AppLinkListener {
  /// Creates a listener with an optional [initial] link.
  new({this.initial});

  /// Link returned from [initialLink], if any.
  Uri? initial;

  final StreamController<Uri> _links = StreamController<Uri>.broadcast();

  /// Number of dispose calls.
  int disposeCalls = 0;

  @override
  Stream<Uri> get links => _links.stream;

  @override
  Future<Uri?> initialLink() async => initial;

  /// Emits an incoming link to listeners.
  void emit(Uri link) {
    _links.add(link);
  }

  @override
  Future<void> dispose() async {
    disposeCalls++;
    await _links.close();
  }
}

const String _routerTestCatalogJson = r'''
{
  "cldr_version": "49.0.0",
  "currencies": [
    {"code": "EUR", "name": "Euro", "symbol": "€", "exponent": 2},
    {"code": "GBP", "name": "British Pound", "symbol": "£", "exponent": 2},
    {"code": "USD", "name": "US Dollar", "symbol": "$", "exponent": 2},
    {"code": "INR", "name": "Indian Rupee", "symbol": "₹", "exponent": 2},
    {"code": "JPY", "name": "Japanese Yen", "symbol": "¥", "exponent": 0},
    {"code": "CHF", "name": "Swiss Franc", "symbol": "CHF", "exponent": 2}
  ]
}
''';

final CurrencyCatalog _routerTestCatalog = CurrencyCatalog.load(
  _routerTestCatalogJson,
);

/// App-links platform that emits nothing and avoids platform channels in tests.
class _NoopAppLinksPlatform implements AppLinksPlatform {
  const new();

  @override
  Future<Uri?> getInitialLink() async => null;

  @override
  Stream<Uri> get uriLinkStream => const Stream<Uri>.empty();
}

/// Test sync controller returning a fixed state for router tests.
class RouterTestSyncController extends SyncController {
  /// Creates a controller returning [initial].
  new(this.initial);

  /// Fixed state returned from [build].
  final SyncState initial;

  @override
  SyncState build() => initial;

  @override
  Future<void> kick() async {}

  @override
  Future<void> syncNow() async {}
}

/// Running router harness for widget tests.
class RouterHarness {
  /// Creates a harness over an explicit container and controllers.
  new({
    required this.container,
    required this.auth,
    required this.boot,
    required this.router,
  });

  /// Provider container backing the test app.
  final ProviderContainer container;

  /// Test auth controller.
  final TestAuthController auth;

  /// Test boot controller.
  final TestBootController boot;

  /// Router read from [teiloRouterProvider].
  final GoRouter router;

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
}

/// Pumps [TeiloApp] with controllable auth/boot states and a phone surface.
Future<RouterHarness> pumpTeiloRouter(
  WidgetTester tester, {
  required AuthState authState,
  required BootState bootState,
  TargetPlatform platform = TargetPlatform.iOS,
  List<Override> extraOverrides = const <Override>[],
  bool settle = true,
  AppDatabase? database,
  SyncState syncState = const SyncState(),
  SyncController? syncController,
  PushService? pushService,
  bool reducedMotion = false,
  double textScale = 1,
}) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = const Size(390, 844);
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
  if (reducedMotion) {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  }
  if (textScale != 1) {
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }
  debugDefaultTargetPlatformOverride = platform;
  addTearDown(() {
    debugDefaultTargetPlatformOverride = null;
  });

  final db = database ?? openTestDatabase();
  if (database == null) {
    addTearDown(db.close);
  }
  final clock = FakeClock(initialTime: DateTime(2026, 12, 19, 12));
  final catalog = _routerTestCatalog;
  final auth = TestAuthController(authState);
  final boot = TestBootController(bootState);
  final activePush =
      pushService ?? FakePushService(initializeResult: false, enabled: false);
  if (pushService == null) {
    addTearDown(() => (activePush as FakePushService).dispose());
  }
  final container = ProviderContainer(
    overrides: [
      authControllerProvider.overrideWith(() => auth),
      bootControllerProvider.overrideWith(() => boot),
      appDatabaseProvider.overrideWithValue(db),
      syncUserIdProvider.overrideWith((ref) => 'user-1'),
      syncClockProvider.overrideWithValue(clock),
      syncControllerProvider.overrideWith(
        () => syncController ?? RouterTestSyncController(syncState),
      ),
      currencyCatalogProvider.overrideWith((ref) => catalog),
      pushServiceProvider.overrideWithValue(activePush),
      appLinksServiceProvider.overrideWith(
        (ref) => AppLinksService(platform: const _NoopAppLinksPlatform()),
      ),
      ...extraOverrides,
    ],
  );
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.idle();
    container.dispose();
    await tester.idle();
    await tester.pump(const Duration(milliseconds: 1));
    await tester.idle();
  });
  // Bind the notifier instances before any state updates.
  container
    ..read(authControllerProvider)
    ..read(bootControllerProvider);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const TeiloApp(autoBoot: false),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
  final router = container.read(teiloRouterProvider);
  return RouterHarness(
    container: container,
    auth: auth,
    boot: boot,
    router: router,
  );
}

/// Signed-in user fixture for boot ready-authenticated states.
const AuthUser testAuthUser = AuthUser(
  userId: 'user-1',
  displayName: 'Alice',
  email: 'alice@example.com',
);
