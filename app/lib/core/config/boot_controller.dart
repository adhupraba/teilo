import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/auth/auth_gateway.dart';
import 'package:teilo/core/auth/secure_session_store.dart';
import 'package:teilo/core/auth/supabase_auth_gateway.dart';
import 'package:teilo/core/config/cached_config.dart';
import 'package:teilo/core/config/config_repository.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/database/providers.dart';
import 'package:teilo/core/sync/sync_controller.dart';

/// Default hosted Teilo API base URL.
const String defaultApiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'https://api.teilo.app',
);

/// Injectable bootstrap callback run after restoring a signed-in session.
///
/// Task 12 plugs `SyncController.ensureBootstrapped` through
/// [bootstrapRunnerProvider]; unit tests inject a recording closure.
typedef BootstrapRunner = Future<void> Function();

/// Provides the default API base URL, overridable at compile time with
/// `--dart-define=API_BASE_URL=...`.
final apiBaseUrlProvider = Provider<String>((ref) => defaultApiBaseUrl);

/// Provides the post-restore bootstrap runner.
///
/// The default delegates to `SyncController.ensureBootstrapped`.
final bootstrapRunnerProvider = Provider<BootstrapRunner>((ref) {
  return () => ref.read(syncControllerProvider.notifier).ensureBootstrapped();
});

/// Boot state consumed by the router and boot screen.
sealed class BootState {
  /// Creates a boot state.
  const new();

  /// Boot is still resolving config, session and bootstrap.
  const factory loading() = BootLoading;

  /// Boot completed with an authenticated [user].
  const factory readyAuthenticated(AuthUser user) = BootReadyAuthenticated;

  /// Boot completed with no signed-in session.
  const factory readySignedOut() = BootReadySignedOut;

  /// Config, gateway or bootstrap failed with [error].
  const factory serverUnreachable(Object error) = BootServerUnreachable;
}

/// Loading state while boot runs.
@immutable
final class BootLoading extends BootState {
  /// Creates the loading state.
  const new();

  @override
  bool operator ==(Object other) => other is BootLoading;

  @override
  int get hashCode => runtimeType.hashCode;

  @override
  String toString() => 'BootState.loading()';
}

/// Ready with an authenticated user.
@immutable
final class BootReadyAuthenticated extends BootState {
  /// Creates a ready-authenticated state.
  const new(this.user);

  /// Signed-in user.
  final AuthUser user;

  @override
  bool operator ==(Object other) {
    return other is BootReadyAuthenticated && other.user == user;
  }

  @override
  int get hashCode => Object.hash(runtimeType, user);

  @override
  String toString() => 'BootState.readyAuthenticated(${user.userId})';
}

/// Ready with no session; router should show Welcome/auth routes.
@immutable
final class BootReadySignedOut extends BootState {
  /// Creates a ready-signed-out state.
  const new();

  @override
  bool operator ==(Object other) => other is BootReadySignedOut;

  @override
  int get hashCode => runtimeType.hashCode;

  @override
  String toString() => 'BootState.readySignedOut()';
}

/// Boot failed before the first frame; router should offer retry/server.
@immutable
final class BootServerUnreachable extends BootState {
  /// Creates a server-unreachable state.
  const new(this.error);

  /// Safe failure from config fetch, gateway creation or bootstrap.
  final Object error;

  @override
  bool operator ==(Object other) {
    return other is BootServerUnreachable && other.error == error;
  }

  @override
  int get hashCode => Object.hash(runtimeType, error);

  @override
  String toString() => 'BootState.serverUnreachable(${error.runtimeType})';
}

/// Orchestrates boot order, sign-out and in-process server changes.
class BootController extends Notifier<BootState> {
  Future<void>? _bootInFlight;
  bool _bootCompleted = false;
  bool _disposed = false;
  int _sessionGeneration = 0;

  @override
  BootState build() {
    ref.onDispose(() {
      _disposed = true;
    });
    ref.listen<AuthState>(authControllerProvider, (previous, next) {
      if (!_bootCompleted || _disposed) {
        return;
      }
      switch (next) {
        case AuthSignedIn():
          final user = ref.read(authControllerProvider.notifier).currentUser();
          if (user == null) {
            return;
          }
          final current = state;
          if (current is BootReadyAuthenticated &&
              current.user.userId == user.userId) {
            return;
          }
          _beginInteractiveBootstrap(user);
        case AuthSignedOut():
          _sessionGeneration++;
          state = const BootState.readySignedOut();
        case AuthBootstrapping():
          _sessionGeneration++;
          state = const BootState.loading();
      }
    });
    return const BootState.loading();
  }

  void _beginInteractiveBootstrap(AuthUser user) {
    final generation = ++_sessionGeneration;
    state = const BootState.loading();
    unawaited(_runInteractiveBootstrap(generation, user));
  }

  Future<void> _runInteractiveBootstrap(int generation, AuthUser user) async {
    try {
      await ref.read(bootstrapRunnerProvider)();
      if (_disposed || generation != _sessionGeneration) {
        return;
      }
      final auth = ref.read(authControllerProvider);
      if (auth is! AuthSignedIn || auth.userId != user.userId) {
        return;
      }
      state = BootState.readyAuthenticated(user);
    } on Object catch (error) {
      if (_disposed || generation != _sessionGeneration) {
        return;
      }
      _debugLog('bootstrap failed (${error.runtimeType})');
      state = BootState.serverUnreachable(error);
    }
  }

  /// Runs the boot order: server URL → config → gateway → session → bootstrap.
  Future<void> boot() {
    final existing = _bootInFlight;
    if (existing != null) {
      return existing;
    }
    late final Future<void> future;
    future = _performBoot().whenComplete(() {
      if (identical(_bootInFlight, future)) {
        _bootInFlight = null;
      }
    });
    _bootInFlight = future;
    return future;
  }

  /// Signs out through the gateway and wipes local user data.
  Future<void> signOut({bool discardPending = false}) async {
    final auth = ref.read(authControllerProvider.notifier);
    await auth.signOut(discardPending: discardPending);
    _setSignedOutReady();
  }

  /// Wipes local user data and clears both the stored session and the
  /// gateway's in-memory session without a remote sign-out call.
  Future<void> completeSignOut({bool discardPending = false}) async {
    final auth = ref.read(authControllerProvider.notifier);
    await auth.completeSignOut(discardPending: discardPending);
    _setSignedOutReady();
  }

  /// Switches to [serverUrl] in-process: fetch new config, sign out, wipe,
  /// dispose the old gateway and create a fresh gateway for the new server.
  ///
  /// When [config] is supplied, the already validated configuration is used
  /// instead of fetching `/v1/config` again. Setting [force] signs out and
  /// wipes even when [serverUrl] matches the already attached server.
  ///
  /// If the new server config cannot be fetched, the current server, session
  /// and data remain untouched and the failure is rethrown.
  Future<void> changeServer(
    Uri serverUrl, {
    ServerConfig? config,
    bool force = false,
  }) async {
    final normalized = normalizeServerUrl(serverUrl);
    final auth = ref.read(authControllerProvider.notifier);
    if (!force && auth.serverUrl() == normalized && auth.gateway() != null) {
      return;
    }
    final resolved =
        config ??
        await ref
            .read(configRepositoryProvider)
            .fetchConfig(Uri.parse(normalized));
    final sessionStore = ref.read(secureSessionStoreProvider);
    await auth.signOut(discardPending: true);
    await sessionStore.clear();
    await ref
        .read(localMetaDaoProvider)
        .set(LocalMetaKeys.serverUrl, normalized);
    final gateway = await ref.read(authGatewayFactoryProvider).create(resolved);
    await auth.attachGateway(
      gateway: gateway,
      config: resolved,
      serverUrl: normalized,
    );
    _setSignedOutReady();
  }

  /// Saves [serverUrl] while signed out, attaches a fresh gateway and clears
  /// local session data without a remote sign-out call.
  ///
  /// When [config] is supplied, the already validated configuration is used
  /// instead of fetching `/v1/config` again. If fetching fails, the current
  /// server selection and state remain untouched and the failure is rethrown.
  Future<void> saveServer(Uri serverUrl, {ServerConfig? config}) async {
    final normalized = normalizeServerUrl(serverUrl);
    final resolved =
        config ??
        await ref
            .read(configRepositoryProvider)
            .fetchConfig(Uri.parse(normalized));
    final sessionStore = ref.read(secureSessionStoreProvider);
    await sessionStore.clear();
    await ref.read(appDatabaseProvider).wipeUserData();
    await ref
        .read(localMetaDaoProvider)
        .set(LocalMetaKeys.serverUrl, normalized);
    final gateway = await ref.read(authGatewayFactoryProvider).create(resolved);
    await ref
        .read(authControllerProvider.notifier)
        .attachGateway(
          gateway: gateway,
          config: resolved,
          serverUrl: normalized,
        );
    _setSignedOutReady();
  }

  Future<void> _performBoot() async {
    _bootCompleted = false;
    state = const BootState.loading();
    final localMeta = ref.read(localMetaDaoProvider);
    final auth = ref.read(authControllerProvider.notifier);
    try {
      final saved = await localMeta.get(LocalMetaKeys.serverUrl);
      final rawUrl = saved != null && saved.trim().isNotEmpty
          ? saved.trim()
          : ref.read(apiBaseUrlProvider).trim();
      final normalized = normalizeServerUrl(Uri.parse(rawUrl));
      ServerConfig? config;
      final bootstrapDone = await localMeta.get(LocalMetaKeys.bootstrapDone);
      if (bootstrapDone == 'true') {
        config = await ref
            .read(configRepositoryProvider)
            .readCachedConfig(Uri.parse(normalized));
      }
      config ??= await ref
          .read(configRepositoryProvider)
          .fetchConfig(Uri.parse(normalized));
      final gateway = await ref.read(authGatewayFactoryProvider).create(config);
      await auth.attachGateway(
        gateway: gateway,
        config: config,
        serverUrl: normalized,
      );
      final user = await auth.resolveSession();
      if (user != null) {
        await ref.read(bootstrapRunnerProvider)();
        _bootCompleted = true;
        if (!_disposed) {
          state = BootState.readyAuthenticated(user);
        }
      } else {
        _bootCompleted = true;
        if (!_disposed) {
          state = const BootState.readySignedOut();
        }
      }
    } on Object catch (error) {
      _bootCompleted = false;
      _debugLog('boot failed (${error.runtimeType})');
      if (!_disposed) {
        state = BootState.serverUnreachable(error);
      }
    }
  }

  void _setSignedOutReady() {
    _bootCompleted = true;
    if (!_disposed) {
      state = const BootState.readySignedOut();
    }
  }

  void _debugLog(String message) {
    if (!kDebugMode) {
      return;
    }
    debugPrint('boot: $message');
  }
}

/// Provides the boot controller and its [BootState].
final bootControllerProvider = NotifierProvider<BootController, BootState>(
  BootController.new,
);
