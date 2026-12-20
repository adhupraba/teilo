import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/app.dart';
import 'package:teilo/app/router.dart';
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/auth/auth_gateway.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/core/sync/triggers.dart';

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

  final auth = TestAuthController(authState);
  final boot = TestBootController(bootState);
  final container = ProviderContainer(
    overrides: [
      authControllerProvider.overrideWith(() => auth),
      bootControllerProvider.overrideWith(() => boot),
      ...extraOverrides,
    ],
  );
  addTearDown(container.dispose);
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
