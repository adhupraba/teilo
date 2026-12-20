import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:teilo/core/api/api_client.dart';
import 'package:teilo/core/api/dio_client.dart';
import 'package:teilo/core/auth/auth_gateway.dart';
import 'package:teilo/core/auth/secure_session_store.dart';
import 'package:teilo/core/config/cached_config.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/database/providers.dart';
import 'package:teilo/core/time/operational_timings.dart';

/// Authentication state consumed by router guards.
sealed class AuthState {
  /// Creates an auth state.
  const new();

  /// Signed out; Welcome/auth routes are available.
  const factory signedOut() = AuthSignedOut;

  /// Restoring a persisted session during boot.
  const factory bootstrapping() = AuthBootstrapping;

  /// Signed in as [userId].
  const factory signedIn(String userId) = AuthSignedIn;
}

/// Signed out state.
@immutable
final class AuthSignedOut extends AuthState {
  /// Creates the signed-out state.
  const new();

  @override
  bool operator ==(Object other) => other is AuthSignedOut;

  @override
  int get hashCode => runtimeType.hashCode;

  @override
  String toString() => 'AuthState.signedOut()';
}

/// Session restoration in progress.
@immutable
final class AuthBootstrapping extends AuthState {
  /// Creates the bootstrapping state.
  const new();

  @override
  bool operator ==(Object other) => other is AuthBootstrapping;

  @override
  int get hashCode => runtimeType.hashCode;

  @override
  String toString() => 'AuthState.bootstrapping()';
}

/// Signed-in state carrying the authenticated [userId].
@immutable
final class AuthSignedIn extends AuthState {
  /// Creates a signed-in state for [userId].
  const new(this.userId);

  /// Authenticated user id.
  final String userId;

  @override
  bool operator ==(Object other) {
    return other is AuthSignedIn && other.userId == userId;
  }

  @override
  int get hashCode => Object.hash(runtimeType, userId);

  @override
  String toString() => 'AuthState.signedIn($userId)';
}

/// Builds an [ApiClient] for a server URL and token provider.
typedef ApiClientFactory = ApiClient Function(
  String baseUrl,
  TokenProvider tokenProvider,
  Future<void> Function() onSignOut,
);

/// Provides the default authenticated Dio-backed API client factory.
final apiClientFactoryProvider = Provider<ApiClientFactory>((ref) {
  return (baseUrl, tokenProvider, onSignOut) {
    return DioApiClient(
      DioClient(
        baseUrl: baseUrl,
        tokenProvider: tokenProvider,
        onSignOut: onSignOut,
      ),
    );
  };
});

/// Best-effort device unregister invoked during sign-out.
typedef DeviceUnregisterer = Future<void> Function({
  required String baseUrl,
  required String installationId,
  required String accessToken,
});

/// Sends one-shot unauthenticated-by-interceptor device unregister requests.
///
/// The captured bearer token is attached directly and no auth interceptor,
/// refresh or sign-out callback is involved, so a 401 cannot re-enter sign-out.
class DioDeviceUnregisterer {
  /// Creates a raw-Dio device unregisterer, optionally using an HTTP adapter.
  new({this._adapter});

  final HttpClientAdapter? _adapter;

  /// Deletes [installationId] from [baseUrl] with the captured [accessToken].
  Future<void> unregister({
    required String baseUrl,
    required String installationId,
    required String accessToken,
  }) async {
    final dio = Dio(
      BaseOptions(
        connectTimeout: OperationalTimings.deviceUnregisterTimeout,
        sendTimeout: OperationalTimings.deviceUnregisterTimeout,
        receiveTimeout: OperationalTimings.deviceUnregisterTimeout,
      ),
    );
    final adapter = _adapter;
    if (adapter != null) {
      dio.httpClientAdapter = adapter;
    }
    try {
      final uri = Uri.parse(
        '$baseUrl/v1/devices/${Uri.encodeComponent(installationId)}',
      );
      await dio.delete<dynamic>(
        uri.toString(),
        options: Options(
          headers: <String, dynamic>{
            'Authorization': 'Bearer $accessToken',
            'Idempotency-Key': generateIdempotencyKey(),
          },
        ),
      );
    } finally {
      dio.close(force: true);
    }
  }
}

/// Provides the best-effort device unregisterer used by sign-out.
final deviceUnregistererProvider = Provider<DeviceUnregisterer>((ref) {
  return DioDeviceUnregisterer().unregister;
});

/// Controls the current auth session, sign-out wipe and token provider.
class AuthController extends Notifier<AuthState> {
  AuthGateway? _gateway;
  ServerConfig? _config;
  String? _serverUrl;
  AuthSession? _session;
  AuthUser? _currentUser;
  GatewayTokenProvider? _tokenProvider;
  ApiClient? _apiClient;
  StreamSubscription<AuthSession?>? _subscription;
  Future<void>? _signOutInFlight;
  Future<void>? _completeSignOutInFlight;
  bool _disposed = false;
  bool _resolving = false;

  @override
  AuthState build() {
    ref.onDispose(_dispose);
    return const AuthState.signedOut();
  }

  /// Attaches the gateway created for [config] at [serverUrl].
  ///
  /// Cancels any previous auth-state subscription and prepares a fresh token
  /// provider and API client for the new server.
  Future<void> attachGateway({
    required AuthGateway gateway,
    required ServerConfig config,
    required String serverUrl,
  }) async {
    final previousTokens = _tokenProvider;
    previousTokens?.detach();
    _tokenProvider = null;
    _apiClient = null;
    await _subscription?.cancel();
    _subscription = null;
    _gateway = gateway;
    _config = config;
    _serverUrl = serverUrl;
    _session = null;
    _currentUser = null;
    late final GatewayTokenProvider tokens;
    tokens = GatewayTokenProvider(
      gateway: gateway,
      onSignOut: () => _handleProviderSignOut(tokens),
    );
    _tokenProvider = tokens;
    _apiClient = ref.read(apiClientFactoryProvider)(
      serverUrl,
      tokens,
      tokens.onSignOut,
    );
    if (!_disposed) {
      state = const AuthState.signedOut();
    }
  }

  /// Restores the persisted session through the attached gateway.
  ///
  /// Returns the signed-in user, or `null` when signed out. Subscribes to
  /// gateway auth-state changes for later interactive sign-in/out events.
  Future<AuthUser?> resolveSession() async {
    final gateway = _gateway;
    if (gateway == null) {
      throw StateError('Auth gateway is not attached.');
    }
    state = const AuthState.bootstrapping();
    _resolving = true;
    await _subscription?.cancel();
    _subscription = gateway.authStateChanges().listen(
      _handleStreamEvent,
      onError: (Object error, StackTrace stackTrace) {
        _debugLog('auth stream error (${error.runtimeType})');
      },
    );
    try {
      final session = await gateway.restoreSession();
      _resolving = false;
      if (_disposed) {
        return null;
      }
      if (session == null) {
        _session = null;
        _currentUser = null;
        _tokenProvider?.clearSession();
        state = const AuthState.signedOut();
        return null;
      }
      _applySession(session);
      return _currentUser;
    } on Object catch (error) {
      _resolving = false;
      _debugLog('session restore failed (${error.runtimeType})');
      if (!_disposed) {
        state = const AuthState.signedOut();
      }
      return null;
    }
  }

  /// Applies an auth-state event from the gateway stream.
  Future<void> onAuthStateChanged(AuthSession? session) async {
    if (_disposed) {
      return;
    }
    if (session != null) {
      _applySession(session);
      return;
    }
    if (_signOutInFlight != null || _completeSignOutInFlight != null) {
      return;
    }
    await completeSignOut(discardPending: true);
  }

  /// Signs out through the gateway and wipes all local user data.
  Future<void> signOut({bool discardPending = false}) {
    final existing = _signOutInFlight;
    if (existing != null) {
      return existing;
    }
    late final Future<void> future;
    future = _performSignOut(discardPending: discardPending).whenComplete(() {
      if (identical(_signOutInFlight, future)) {
        _signOutInFlight = null;
      }
    });
    _signOutInFlight = future;
    return future;
  }

  /// Wipes local user data, outbox and the stored session.
  ///
  /// Device metadata ([LocalMetaKeys.serverUrl],
  /// [LocalMetaKeys.installationId]), the cached config and its server key are
  /// preserved. The device is unregistered best effort using the current
  /// session before the token is cleared.
  ///
  /// Both values of [discardPending] wipe the outbox because sign-out always
  /// discards local pending changes; the flag is retained for Phase 4 notice
  /// semantics and future sync integration.
  Future<void> completeSignOut({bool discardPending = false}) {
    final existing = _completeSignOutInFlight;
    if (existing != null) {
      return existing;
    }
    late final Future<void> future;
    future = _performCompleteSignOut(discardPending: discardPending)
        .whenComplete(() {
          if (identical(_completeSignOutInFlight, future)) {
            _completeSignOutInFlight = null;
          }
        });
    _completeSignOutInFlight = future;
    return future;
  }

  /// Returns the current user, if signed in.
  AuthUser? currentUser() => _currentUser;

  /// Returns the current session, if signed in.
  AuthSession? session() => _session;

  /// Returns the attached server configuration, if booted.
  ServerConfig? config() => _config;

  /// Returns the normalized server URL, if attached.
  String? serverUrl() => _serverUrl;

  /// Returns the attached gateway, if any.
  AuthGateway? gateway() => _gateway;

  /// Returns the token provider for the attached gateway, if any.
  GatewayTokenProvider? tokenProvider() => _tokenProvider;

  /// Returns the API client for the attached server, if any.
  ApiClient? apiClient() => _apiClient;

  Future<void> _performSignOut({required bool discardPending}) async {
    final gateway = _gateway;
    if (gateway != null) {
      try {
        await gateway.signOut().timeout(
          OperationalTimings.authCleanupTimeout,
          onTimeout: () {},
        );
      } on Object catch (error) {
        _debugLog('gateway sign-out failed (${error.runtimeType})');
      }
    }
    await completeSignOut(discardPending: discardPending);
  }

  Future<void> _performCompleteSignOut({required bool discardPending}) async {
    final database = ref.read(appDatabaseProvider);
    final localMeta = ref.read(localMetaDaoProvider);
    final sessionStore = ref.read(secureSessionStoreProvider);
    final gateway = _gateway;
    final baseUrl = _serverUrl;
    final token =
        _session?.accessToken ?? _tokenProvider?.currentSession?.accessToken;
    final tokens = _tokenProvider;
    tokens?.clearSession();
    _session = null;
    _currentUser = null;
    final installationId = await localMeta.get(LocalMetaKeys.installationId);
    if (installationId != null &&
        installationId.isNotEmpty &&
        token != null &&
        token.isNotEmpty &&
        baseUrl != null &&
        baseUrl.isNotEmpty) {
      final unregisterer = ref.read(deviceUnregistererProvider);
      unawaited(
        _unregisterDeviceBestEffort(
          unregisterer,
          baseUrl: baseUrl,
          installationId: installationId,
          accessToken: token,
        ),
      );
    }
    await database.wipeUserData();
    await _clearGatewayLocalSession(gateway);
    await sessionStore.clear();
    if (!_disposed) {
      state = const AuthState.signedOut();
    }
  }

  Future<void> _handleProviderSignOut(GatewayTokenProvider tokens) {
    if (!identical(_tokenProvider, tokens)) {
      return Future<void>.value();
    }
    if (_signOutInFlight != null || _completeSignOutInFlight != null) {
      return Future<void>.value();
    }
    return signOut(discardPending: true);
  }

  Future<void> _unregisterDeviceBestEffort(
    DeviceUnregisterer unregisterer, {
    required String baseUrl,
    required String installationId,
    required String accessToken,
  }) async {
    try {
      await unregisterer(
        baseUrl: baseUrl,
        installationId: installationId,
        accessToken: accessToken,
      ).timeout(OperationalTimings.deviceUnregisterTimeout, onTimeout: () {});
    } on Object catch (error) {
      _debugLog('device unregister failed (${error.runtimeType})');
    }
  }

  Future<void> _clearGatewayLocalSession(AuthGateway? gateway) async {
    if (gateway == null) {
      return;
    }
    try {
      await gateway.clearLocalSession().timeout(
        OperationalTimings.authCleanupTimeout,
        onTimeout: () {},
      );
    } on Object catch (error) {
      _debugLog('local session clear failed (${error.runtimeType})');
    }
  }

  void _handleStreamEvent(AuthSession? session) {
    if (_resolving) {
      if (session != null) {
        _applySession(session);
      }
      return;
    }
    unawaited(onAuthStateChanged(session));
  }

  void _applySession(AuthSession session) {
    _session = session;
    _currentUser = AuthUser.fromSession(session);
    final tokens = _tokenProvider;
    if (tokens != null) {
      tokens.currentSession = session;
    }
    if (!_disposed) {
      state = AuthState.signedIn(session.userId);
    }
  }

  void _dispose() {
    _disposed = true;
    final subscription = _subscription;
    _subscription = null;
    if (subscription != null) {
      unawaited(subscription.cancel());
    }
  }

  void _debugLog(String message) {
    if (!kDebugMode) {
      return;
    }
    debugPrint('auth: $message');
  }
}

/// Provides the auth controller and its [AuthState].
final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);
