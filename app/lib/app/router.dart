import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show NavigatorObserver, PopupRoute, Route;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:teilo/app/auth_guard.dart';
import 'package:teilo/app/deeplinks.dart';
import 'package:teilo/app/routes.dart';
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/features/auth/data/auth_repository.dart';
import 'package:teilo/features/common/presentation/not_found_placeholder.dart';
import 'package:teilo/features/common/presentation/overlays.dart';

class _RouterRefreshListenable extends ChangeNotifier {
  void refresh() => notifyListeners();
}

class _TeiloModalObserver extends NavigatorObserver {
  new(this._onDelta);

  final void Function(int delta) _onDelta;
  final Set<Route<dynamic>> _tracked = <Route<dynamic>>{};

  bool _isModal(Route<dynamic> route) => route is PopupRoute;

  void _track(Route<dynamic> route) {
    if (_isModal(route) && _tracked.add(route)) {
      _onDelta(1);
    }
  }

  void _untrack(Route<dynamic> route) {
    if (_tracked.remove(route)) {
      _onDelta(-1);
    }
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _track(route);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _untrack(route);
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _untrack(route);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (oldRoute != null) {
      _untrack(oldRoute);
    }
    if (newRoute != null) {
      _track(newRoute);
    }
  }
}

String? _safeInternalRedirect(String? raw) {
  if (raw == null || raw.isEmpty) {
    return null;
  }
  final parsed = Uri.tryParse(raw);
  if (parsed == null || parsed.hasScheme || parsed.host.isNotEmpty) {
    return null;
  }
  if (!parsed.path.startsWith('/')) {
    return null;
  }
  var path = parsed.path;
  if (path.length > 1 && path.endsWith('/')) {
    path = path.substring(0, path.length - 1);
  }
  if (path == '/' || path == '/boot' || AuthGuard.authRoutes.contains(path)) {
    return null;
  }
  return parsed.toString();
}

/// Creates the application router with auth/boot redirects and deep-link hooks.
///
/// The returned [GoRouter] refreshes its redirects whenever [AuthController],
/// [BootController] or [passwordRecoveryProvider] state changes. If
/// [appLinkListenerProvider] supplies a listener, incoming links are parsed
/// through [parseAppLink]; auth callback and password reset links exchange
/// their PKCE code before routing, while other targets navigate directly.
GoRouter createTeiloRouter({required Ref ref}) {
  final refresh = _RouterRefreshListenable();
  final listener = ref.read(appLinkListenerProvider);
  var disposed = false;
  late final GoRouter router;
  final pendingAuthLinks = <Uri>[];
  var linkQueue = Future<void>.value();

  bool waitingForAuth() {
    final boot = ref.read(bootControllerProvider);
    final auth = ref.read(authControllerProvider);
    return boot is BootLoading || auth is AuthBootstrapping;
  }

  bool isAuthCodeLink(AppLinkTarget target, Uri uri) {
    if (target is! AuthCallbackAppLinkTarget &&
        target is! ResetPasswordAppLinkTarget) {
      return false;
    }
    return uri.queryParameters.containsKey('code') ||
        uri.queryParameters.containsKey('error') ||
        uri.queryParameters.containsKey('error_code');
  }

  Future<void> exchangeAuthLink(AppLinkTarget target, Uri uri) async {
    final pendingRedirect = target is AuthCallbackAppLinkTarget
        ? _safeInternalRedirect(
            router
                .routerDelegate
                .currentConfiguration
                .uri
                .queryParameters['redirect'],
          )
        : null;
    try {
      if (target is AuthCallbackAppLinkTarget) {
        await ref.read(authRepositoryProvider).handleAuthCallback(uri);
        if (disposed) {
          return;
        }
        router.go(pendingRedirect ?? TeiloRoutes.authCallback);
      } else {
        await ref.read(authRepositoryProvider).handlePasswordRecovery(uri);
        if (disposed) {
          return;
        }
        router.go(TeiloRoutes.resetPassword);
      }
    } on Object catch (error) {
      if (disposed) {
        return;
      }
      if (kDebugMode) {
        debugPrint('router: auth link failed (${error.runtimeType})');
      }
      if (target is AuthCallbackAppLinkTarget) {
        router.go('${TeiloRoutes.checkEmail}?error=expired');
      } else {
        router.go('${TeiloRoutes.resetPassword}?error=expired');
      }
    }
  }

  Future<void> handleUri(Uri uri) async {
    if (disposed) {
      return;
    }
    final target = parseAppLink(uri);
    if (!isAuthCodeLink(target, uri)) {
      router.go(target.location);
      return;
    }
    if (waitingForAuth()) {
      pendingAuthLinks.add(uri);
      return;
    }
    final gateway = ref.read(authControllerProvider.notifier).gateway();
    if (gateway == null) {
      // Focused router tests without an attached gateway navigate directly.
      router.go(target.location);
      return;
    }
    await exchangeAuthLink(target, uri);
  }

  void queueLink(Uri uri) {
    if (disposed) {
      return;
    }
    linkQueue = linkQueue.then((_) => handleUri(uri)).catchError((
      Object error,
    ) {
      if (kDebugMode) {
        debugPrint('router: app link failed (${error.runtimeType})');
      }
    });
  }

  void flushPendingAuthLinks() {
    if (pendingAuthLinks.isEmpty || waitingForAuth()) {
      return;
    }
    final queued = List<Uri>.of(pendingAuthLinks);
    pendingAuthLinks.clear();
    queued.forEach(queueLink);
  }

  final modalObserver = _TeiloModalObserver((delta) {
    ref.read(modalRouteDepthProvider.notifier).add(delta);
  });

  router = GoRouter(
    initialLocation: '/boot',
    refreshListenable: refresh,
    observers: <NavigatorObserver>[modalObserver],
    routes: buildTeiloRoutes(),
    redirect: (context, state) {
      final auth = ref.read(authControllerProvider);
      final boot = ref.read(bootControllerProvider);
      return AuthGuard(
        auth: auth,
        boot: boot,
        passwordRecovery: ref.read(passwordRecoveryProvider),
      ).redirect(state.uri);
    },
    errorBuilder: (context, state) {
      return const NotFoundPlaceholderScreen();
    },
  );

  ref
    ..listen<AuthState>(authControllerProvider, (previous, next) {
      refresh.refresh();
      flushPendingAuthLinks();
    })
    ..listen<BootState>(bootControllerProvider, (previous, next) {
      refresh.refresh();
      flushPendingAuthLinks();
    })
    ..listen<bool>(passwordRecoveryProvider, (previous, next) {
      refresh.refresh();
    })
    ..onDispose(() {
      disposed = true;
    });

  if (listener != null) {
    final subscription = listener.links.listen(
      queueLink,
      onError: (Object error, StackTrace stackTrace) {
        if (kDebugMode) {
          debugPrint('router: app link stream error (${error.runtimeType})');
        }
      },
    );
    ref.onDispose(() {
      unawaited(subscription.cancel());
    });
    unawaited(
      listener
          .initialLink()
          .then((uri) {
            if (uri != null) {
              queueLink(uri);
            }
          })
          .catchError((Object error) {
            if (kDebugMode) {
              debugPrint('router: initial link failed (${error.runtimeType})');
            }
          }),
    );
  }

  return router;
}

/// Provides the application's single [GoRouter] instance.
final teiloRouterProvider = Provider<GoRouter>((ref) {
  final router = createTeiloRouter(ref: ref);
  ref.onDispose(router.dispose);
  return router;
});
