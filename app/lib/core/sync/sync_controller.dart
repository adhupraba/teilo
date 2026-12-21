import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint, kDebugMode;
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:teilo/core/api/api.dart' as api;
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/database/providers.dart';
import 'package:teilo/core/sync/bootstrap_engine.dart';
import 'package:teilo/core/sync/connectivity_gateway.dart';
import 'package:teilo/core/sync/group_snapshot_refresher.dart';
import 'package:teilo/core/sync/mutation_writer.dart';
import 'package:teilo/core/sync/notice_controller.dart';
import 'package:teilo/core/sync/pull_engine.dart';
import 'package:teilo/core/sync/push_engine.dart';
import 'package:teilo/core/sync/snapshot_loader.dart';
import 'package:teilo/core/sync/sync_state.dart';
import 'package:teilo/core/sync/triggers.dart';
import 'package:teilo/core/time/clock.dart';
import 'package:teilo/core/time/clock_timer.dart';
import 'package:teilo/core/time/operational_timings.dart';
import 'package:teilo/core/time/system_clock.dart';

/// Provides the clock shared by sync engines and the controller.
final syncClockProvider = Provider<TeiloClock>((ref) => const SystemClock());

/// Provides the timer scheduler used for fallback polling.
final syncTimersProvider = Provider<ClockTimers>(
  (ref) => const SystemClockTimers(),
);

/// Provides the current auth state for sync wiring and test overrides.
final syncAuthStateProvider = Provider<AuthState>((ref) {
  return ref.watch(authControllerProvider);
});

/// Provides the attached [api.ApiClient] for the signed-in session.
final Provider<api.ApiClient> syncApiClientProvider =
    Provider.autoDispose<api.ApiClient>((ref) {
      ref.watch(syncAuthStateProvider);
      final client = ref.read(authControllerProvider.notifier).apiClient();
      if (client == null) {
        throw StateError('API client is not attached.');
      }
      return client;
    });

/// Provides the signed-in user id required by sync providers.
final Provider<String> syncUserIdProvider = Provider.autoDispose<String>((ref) {
  final state = ref.watch(syncAuthStateProvider);
  if (state is AuthSignedIn) {
    return state.userId;
  }
  throw StateError('No signed-in user is available for sync.');
});

/// Provides the SSE cursor connection for the current session.
final Provider<api.SseConnection> syncSseConnectionProvider =
    Provider.autoDispose<api.SseConnection>((ref) {
      final client = ref.watch(syncApiClientProvider);
      final connection = client.watchSync();
      ref.onDispose(() {
        unawaited(connection.dispose());
      });
      return connection;
    });

/// Creates a fresh SSE connection when returning from background.
///
/// The background lifecycle disposes the live SSE stream; foreground resume
/// asks this factory for a new connection over the current authenticated API
/// client. Tests override it with a fake connection factory.
typedef SyncSseConnectionFactory = api.SseConnection Function(
  api.ApiClient client,
);

/// Provides the factory used to create a new SSE connection on resume.
final Provider<SyncSseConnectionFactory> syncSseConnectionFactoryProvider =
    Provider<SyncSseConnectionFactory>((ref) {
      return (client) => client.watchSync();
    });

/// Provides the group snapshot loader.
final Provider<SnapshotLoader> snapshotLoaderProvider =
    Provider.autoDispose<SnapshotLoader>((ref) {
      return ApiSnapshotLoader(ref.watch(syncApiClientProvider));
    });

/// Provides the concrete [GroupSnapshotRefresher] implementation.
final Provider<GroupSnapshotRefresher> groupSnapshotRefresherProvider =
    Provider.autoDispose<GroupSnapshotRefresher>((ref) {
      return ApiGroupSnapshotRefresher(
        db: ref.watch(appDatabaseProvider),
        loader: ref.watch(snapshotLoaderProvider),
        userId: ref.watch(syncUserIdProvider),
      );
    });

/// Provides the bootstrap engine for the signed-in user.
final Provider<BootstrapEngine> bootstrapEngineProvider =
    Provider.autoDispose<BootstrapEngine>((ref) {
      return BootstrapEngine(
        db: ref.watch(appDatabaseProvider),
        api: ref.watch(syncApiClientProvider),
        userId: ref.watch(syncUserIdProvider),
      );
    });

/// Provides the pull engine for the signed-in user.
final Provider<PullEngine> pullEngineProvider =
    Provider.autoDispose<PullEngine>((ref) {
      final noticeController = ref.read(noticeControllerProvider.notifier);
      return PullEngine(
        db: ref.watch(appDatabaseProvider),
        api: ref.watch(syncApiClientProvider),
        userId: ref.watch(syncUserIdProvider),
        snapshotLoader: ref.watch(snapshotLoaderProvider),
        clock: ref.watch(syncClockProvider),
        onNotice: noticeController.enqueue,
      );
    });

Future<void> _recoverAuth(AuthController auth) async {
  final tokens = auth.tokenProvider();
  if (tokens == null) {
    return;
  }
  final refreshed = await tokens.refreshSession();
  if (!refreshed) {
    await tokens.notifySignOut();
  }
}

/// Provides the push engine wired to notices, auth recovery and snapshots.
final Provider<PushEngine> pushEngineProvider =
    Provider.autoDispose<PushEngine>((ref) {
      final noticeController = ref.read(noticeControllerProvider.notifier);
      final authController = ref.read(authControllerProvider.notifier);
      return PushEngine(
        db: ref.watch(appDatabaseProvider),
        api: ref.watch(syncApiClientProvider),
        userId: ref.watch(syncUserIdProvider),
        refresher: ref.watch(groupSnapshotRefresherProvider),
        clock: ref.watch(syncClockProvider),
        onNotice: noticeController.enqueue,
        onAuthRequired: () => _recoverAuth(authController),
      );
    });

/// Provides the local-first mutation writer wired to kick the sync controller.
final Provider<MutationWriter> mutationWriterProvider =
    Provider.autoDispose<MutationWriter>((ref) {
      final syncController = ref.read(syncControllerProvider.notifier);
      return MutationWriter(
        db: ref.watch(appDatabaseProvider),
        userId: ref.watch(syncUserIdProvider),
        clock: ref.watch(syncClockProvider),
        kickSync: () {
          unawaited(syncController.kick());
        },
      );
    });

/// Riverpod controller coordinating bootstrap, push, pull, triggers and status.
class SyncController extends Notifier<SyncState> {
  TeiloClock? _clock;
  ClockTimers? _timers;
  String? _userId;
  api.SseConnection? _sseConnection;
  bool _bootstrapped = false;
  bool _sseStarted = false;
  // Cancelled in _dispose() before the provider state is discarded.
  // ignore: cancel_subscriptions
  StreamSubscription<bool>? _connectivitySubscription;
  // Cancelled in _dispose() before the provider state is discarded.
  // ignore: cancel_subscriptions
  StreamSubscription<api.CursorEvent>? _cursorSubscription;
  // Cancelled in _dispose() before the provider state is discarded.
  // ignore: cancel_subscriptions
  StreamSubscription<bool>? _sseConnectedSubscription;
  // Cancelled in _dispose() before the provider state is discarded.
  // ignore: cancel_subscriptions
  StreamSubscription<int>? _pendingSubscription;
  ClockTimer? _fallbackTimer;
  Future<void>? _runInFlight;
  Future<void>? _bootstrapInFlight;
  bool _followUpRequested = false;
  bool _signedIn = false;
  bool _appResumed = true;
  bool _sseConnected = false;
  bool _disposed = false;
  int _generation = 0;

  @override
  SyncState build() {
    _cancelResources();
    _generation++;
    _disposed = false;
    _runInFlight = null;
    _bootstrapInFlight = null;
    _followUpRequested = false;
    _sseConnected = false;
    _bootstrapped = false;
    _sseStarted = false;
    _sseConnection = null;

    final auth = ref.watch(syncAuthStateProvider);
    _signedIn = auth is AuthSignedIn;
    _userId = auth is AuthSignedIn ? auth.userId : null;
    _clock = ref.watch(syncClockProvider);
    _timers = ref.watch(syncTimersProvider);

    final connectivity = ref.watch(connectivityGatewayProvider);
    _connectivitySubscription = connectivity.online.listen(
      _onConnectivityChanged,
    );

    final db = ref.watch(appDatabaseProvider);
    _pendingSubscription = db.outboxDao.watchPendingCount().listen(
      _onPendingCount,
    );

    if (_signedIn) {
      _attachSseConnection(ref.watch(syncSseConnectionProvider));
    }

    ref.listen<AuthState>(syncAuthStateProvider, (previous, next) {
      if (next is! AuthSignedIn) {
        _handleSessionEnded();
      }
    });
    ref.onDispose(_dispose);
    unawaited(_loadInitialMeta());
    _updateFallbackTimer();
    return const SyncState();
  }

  void _handleSessionEnded() {
    _signedIn = false;
    _userId = null;
    _bootstrapped = false;
    _followUpRequested = false;
    _generation++;
    _cancelResources();
    _updateState(
      _generation,
      status: const SyncStatus.idle(),
      bootstrapped: false,
    );
  }

  bool _isCurrent(int generation) {
    return !_disposed && generation == _generation;
  }

  void _updateState(
    int generation, {
    SyncStatus? status,
    int? pendingCount,
    DateTime? lastSyncedAt,
    bool? bootstrapped,
  }) {
    if (!_isCurrent(generation)) {
      return;
    }
    state = SyncState(
      status: status ?? state.status,
      pendingCount: pendingCount ?? state.pendingCount,
      lastSyncedAt: lastSyncedAt ?? state.lastSyncedAt,
      bootstrapped: bootstrapped ?? state.bootstrapped,
    );
  }

  Future<void> _loadInitialMeta() async {
    final generation = _generation;
    final localMeta = ref.read(localMetaDaoProvider);
    final rawLastSync = await localMeta.get(LocalMetaKeys.lastSyncAt);
    final done = await localMeta.get(LocalMetaKeys.bootstrapDone) == 'true';
    final storedUser = await localMeta.get(LocalMetaKeys.userId);
    final cursor = await localMeta.get(LocalMetaKeys.cursor);
    if (!_isCurrent(generation)) {
      return;
    }
    var matching =
        _signedIn &&
        _userId != null &&
        done &&
        storedUser == _userId &&
        cursor != null &&
        int.tryParse(cursor) != null;
    if (matching && _bootstrapInFlight == null) {
      try {
        await ref.read(pushEngineProvider).recoverFromRestart();
      } on Object {
        // Recovery is retried by ensureBootstrapped before drains.
      }
      if (!_isCurrent(generation) || !_signedIn) {
        return;
      }
    } else if (matching) {
      // Wait for the active ensureBootstrapped call to complete recovery.
      matching = false;
    }
    if (matching) {
      _bootstrapped = true;
    }
    DateTime? lastSyncedAt;
    if (rawLastSync != null && rawLastSync.isNotEmpty) {
      final millis = int.tryParse(rawLastSync);
      lastSyncedAt = millis != null
          ? DateTime.fromMillisecondsSinceEpoch(millis, isUtc: true)
          : DateTime.tryParse(rawLastSync)?.toUtc();
    }
    _updateState(
      generation,
      lastSyncedAt: lastSyncedAt,
      bootstrapped: _bootstrapped || matching,
    );
    _startSseIfReady();
    _updateFallbackTimer();
  }

  void _attachSseConnection(api.SseConnection sse) {
    _sseConnection = sse;
    _sseStarted = false;
    _sseConnected = false;
    _cursorSubscription = sse.cursorEvents.listen(
      (_) {
        unawaited(kick());
      },
      onError: (Object error, StackTrace stackTrace) {
        _debugLog('sse cursor stream error (${error.runtimeType})');
      },
    );
    _sseConnectedSubscription = sse.connected.listen(
      handleSseConnectionChanged,
      onError: (Object error, StackTrace stackTrace) {
        _debugLog('sse connection stream error (${error.runtimeType})');
      },
    );
  }

  void _stopSse() {
    final cursor = _cursorSubscription;
    _cursorSubscription = null;
    if (cursor != null) {
      unawaited(cursor.cancel());
    }
    final connected = _sseConnectedSubscription;
    _sseConnectedSubscription = null;
    if (connected != null) {
      unawaited(connected.cancel());
    }
    final connection = _sseConnection;
    _sseConnection = null;
    _sseStarted = false;
    _sseConnected = false;
    if (connection != null) {
      unawaited(connection.dispose());
    }
  }

  void _startSseIfReady() {
    if (_disposed ||
        !_signedIn ||
        !_bootstrapped ||
        !_appResumed ||
        _sseStarted ||
        _sseConnection == null) {
      return;
    }
    _sseStarted = true;
    unawaited(_sseConnection!.start().catchError((Object _) {}));
  }

  void _ensureSseConnectionForResume() {
    if (_disposed || !_signedIn || _sseConnection != null) {
      return;
    }
    try {
      final client = ref.read(syncApiClientProvider);
      final factory = ref.read(syncSseConnectionFactoryProvider);
      _attachSseConnection(factory(client));
    } on Object catch (error) {
      _debugLog('sse reconnect unavailable (${error.runtimeType})');
      return;
    }
    _startSseIfReady();
  }

  void _onPendingCount(int count) {
    _updateState(_generation, pendingCount: count);
  }

  void _onConnectivityChanged(bool online) {
    if (_disposed) {
      return;
    }
    if (!online) {
      if (state.status is SyncIdle) {
        _updateState(_generation, status: const SyncStatus.offline());
      }
      return;
    }
    unawaited(kick());
  }

  /// Requests a sync run, coalescing triggers into one follow-up run.
  ///
  /// Trigger sources: post-mutation writes, connectivity regained, app resume,
  /// FCM data messages and SSE cursor events.
  Future<void> kick() => _requestRun();

  /// Runs a manual sync now, sharing the single-flight controller run.
  Future<void> syncNow() => _requestRun();

  /// Handles an FCM data message, kicking sync when it signals stale data.
  void handleFcmData(Map<String, Object?> data) {
    if (shouldSyncForFcmData(data)) {
      unawaited(kick());
    }
  }

  /// Alias for [handleFcmData] used by notification wiring.
  void handleFcmMessage(Map<String, Object?> data) => handleFcmData(data);

  /// Handles app lifecycle changes, cancelling fallback when backgrounded and
  /// triggering sync when resumed.
  void handleAppLifecycleState(AppLifecycleState lifecycleState) {
    if (_disposed) {
      return;
    }
    switch (lifecycleState) {
      case AppLifecycleState.resumed:
        _appResumed = true;
        _ensureSseConnectionForResume();
        _updateFallbackTimer();
        if (_signedIn) {
          unawaited(kick());
        }
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        _appResumed = false;
        _stopSse();
        _updateFallbackTimer();
    }
  }

  /// Updates SSE connectivity and starts or cancels foreground fallback
  /// polling.
  void handleSseConnectionChanged(bool connected) {
    if (_disposed) {
      return;
    }
    _sseConnected = connected;
    _updateFallbackTimer();
  }

  void _updateFallbackTimer() {
    final shouldPoll =
        !_disposed &&
        _signedIn &&
        _bootstrapped &&
        _appResumed &&
        !_sseConnected;
    final current = _fallbackTimer;
    if (!shouldPoll) {
      current?.cancel();
      _fallbackTimer = null;
      return;
    }
    if (current != null && current.isActive) {
      return;
    }
    current?.cancel();
    final timers = _timers;
    if (timers == null) {
      return;
    }
    _fallbackTimer = timers.periodic(
      OperationalTimings.syncFallbackInterval,
      () {
        if (!_disposed &&
            _signedIn &&
            _bootstrapped &&
            _appResumed &&
            !_sseConnected) {
          unawaited(kick());
        }
      },
    );
  }

  Future<void> _requestRun() {
    if (_disposed || !_signedIn) {
      return Future<void>.value();
    }
    if (!_bootstrapped) {
      final bootstrap = _bootstrapInFlight;
      if (bootstrap != null) {
        _followUpRequested = true;
        return bootstrap;
      }
      return Future<void>.value();
    }
    final active = _runInFlight;
    if (active != null) {
      _followUpRequested = true;
      return active;
    }
    final generation = _generation;
    late final Future<void> future;
    future = _runLoop(generation).whenComplete(() {
      if (identical(_runInFlight, future)) {
        _runInFlight = null;
      }
      if (_followUpRequested &&
          _isCurrent(generation) &&
          _signedIn &&
          _bootstrapped &&
          !_disposed) {
        _followUpRequested = false;
        unawaited(_requestRun());
      }
    });
    _runInFlight = future;
    return future;
  }

  Future<void> _runLoop(int generation) async {
    do {
      _followUpRequested = false;
      await _runOnce(generation);
    } while (_followUpRequested &&
        _isCurrent(generation) &&
        _signedIn &&
        _bootstrapped &&
        !_disposed);
  }

  Future<void> _runOnce(int generation) async {
    if (!_isCurrent(generation) || !_signedIn || _disposed) {
      return;
    }
    _updateState(generation, status: const SyncStatus.syncing());
    try {
      final online = await ref.read(connectivityGatewayProvider).isOnline();
      if (!_isCurrent(generation)) {
        return;
      }
      if (!online) {
        _updateState(generation, status: const SyncStatus.offline());
        return;
      }
      await _drainResyncGroups(generation);
      if (!_isCurrent(generation)) {
        return;
      }
      final pushEngine = ref.read(pushEngineProvider);
      await pushEngine.drain(includeResync: false);
      final pushFailure = pushEngine.consumeLastTransientFailure();
      if (!_isCurrent(generation)) {
        return;
      }
      await ref.read(pullEngineProvider).pullOnce();
      if (!_isCurrent(generation)) {
        return;
      }
      if (pushFailure != null) {
        final pushStatus = pushFailure is api.NetworkFailure
            ? const SyncStatus.offline()
            : SyncStatus.retrying(pushFailure.messageKey);
        _updateState(generation, status: pushStatus);
        return;
      }
      final now = (_clock ?? const SystemClock()).now().toUtc();
      await ref
          .read(localMetaDaoProvider)
          .set(LocalMetaKeys.lastSyncAt, '${now.millisecondsSinceEpoch}');
      if (!_isCurrent(generation)) {
        return;
      }
      _updateState(
        generation,
        status: const SyncStatus.idle(),
        lastSyncedAt: now,
      );
    } on Object catch (error) {
      if (!_isCurrent(generation)) {
        return;
      }
      final status = switch (error) {
        api.NetworkFailure() => const SyncStatus.offline(),
        api.ApiFailure(:final messageKey) => SyncStatus.retrying(messageKey),
        _ => const SyncStatus.retrying('unexpected'),
      };
      _updateState(generation, status: status);
    }
  }

  Future<void> _drainResyncGroups(int generation) async {
    final db = ref.read(appDatabaseProvider);
    final refresher = ref.read(groupSnapshotRefresherProvider);
    final ids = await readResyncGroupIds(db);
    final leftGroups = await readLocallyLeftGroupIds(db, _userId);
    final now = (_clock ?? const SystemClock()).now().toUtc();
    for (final groupId in ids) {
      if (!_isCurrent(generation)) {
        return;
      }
      if (leftGroups.contains(groupId)) {
        await removeResyncGroupId(db, groupId);
        continue;
      }
      try {
        await refresher.refresh(groupId);
        if (!_isCurrent(generation)) {
          return;
        }
        if (!await hasPendingOutboxForGroup(db, groupId)) {
          await removeResyncGroupId(db, groupId);
        }
      } on Object catch (error) {
        if (isTerminalSnapshotFailure(error)) {
          await reconcileTerminalSnapshotFailure(
            db: db,
            groupId: groupId,
            error: error,
            userId: _userId,
            now: now,
          );
        }
        continue;
      }
    }
  }

  /// Ensures the initial bootstrap completed and recovers in-flight outbox
  /// flags before any drain. Intended to be called by `BootController`.
  Future<void> ensureBootstrapped() {
    final existing = _bootstrapInFlight;
    if (existing != null) {
      return existing;
    }
    late final Future<void> future;
    future = _performBootstrap().whenComplete(() {
      if (identical(_bootstrapInFlight, future)) {
        _bootstrapInFlight = null;
      }
    });
    _bootstrapInFlight = future;
    return future;
  }

  Future<void> _performBootstrap() async {
    if (!_signedIn || _disposed) {
      throw StateError('Cannot bootstrap while signed out.');
    }
    final generation = _generation;
    try {
      await ref.read(bootstrapEngineProvider).ensureBootstrapped();
      if (!_isCurrent(generation) || !_signedIn) {
        return;
      }
      await ref.read(pushEngineProvider).recoverFromRestart();
      if (!_isCurrent(generation) || !_signedIn) {
        return;
      }
      _bootstrapped = true;
      _updateState(
        generation,
        bootstrapped: true,
        status: const SyncStatus.idle(),
      );
      _startSseIfReady();
      _updateFallbackTimer();
      if (_followUpRequested) {
        _followUpRequested = false;
        unawaited(_requestRun());
      }
    } on Object {
      if (_isCurrent(generation)) {
        _followUpRequested = false;
      }
      rethrow;
    }
  }

  void _dispose() {
    _disposed = true;
    _generation++;
    _cancelResources();
  }

  void _cancelResources() {
    final connectivity = _connectivitySubscription;
    _connectivitySubscription = null;
    if (connectivity != null) {
      unawaited(connectivity.cancel());
    }
    final pending = _pendingSubscription;
    _pendingSubscription = null;
    if (pending != null) {
      unawaited(pending.cancel());
    }
    _stopSse();
    _fallbackTimer?.cancel();
    _fallbackTimer = null;
  }

  void _debugLog(String message) {
    if (kDebugMode) {
      debugPrint('sync: $message');
    }
  }
}

/// Provides the Riverpod [SyncController] and its [SyncState].
final syncControllerProvider = NotifierProvider<SyncController, SyncState>(
  SyncController.new,
);
