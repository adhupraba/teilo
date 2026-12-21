import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:teilo/core/api/api.dart' as api;
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/database/providers.dart';
import 'package:teilo/core/push/push_service.dart';
import 'package:uuid/uuid.dart';

const Uuid _uuid = Uuid();

/// Captured server URL and access token for one-shot late-PUT compensation.
@immutable
class DeviceAuthCredentials {
  /// Creates captured credentials for [baseUrl] and [accessToken].
  const new({required this.baseUrl, required this.accessToken});

  /// Normalized server base URL.
  final String baseUrl;

  /// Captured bearer access token; never logged or included in `toString`.
  final String accessToken;

  @override
  String toString() {
    return 'DeviceAuthCredentials(baseUrl: $baseUrl, accessToken: <redacted>)';
  }
}

/// Maps a Flutter target platform to the server device platform enum.
///
/// Returns `null` for unsupported platforms so no invalid device registration
/// is sent.
String? pushPlatformFor(TargetPlatform platform) {
  return switch (platform) {
    TargetPlatform.android => 'android',
    TargetPlatform.iOS => 'ios',
    _ => null,
  };
}

/// Registers the current installation's FCM token with the server.
///
/// Registration runs after sign-in, on token refresh and on an explicit retry
/// trigger (foreground message or sync completion after a failure). It never
/// starts a timer or polling loop. Best-effort device deletion on sign-out is
/// owned by [AuthController]; only a PUT that completes after the session ends
/// is compensated with a best-effort DELETE so a late registration cannot
/// leave the old token registered.
class DeviceRegistration {
  /// Creates a device registration coordinator.
  new({
    required this._db,
    required this._pushService,
    required this._apiClient,
    required this._isSignedIn,
    this._currentUserId,
    Future<DeviceAuthCredentials?> Function()? credentials,
    this._unregisterer,
    TargetPlatform Function()? platform,
    this._logSink,
  }) : _readCredentials = credentials,
       _platform = platform ?? (() => defaultTargetPlatform);

  final AppDatabase _db;
  final PushService _pushService;
  final Future<api.ApiClient?> Function() _apiClient;
  final bool Function() _isSignedIn;
  final String? Function()? _currentUserId;
  final Future<DeviceAuthCredentials?> Function()? _readCredentials;
  final DeviceUnregisterer? _unregisterer;
  final TargetPlatform Function() _platform;
  final void Function(String message)? _logSink;

  // Cancelled in dispose() before the provider is discarded.
  // ignore: cancel_subscriptions
  StreamSubscription<String>? _tokenSubscription;
  Future<bool>? _inFlight;
  int _inFlightGeneration = -1;
  String? _queuedTokenOverride;
  bool _rerunAfterInFlight = false;
  String? _registeredToken;
  String? _registeredInstallationId;
  String? _registeredUserId;
  int _sessionGeneration = 0;
  bool _retryNeeded = false;
  bool _started = false;
  bool _disposed = false;

  /// Whether a failed or deferred registration is waiting for retry.
  bool get retryPending => _retryNeeded;

  /// Whether this coordinator has been disposed.
  bool get isDisposed => _disposed;

  /// Starts listening for token refresh events. Safe to call more than once.
  void start() {
    if (_started || _disposed) {
      return;
    }
    _started = true;
    try {
      _tokenSubscription = _pushService.onTokenRefresh().listen(
        (token) {
          unawaited(ensureRegistered(tokenOverride: token));
        },
        onError: (Object error, StackTrace stackTrace) {
          _debugLog('token refresh stream error (${error.runtimeType})');
        },
      );
    } on Object catch (error) {
      _debugLog('token refresh unavailable (${error.runtimeType})');
    }
  }

  /// Registers the current token when needed, coalescing concurrent attempts.
  ///
  /// Pass [tokenOverride] from a token refresh event. A refresh received while
  /// another registration is in flight is queued and replayed once after that
  /// attempt finishes when it differs from the registered token.
  Future<bool> ensureRegistered({String? tokenOverride}) {
    if (_disposed) {
      return Future<bool>.syncValue(false);
    }
    final normalized = tokenOverride?.trim();
    final existing = _inFlight;
    if (existing != null) {
      if (_inFlightGeneration != _sessionGeneration) {
        _rerunAfterInFlight = true;
      }
      if (normalized != null && normalized.isNotEmpty) {
        _queuedTokenOverride = normalized;
      }
      return existing;
    }
    final generation = _sessionGeneration;
    late final Future<bool> future;
    future = _perform(normalized).whenComplete(() {
      if (identical(_inFlight, future)) {
        _inFlight = null;
        _inFlightGeneration = -1;
      }
      if (_disposed) {
        _queuedTokenOverride = null;
        _rerunAfterInFlight = false;
        return;
      }
      final pending = _queuedTokenOverride;
      final rerun = _rerunAfterInFlight;
      _queuedTokenOverride = null;
      _rerunAfterInFlight = false;
      if (pending != null && pending != _registeredToken) {
        unawaited(ensureRegistered(tokenOverride: pending));
      } else if (rerun) {
        unawaited(ensureRegistered());
      }
    });
    _inFlight = future;
    _inFlightGeneration = generation;
    return future;
  }

  Future<bool> _perform(String? tokenOverride) async {
    final generation = _sessionGeneration;
    bool active() =>
        !_disposed && _isSignedIn() && generation == _sessionGeneration;
    try {
      if (!active()) {
        return false;
      }
      var enabled = false;
      try {
        enabled = await _pushService.initialize();
      } on Object catch (error) {
        _debugLog('initialize failed (${error.runtimeType})');
        enabled = false;
      }
      if (!active()) {
        return false;
      }
      if (!enabled) {
        _retryNeeded = false;
        return false;
      }
      api.ApiClient? client;
      try {
        client = await _apiClient();
      } on Object catch (error) {
        _debugLog('api client unavailable (${error.runtimeType})');
        client = null;
      }
      if (!active()) {
        return false;
      }
      if (client == null) {
        _retryNeeded = true;
        return false;
      }
      var token = tokenOverride;
      if (token == null || token.isEmpty) {
        try {
          token = (await _pushService.getToken())?.trim();
        } on Object catch (error) {
          _debugLog('token read failed (${error.runtimeType})');
          token = null;
        }
      }
      if (!active()) {
        return false;
      }
      if (token == null || token.isEmpty) {
        _retryNeeded = true;
        return false;
      }
      final platform = pushPlatformFor(_platform());
      if (platform == null) {
        _retryNeeded = false;
        return false;
      }
      final installationId = await _ensureInstallationId();
      if (!active()) {
        return false;
      }
      if (installationId == null) {
        _retryNeeded = true;
        return false;
      }
      final userId = _currentUserId?.call();
      if (_registeredToken == token &&
          _registeredInstallationId == installationId &&
          _registeredUserId == userId) {
        _retryNeeded = false;
        return true;
      }
      if (!active()) {
        return false;
      }
      DeviceAuthCredentials? credentials;
      final credentialReader = _readCredentials;
      if (credentialReader != null) {
        try {
          credentials = await credentialReader();
        } on Object catch (error) {
          _debugLog('credential capture failed (${error.runtimeType})');
          credentials = null;
        }
        if (!active()) {
          return false;
        }
      }
      try {
        await client.putDevice(
          installationId,
          api.RegisterDeviceRequest(platform: platform, pushToken: token),
        );
      } on Object catch (error) {
        if (active()) {
          _retryNeeded = true;
        }
        _debugLog('register failed (${error.runtimeType})');
        return false;
      }
      if (!active()) {
        await _compensateLatePut(credentials, installationId);
        return false;
      }
      _registeredToken = token;
      _registeredInstallationId = installationId;
      _registeredUserId = userId;
      _retryNeeded = false;
      return true;
    } on Object catch (error) {
      _debugLog('registration failed (${error.runtimeType})');
      if (active()) {
        _retryNeeded = true;
      }
      return false;
    }
  }

  Future<void> _compensateLatePut(
    DeviceAuthCredentials? credentials,
    String installationId,
  ) async {
    final unregisterer = _unregisterer;
    if (credentials == null || unregisterer == null) {
      _debugLog('late put cleanup unavailable');
      return;
    }
    try {
      await unregisterer(
        baseUrl: credentials.baseUrl,
        installationId: installationId,
        accessToken: credentials.accessToken,
      );
    } on Object catch (error) {
      _debugLog('late put cleanup failed (${error.runtimeType})');
    }
  }

  /// Retries a previously failed or deferred registration once.
  Future<bool> retryIfNeeded() {
    if (!_retryNeeded) {
      return Future<bool>.syncValue(false);
    }
    return ensureRegistered();
  }

  /// Clears cached registration state after sign-out.
  ///
  /// The normal server-side `DELETE /v1/devices/{installationId}` is owned by
  /// [AuthController.completeSignOut]; an in-flight PUT that finishes after
  /// this reset is compensated with a best-effort delete.
  void reset() {
    _sessionGeneration++;
    _queuedTokenOverride = null;
    _rerunAfterInFlight = false;
    _registeredToken = null;
    _registeredInstallationId = null;
    _registeredUserId = null;
    _retryNeeded = false;
  }

  /// Stops listening for token refresh events.
  Future<void> dispose() async {
    if (_disposed) {
      return;
    }
    _disposed = true;
    _sessionGeneration++;
    _queuedTokenOverride = null;
    _rerunAfterInFlight = false;
    final subscription = _tokenSubscription;
    _tokenSubscription = null;
    if (subscription != null) {
      await subscription.cancel();
    }
  }

  Future<String?> _ensureInstallationId() async {
    try {
      final existing = (await _db.localMetaDao.get(
        LocalMetaKeys.installationId,
      ))?.trim();
      if (existing != null && existing.isNotEmpty) {
        return existing;
      }
      final generated = _uuid.v7();
      await _db.localMetaDao.set(LocalMetaKeys.installationId, generated);
      return generated;
    } on Object catch (error) {
      _debugLog('installation id failed (${error.runtimeType})');
      return null;
    }
  }

  void _debugLog(String message) {
    if (!kDebugMode) {
      return;
    }
    final sink = _logSink ?? debugPrint;
    sink('device-registration: $message');
  }
}

/// Provides the device registration coordinator for the signed-in session.
final Provider<DeviceRegistration> deviceRegistrationProvider =
    Provider.autoDispose<DeviceRegistration>((ref) {
      final registration = DeviceRegistration(
        db: ref.watch(appDatabaseProvider),
        pushService: ref.watch(pushServiceProvider),
        apiClient: () async {
          if (!ref.mounted) {
            return null;
          }
          return ref.read(authControllerProvider.notifier).apiClient();
        },
        isSignedIn: () {
          if (!ref.mounted) {
            return false;
          }
          return ref.read(authControllerProvider) is AuthSignedIn;
        },
        currentUserId: () {
          if (!ref.mounted) {
            return null;
          }
          final auth = ref.read(authControllerProvider);
          return auth is AuthSignedIn ? auth.userId : null;
        },
        credentials: () async {
          if (!ref.mounted) {
            return null;
          }
          final controller = ref.read(authControllerProvider.notifier);
          final baseUrl = controller.serverUrl();
          final token = await controller.tokenProvider()?.accessToken();
          if (!ref.mounted ||
              baseUrl == null ||
              baseUrl.isEmpty ||
              token == null ||
              token.isEmpty) {
            return null;
          }
          return DeviceAuthCredentials(baseUrl: baseUrl, accessToken: token);
        },
        unregisterer: ref.watch(deviceUnregistererProvider),
      );
      ref.onDispose(() {
        unawaited(registration.dispose());
      });
      return registration;
    });
