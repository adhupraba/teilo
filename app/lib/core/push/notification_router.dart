import 'dart:async';
import 'dart:ui' show Locale;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:teilo/app/deeplinks.dart';
import 'package:teilo/app/router.dart';
import 'package:teilo/app/routes.dart';
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/database/providers.dart';
import 'package:teilo/core/push/device_registration.dart';
import 'package:teilo/core/push/foreground_push.dart';
import 'package:teilo/core/push/push_service.dart';
import 'package:teilo/core/sync/notice_controller.dart';
import 'package:teilo/core/sync/sync_controller.dart';
import 'package:teilo/core/sync/sync_state.dart';
import 'package:teilo/core/sync/triggers.dart';
import 'package:teilo/core/time/clock.dart';
import 'package:teilo/core/time/system_clock.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

const Set<String> _bannerTypes = <String>{
  'expense_added',
  'expense_updated',
  'expense_deleted',
  'settlement_recorded',
  'comment_added',
  'member_joined',
};

const Set<String> _expenseTargetTypes = <String>{
  'expense_added',
  'expense_updated',
  'expense_deleted',
};

/// Routes FCM messages to the in-app banner, sync controller, device
/// registration and notification deep links.
///
/// Foreground messages emit a [ForegroundPushEvent] and kick sync; data
/// `sync` messages only kick sync. Taps wait for boot/session readiness, sync
/// once, and then resolve the target against local data so left groups open
/// read-only with a notice and unknown/expired targets fall back to Groups
/// with a notice and no leaked data.
class NotificationRouter {
  /// Creates a notification router.
  new({
    required this._pushService,
    required this._db,
    required this._deviceRegistration,
    required this._kick,
    required this._syncNow,
    required this._navigate,
    required this._enqueueNotice,
    required this._isSignedIn,
    required this._currentUserId,
    required this._isReady,
    AppLocalizations? l10n,
    TeiloClock? clock,
    this._logSink,
  }) : _l10n = l10n ?? lookupAppLocalizations(const Locale('en')),
       _clock = clock ?? const SystemClock();

  final PushService _pushService;
  final AppDatabase _db;
  final DeviceRegistration _deviceRegistration;
  final Future<void> Function() _kick;
  final Future<void> Function() _syncNow;
  final void Function(String location) _navigate;
  final void Function(NoticeEvent event) _enqueueNotice;
  final bool Function() _isSignedIn;
  final String? Function() _currentUserId;
  final bool Function() _isReady;
  final AppLocalizations _l10n;
  final TeiloClock _clock;
  final void Function(String message)? _logSink;

  final StreamController<ForegroundPushEvent> _foreground =
      StreamController<ForegroundPushEvent>.broadcast();
  final List<Completer<bool>> _readyWaiters = <Completer<bool>>[];

  // Cancelled in dispose() before the router is discarded.
  // ignore: cancel_subscriptions
  StreamSubscription<PushMessage>? _foregroundSubscription;
  // Cancelled in dispose() before the router is discarded.
  // ignore: cancel_subscriptions
  StreamSubscription<PushMessage>? _tappedSubscription;
  Future<void> _tapChain = Future<void>.value();
  String? _activeUserId;
  int _sessionGeneration = 0;
  bool _started = false;
  bool _disposed = false;

  /// Foreground banner events consumed by `InAppBanner`.
  Stream<ForegroundPushEvent> get foregroundEvents => _foreground.stream;

  /// Whether the router and its push listeners have been disposed.
  bool get isDisposed => _disposed;

  /// Initializes push, starts listening for foreground/tap messages and
  /// subscribes device registration to token refresh. Safe to call twice.
  Future<void> start() async {
    if (_started || _disposed) {
      return;
    }
    _started = true;
    try {
      await _pushService.initialize();
    } on Object catch (error) {
      _debugLog('initialize failed (${error.runtimeType})');
    }
    if (_disposed) {
      return;
    }
    _deviceRegistration.start();
    try {
      _foregroundSubscription = _pushService.foregroundMessages().listen(
        _onForegroundMessage,
        onError: (Object error, StackTrace stackTrace) {
          _debugLog('foreground stream error (${error.runtimeType})');
        },
      );
      _tappedSubscription = _pushService.tappedMessages().listen(
        _onTappedMessage,
        onError: (Object error, StackTrace stackTrace) {
          _debugLog('tap stream error (${error.runtimeType})');
        },
      );
    } on Object catch (error) {
      _debugLog('stream unavailable (${error.runtimeType})');
    }
    if (_isSignedIn()) {
      unawaited(_deviceRegistration.ensureRegistered());
    }
  }

  /// Applies auth transitions to device registration and readiness.
  ///
  /// Same-user token refreshes re-emit [AuthSignedIn] with the same user id;
  /// they keep the session generation and pending taps intact. Sign-out or a
  /// different user id cancels pending taps and resets device registration.
  void handleAuthState(AuthState state) {
    if (_disposed) {
      return;
    }
    if (state is AuthSignedIn) {
      final sameUser = _activeUserId == state.userId;
      if (!sameUser) {
        final hadActiveUser = _activeUserId != null;
        _sessionGeneration++;
        _activeUserId = state.userId;
        if (hadActiveUser) {
          _deviceRegistration.reset();
          _cancelPendingTaps();
        }
      }
      unawaited(_deviceRegistration.ensureRegistered());
    } else {
      _sessionGeneration++;
      _activeUserId = null;
      _deviceRegistration.reset();
      _cancelPendingTaps();
    }
    notifyAppStateChanged();
  }

  /// Retries a failed device registration after a sync run completes.
  void onSyncCompleted() {
    if (_disposed) {
      return;
    }
    unawaited(_deviceRegistration.retryIfNeeded());
  }

  /// Wakes any tap waiting for boot/session readiness.
  void notifyAppStateChanged() {
    if (_disposed || !_isSignedIn() || !_isReady()) {
      return;
    }
    final waiters = List<Completer<bool>>.of(_readyWaiters);
    _readyWaiters.clear();
    for (final waiter in waiters) {
      if (!waiter.isCompleted) {
        waiter.complete(true);
      }
    }
  }

  /// Handles a tapped notification message directly (also used by tests).
  Future<void> handleTap(PushMessage message) {
    return _enqueueTap(message);
  }

  void _onForegroundMessage(PushMessage message) {
    if (_disposed) {
      return;
    }
    final data = message.data;
    final typed = <String, Object?>{
      for (final entry in data.entries) entry.key: entry.value,
    };
    if (shouldSyncForFcmData(typed)) {
      unawaited(_kick());
    }
    unawaited(_deviceRegistration.retryIfNeeded());
    final type = data['type'];
    if (type == null || !_bannerTypes.contains(type)) {
      return;
    }
    unawaited(_emitForegroundEvent(message));
  }

  Future<void> _emitForegroundEvent(PushMessage message) async {
    if (_disposed || !_isSignedIn()) {
      return;
    }
    try {
      final event = await _buildForegroundEvent(message);
      if (event == null || _disposed || !_isSignedIn()) {
        return;
      }
      if (!_foreground.isClosed) {
        _foreground.add(event);
      }
    } on Object catch (error) {
      _debugLog('foreground build failed (${error.runtimeType})');
    }
  }

  Future<ForegroundPushEvent?> _buildForegroundEvent(
    PushMessage message,
  ) async {
    final data = message.data;
    final type = data['type'];
    if (type == null || !_bannerTypes.contains(type)) {
      return null;
    }
    final groupId = _nonEmpty(data['group_id']);
    if (groupId == null) {
      return null;
    }
    final actorId = _nonEmpty(data['actor_id']);
    final expenseId = _nonEmpty(data['expense_id']);
    final settlementId = _nonEmpty(data['settlement_id']);

    String? groupName;
    String? actorName;
    String? expenseDescription;
    try {
      groupName = _nonEmpty((await _db.groupsDao.getGroup(groupId))?.name);
    } on Object {
      groupName = null;
    }
    if (actorId != null) {
      try {
        actorName = _nonEmpty(
          (await _db.profilesDao.getProfile(actorId))?.displayName,
        );
      } on Object {
        actorName = null;
      }
    }
    if (expenseId != null) {
      try {
        expenseDescription = _nonEmpty(
          (await _db.expensesDao.getExpense(expenseId))?.description,
        );
      } on Object {
        expenseDescription = null;
      }
    }

    final serverTitle = message.title?.trim() ?? '';
    final serverBody = message.body?.trim() ?? '';
    final String title;
    if (actorName != null && groupName != null) {
      title = '$actorName · $groupName';
    } else if (serverTitle.isNotEmpty) {
      title = serverTitle;
    } else if (groupName != null) {
      title = groupName;
    } else if (actorName != null) {
      title = actorName;
    } else {
      title = _l10n.appTitle;
    }
    final body = serverBody.isNotEmpty
        ? serverBody
        : _fallbackBody(type, expenseDescription);
    return ForegroundPushEvent(
      type: type,
      groupId: groupId,
      actorId: actorId,
      title: title,
      body: body,
      expenseId: expenseId,
      settlementId: settlementId,
      receivedAt: _clock.now().toUtc(),
    );
  }

  String _fallbackBody(String type, String? expenseDescription) {
    final description = expenseDescription ?? _l10n.pushBannerFallbackExpense;
    return switch (type) {
      'expense_added' => _l10n.pushBannerExpenseAdded(description),
      'expense_updated' => _l10n.pushBannerExpenseUpdated(description),
      'expense_deleted' => _l10n.pushBannerExpenseDeleted(description),
      'settlement_recorded' => _l10n.pushBannerSettlementRecorded,
      'comment_added' => _l10n.pushBannerCommentAdded(description),
      'member_joined' => _l10n.pushBannerMemberJoined,
      _ => _l10n.pushBannerFallbackExpense,
    };
  }

  void _onTappedMessage(PushMessage message) {
    unawaited(_enqueueTap(message));
  }

  Future<void> _enqueueTap(PushMessage message) {
    if (_disposed || !_isSignedIn()) {
      return Future<void>.syncValue(null);
    }
    final generation = _sessionGeneration;
    late final Future<void> future;
    future = _tapChain.then((_) => _processTap(message, generation)).catchError(
      (Object error, StackTrace stackTrace) {
        _debugLog('tap handling failed (${error.runtimeType})');
      },
    );
    _tapChain = future;
    return future;
  }

  bool _isCurrentSession(int generation) {
    return !_disposed && generation == _sessionGeneration && _isSignedIn();
  }

  Future<void> _processTap(PushMessage message, int generation) async {
    if (!_isCurrentSession(generation)) {
      return;
    }
    final ready = await _awaitReady();
    if (!ready || !_isCurrentSession(generation)) {
      return;
    }
    try {
      await _syncNow();
    } on Object catch (error) {
      _debugLog('pre-tap sync failed (${error.runtimeType})');
    }
    if (!_isCurrentSession(generation)) {
      return;
    }
    final resolved = await _resolveTapTarget(message);
    if (!_isCurrentSession(generation)) {
      return;
    }
    final notice = resolved.notice;
    if (notice != null) {
      _enqueueNotice(notice);
    }
    _navigate(resolved.location);
  }

  void _cancelPendingTaps() {
    final waiters = List<Completer<bool>>.of(_readyWaiters);
    _readyWaiters.clear();
    for (final waiter in waiters) {
      if (!waiter.isCompleted) {
        waiter.complete(false);
      }
    }
    _tapChain = Future<void>.value();
  }

  Future<bool> _awaitReady() {
    if (_disposed) {
      return Future<bool>.syncValue(false);
    }
    if (_isReady()) {
      return Future<bool>.syncValue(true);
    }
    final completer = Completer<bool>();
    _readyWaiters.add(completer);
    if (_disposed) {
      _readyWaiters.remove(completer);
      return Future<bool>.syncValue(false);
    }
    if (_isReady()) {
      _readyWaiters.remove(completer);
      return Future<bool>.syncValue(true);
    }
    return completer.future;
  }

  Future<({String location, NoticeEvent? notice})> _resolveTapTarget(
    PushMessage message,
  ) async {
    final data = message.data;
    final type = data['type'];
    final groupId = _nonEmpty(data['group_id']);
    if (type == null || !_bannerTypes.contains(type) || groupId == null) {
      return _fallbackTarget();
    }
    final expenseId = _nonEmpty(data['expense_id']);
    if (_expenseTargetTypes.contains(type) && expenseId == null) {
      return _fallbackTarget();
    }
    final link = deepLinkForNotification(data);
    if (link.isEmpty || link == TeiloRoutes.groups) {
      return _fallbackTarget();
    }
    final Group? group;
    try {
      group = await _db.groupsDao.getGroup(groupId);
    } on Object {
      return _fallbackTarget();
    }
    if (group == null) {
      return _fallbackTarget();
    }
    final userId = _currentUserId();
    if (userId == null || userId.isEmpty) {
      return _fallbackTarget();
    }
    GroupMember? member;
    try {
      member = await _db.groupMembersDao.getMember(groupId, userId);
    } on Object {
      member = null;
    }
    if (member == null || member.leftAt != null) {
      return (
        location: TeiloRoutes.accountLeftGroup(groupId),
        notice: NoticeEvent.leftGroup(groupId: groupId),
      );
    }
    final requiresExpense =
        _expenseTargetTypes.contains(type) ||
        (type == 'comment_added' && expenseId != null);
    if (requiresExpense && expenseId != null) {
      Expense? expense;
      try {
        expense = await _db.expensesDao.getExpense(expenseId);
      } on Object {
        expense = null;
      }
      if (expense == null || expense.groupId != groupId) {
        return _fallbackTarget();
      }
    }
    return (location: link, notice: null);
  }

  ({String location, NoticeEvent? notice}) _fallbackTarget() {
    return (
      location: TeiloRoutes.groups,
      notice: const NoticeEvent.notificationTargetUnavailable(),
    );
  }

  String? _nonEmpty(String? value) {
    final trimmed = value?.trim() ?? '';
    return trimmed.isEmpty ? null : trimmed;
  }

  /// Stops streams, completes waiting taps as cancelled and releases resources.
  Future<void> dispose() async {
    if (_disposed) {
      return;
    }
    _disposed = true;
    _sessionGeneration++;
    _activeUserId = null;
    _cancelPendingTaps();
    final foreground = _foregroundSubscription;
    _foregroundSubscription = null;
    final tapped = _tappedSubscription;
    _tappedSubscription = null;
    await Future.wait(<Future<void>>[
      if (foreground != null) foreground.cancel(),
      if (tapped != null) tapped.cancel(),
      _deviceRegistration.dispose(),
    ]);
    if (!_foreground.isClosed) {
      await _foreground.close();
    }
  }

  void _debugLog(String message) {
    if (!kDebugMode) {
      return;
    }
    final sink = _logSink ?? debugPrint;
    sink('push-router: $message');
  }
}

/// Provides the single notification router for the app container.
final Provider<NotificationRouter> notificationRouterProvider =
    Provider.autoDispose<NotificationRouter>((ref) {
      final router = NotificationRouter(
        pushService: ref.watch(pushServiceProvider),
        db: ref.watch(appDatabaseProvider),
        deviceRegistration: ref.watch(deviceRegistrationProvider),
        kick: () => ref.read(syncControllerProvider.notifier).kick(),
        syncNow: () => ref.read(syncControllerProvider.notifier).syncNow(),
        navigate: (location) {
          ref.read(teiloRouterProvider).go(location);
        },
        enqueueNotice: (event) {
          ref.read(noticeControllerProvider.notifier).enqueue(event);
        },
        isSignedIn: () => ref.read(authControllerProvider) is AuthSignedIn,
        currentUserId: () {
          final auth = ref.read(authControllerProvider);
          return auth is AuthSignedIn ? auth.userId : null;
        },
        isReady: () {
          final auth = ref.read(authControllerProvider);
          final boot = ref.read(bootControllerProvider);
          return auth is AuthSignedIn && boot is BootReadyAuthenticated;
        },
      );
      ref
        ..listen<AuthState>(authControllerProvider, (previous, next) {
          router.handleAuthState(next);
        }, fireImmediately: true)
        ..listen<BootState>(bootControllerProvider, (previous, next) {
          router.notifyAppStateChanged();
        })
        ..listen<SyncState>(syncControllerProvider, (previous, next) {
          if (previous?.status is SyncSyncing && next.status is SyncIdle) {
            router.onSyncCompleted();
          }
        })
        ..onDispose(() {
          unawaited(router.dispose());
        });
      unawaited(router.start());
      return router;
    });
