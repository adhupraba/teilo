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
/// owned by [AuthController] so there is at most one `DELETE` per sign-out.
class DeviceRegistration {
  /// Creates a device registration coordinator.
  new({
    required this._db,
    required this._pushService,
    required this._apiClient,
    required this._isSignedIn,
    this._currentUserId,
    TargetPlatform Function()? platform,
    this._logSink,
  }) : _platform = platform ?? (() => defaultTargetPlatform);

  final AppDatabase _db;
  final PushService _pushService;
  final Future<api.ApiClient?> Function() _apiClient;
  final bool Function() _isSignedIn;
  final String? Function()? _currentUserId;
  final TargetPlatform Function() _platform;
  final void Function(String message)? _logSink;

  // Cancelled in dispose() before the provider is discarded.
  // ignore: cancel_subscriptions
  StreamSubscription<String>? _tokenSubscription;
  Future<bool>? _inFlight;
  String? _registeredToken;
  String? _registeredInstallationId;
  String? _registeredUserId;
  bool _retryNeeded = false;
  bool _started = false;
  bool _disposed = false;

  /// Whether a failed or deferred registration is waiting for retry.
  bool get retryPending => _retryNeeded;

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
  /// Pass [tokenOverride] from a token refresh event. Returns `true` when the
  /// installation is registered with the current token.
  Future<bool> ensureRegistered({String? tokenOverride}) {
    if (_disposed) {
      return Future<bool>.syncValue(false);
    }
    final existing = _inFlight;
    if (existing != null) {
      return existing;
    }
    late final Future<bool> future;
    future = _perform(tokenOverride).whenComplete(() {
      if (identical(_inFlight, future)) {
        _inFlight = null;
      }
    });
    _inFlight = future;
    return future;
  }

  Future<bool> _perform(String? tokenOverride) async {
    if (_disposed || !_isSignedIn()) {
      return false;
    }
    var enabled = false;
    try {
      enabled = await _pushService.initialize();
    } on Object catch (error) {
      _debugLog('initialize failed (${error.runtimeType})');
      enabled = false;
    }
    if (!enabled) {
      _retryNeeded = false;
      return false;
    }
    final client = await _apiClient();
    if (client == null) {
      _retryNeeded = true;
      return false;
    }
    var token = tokenOverride?.trim();
    if (token == null || token.isEmpty) {
      try {
        token = (await _pushService.getToken())?.trim();
      } on Object catch (error) {
        _debugLog('token read failed (${error.runtimeType})');
        token = null;
      }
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
    try {
      await client.putDevice(
        installationId,
        api.RegisterDeviceRequest(platform: platform, pushToken: token),
      );
    } on Object catch (error) {
      _retryNeeded = true;
      _debugLog('register failed (${error.runtimeType})');
      return false;
    }
    if (_disposed || !_isSignedIn()) {
      return false;
    }
    _registeredToken = token;
    _registeredInstallationId = installationId;
    _registeredUserId = userId;
    _retryNeeded = false;
    return true;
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
  /// The server-side `DELETE /v1/devices/{installationId}` is owned by
  /// [AuthController.completeSignOut], so this does not call the API.
  void reset() {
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
        apiClient: () async =>
            ref.read(authControllerProvider.notifier).apiClient(),
        isSignedIn: () => ref.read(authControllerProvider) is AuthSignedIn,
        currentUserId: () {
          final auth = ref.read(authControllerProvider);
          return auth is AuthSignedIn ? auth.userId : null;
        },
      );
      ref.onDispose(() {
        unawaited(registration.dispose());
      });
      return registration;
    });
