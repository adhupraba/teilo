import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:teilo/app/auth_guard.dart';
import 'package:teilo/app/deeplinks.dart';
import 'package:teilo/app/routes.dart';
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/features/common/presentation/not_found_placeholder.dart';

class _RouterRefreshListenable extends ChangeNotifier {
  void refresh() => notifyListeners();
}

/// Creates the application router with auth/boot redirects and deep-link hooks.
///
/// The returned [GoRouter] refreshes its redirects whenever [AuthController] or
/// [BootController] state changes. If [appLinkListenerProvider] supplies a
/// listener, incoming links are parsed through [parseAppLink] and navigated to
/// their typed targets.
GoRouter createTeiloRouter({required Ref ref}) {
  final refresh = _RouterRefreshListenable();
  final listener = ref.read(appLinkListenerProvider);
  var disposed = false;
  late final GoRouter router;

  router = GoRouter(
    initialLocation: '/boot',
    refreshListenable: refresh,
    routes: buildTeiloRoutes(),
    redirect: (context, state) {
      final auth = ref.read(authControllerProvider);
      final boot = ref.read(bootControllerProvider);
      return AuthGuard(auth: auth, boot: boot).redirect(state.uri);
    },
    errorBuilder: (context, state) {
      return const NotFoundPlaceholderScreen();
    },
  );

  ref
    ..listen<AuthState>(authControllerProvider, (previous, next) {
      refresh.refresh();
    })
    ..listen<BootState>(bootControllerProvider, (previous, next) {
      refresh.refresh();
    })
    ..onDispose(() {
      disposed = true;
    });

  if (listener != null) {
    void openUri(Uri uri) {
      if (disposed) {
        return;
      }
      final target = parseAppLink(uri);
      router.go(target.location);
    }

    final subscription = listener.links.listen(
      openUri,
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
              openUri(uri);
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
