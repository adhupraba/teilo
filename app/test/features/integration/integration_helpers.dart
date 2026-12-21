import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/app.dart';
import 'package:teilo/app/deeplinks.dart';
import 'package:teilo/app/router.dart';
import 'package:teilo/core/auth/auth_gateway.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/push/push_service.dart';
import 'package:teilo/core/sync/sync_controller.dart';
import 'package:teilo/core/sync/triggers.dart';
import 'package:teilo/features/groups/data/groups_repository.dart';

import '../../support/fake_backend.dart';
import '../../support/fake_push_service.dart';
import '../../support/fake_sse_connection.dart';

const String _integrationCatalogJson = r'''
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

/// In-memory currency catalog used by widget integration flows.
final CurrencyCatalog integrationCurrencyCatalog = CurrencyCatalog.load(
  _integrationCatalogJson,
);

/// Configures a deterministic 390x844 phone surface with reduced motion.
void configurePhoneTestSurface(WidgetTester tester) {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = const Size(390, 844);
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
  addTearDown(() {
    debugDefaultTargetPlatformOverride = null;
  });
}

/// Starts a [FakeBackend] from a widget test and closes it during teardown.
///
/// The close callback is registered before the app widget teardown inside
/// [pumpBackendApp], so widgets detach before their provider container closes.
Future<FakeBackend> startWidgetBackend(
  WidgetTester tester, {
  bool useFileDatabase = false,
  bool initialOnline = true,
  AuthSession? restoredSession,
  AppLinkListener? appLinkListener,
  List<Override> overrides = const <Override>[],
}) async {
  // Widget tests normally replace HttpClient with a 400 stub. Integration
  // flows talk to the real loopback ScriptedApiServer, so restore the real
  // client for the duration of the test and restore the stub afterwards.
  final previousOverrides = HttpOverrides.current;
  HttpOverrides.global = null;
  addTearDown(() {
    HttpOverrides.global = previousOverrides;
  });
  final push = FakePushService(initializeResult: false, enabled: false);
  addTearDown(push.dispose);
  final sse = FakeSseConnection();
  addTearDown(sse.dispose);
  final backend = await tester.runAsync(
    () => FakeBackend.start(
      useFileDatabase: useFileDatabase,
      initialOnline: initialOnline,
      restoredSession: restoredSession,
      overrides: <Override>[
        pushServiceProvider.overrideWithValue(push),
        syncSseConnectionProvider.overrideWith((ref) => sse),
        currencyCatalogProvider.overrideWith(
          (ref) => integrationCurrencyCatalog,
        ),
        appLinkListenerProvider.overrideWithValue(appLinkListener),
        ...overrides,
      ],
    ),
  );
  if (backend == null) {
    throw StateError('FakeBackend.start failed');
  }
  addTearDown(() async {
    if (!backend.isClosed) {
      await tester.runAsync(backend.close);
    }
  });
  return backend;
}

/// Pumps the real [TeiloApp] against [backend]'s provider container.
///
/// Registers widget teardown so [startWidgetBackend]'s cleanup runs after the
/// tree is unmounted.
Future<void> pumpBackendApp(
  WidgetTester tester,
  FakeBackend backend, {
  String? location,
}) async {
  configurePhoneTestSurface(tester);
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: backend.container,
      child: const TeiloApp(autoBoot: false),
    ),
  );
  if (location != null) {
    backend.container.read(teiloRouterProvider).go(location);
  }
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 20));
}

/// Pumps a bounded number of frames without waiting for idle animations.
Future<void> pumpFrames(
  WidgetTester tester, {
  int frames = 8,
  Duration step = const Duration(milliseconds: 20),
}) async {
  for (var index = 0; index < frames; index++) {
    await tester.pump(step);
  }
}

/// Runs real async work (including loopback HTTP I/O) then pumps a frame.
Future<void> runBackendAction(
  WidgetTester tester,
  Future<void> Function() action,
) async {
  await tester.runAsync(action);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 20));
}

/// Polls real async [condition] while pumping widgets until it is true.
Future<void> pumpBackendUntil(
  WidgetTester tester,
  FutureOr<bool> Function() condition, {
  Duration timeout = const Duration(seconds: 5),
  String description = 'condition',
}) async {
  final deadline = DateTime.now().add(timeout);
  while (true) {
    final met = await tester.runAsync(() async => await condition());
    if (met == true) {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      return;
    }
    if (DateTime.now().isAfter(deadline)) {
      fail('Timed out waiting for $description');
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump(const Duration(milliseconds: 5));
  }
}

/// Current top route path of [backend]'s app router.
String backendRouterPath(FakeBackend backend) {
  final router = backend.container.read(teiloRouterProvider);
  final configuration = router.routerDelegate.currentConfiguration;
  if (configuration.matches.isEmpty) {
    return configuration.uri.path;
  }
  return configuration.last.matchedLocation;
}

/// Current top route URI of [backend]'s app router.
Uri backendRouterUri(FakeBackend backend) {
  final router = backend.container.read(teiloRouterProvider);
  final configuration = router.routerDelegate.currentConfiguration;
  if (configuration.matches.isNotEmpty &&
      configuration.matches.last is ImperativeRouteMatch) {
    return (configuration.matches.last as ImperativeRouteMatch).matches.uri;
  }
  return configuration.uri;
}

/// Navigates [backend]'s app router to [location] and pumps frames.
Future<void> goBackend(
  WidgetTester tester,
  FakeBackend backend,
  String location,
) async {
  backend.container.read(teiloRouterProvider).go(location);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 30));
}
