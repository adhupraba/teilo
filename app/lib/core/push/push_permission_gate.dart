import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/database/providers.dart';
import 'package:teilo/core/push/push_service.dart';

/// Deliberate, once-per-installation push permission prompt.
///
/// Invoked after the user creates or joins their first group. The prompt is
/// never requested at cold start; `local_meta.push_prompt_requested` is
/// persisted before the OS prompt so a denial or failure is not re-prompted.
/// Concurrent first-group creations/joins share one in-flight request.
class PushPermissionGate {
  /// Creates a permission gate.
  new({
    required this._db,
    required this._pushService,
    this._isSignedIn,
    this._logSink,
  });

  final AppDatabase _db;
  final PushService _pushService;
  final bool Function()? _isSignedIn;
  final void Function(String message)? _logSink;
  Future<PushPermissionStatus?>? _inFlight;

  /// Requests notification permission at most once, after the first group
  /// create or join. Returns the resulting status, or `null` when skipped.
  Future<PushPermissionStatus?> maybeRequestAfterFirstGroup() {
    final existing = _inFlight;
    if (existing != null) {
      return existing;
    }
    late final Future<PushPermissionStatus?> future;
    future = _requestOnce().whenComplete(() {
      if (identical(_inFlight, future)) {
        _inFlight = null;
      }
    });
    _inFlight = future;
    return future;
  }

  Future<PushPermissionStatus?> _requestOnce() async {
    try {
      final localMeta = _db.localMetaDao;
      final requested = await localMeta.get(LocalMetaKeys.pushPromptRequested);
      if (requested == 'true') {
        return null;
      }
      final signedIn = _isSignedIn;
      if (signedIn != null && !signedIn()) {
        return null;
      }
      await localMeta.set(LocalMetaKeys.pushPromptRequested, 'true');
      return await _pushService.requestPermission();
    } on Object catch (error) {
      _debugLog('permission request failed (${error.runtimeType})');
      return PushPermissionStatus.unknown;
    }
  }

  void _debugLog(String message) {
    if (!kDebugMode) {
      return;
    }
    final sink = _logSink ?? debugPrint;
    sink('push-permission: $message');
  }
}

/// Provides the permission gate wired to local metadata and auth state.
final Provider<PushPermissionGate> pushPermissionGateProvider =
    Provider.autoDispose<PushPermissionGate>((ref) {
      return PushPermissionGate(
        db: ref.watch(appDatabaseProvider),
        pushService: ref.watch(pushServiceProvider),
        isSignedIn: () => ref.read(authControllerProvider) is AuthSignedIn,
      );
    });
