import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:teilo/core/time/operational_timings.dart';

/// Current OS notification permission state for push alerts.
enum PushPermissionStatus {
  /// Notifications are allowed.
  granted,

  /// Notifications were denied in system settings or by the user.
  denied,

  /// The user has not yet decided.
  notDetermined,

  /// The permission state could not be determined or push is disabled.
  unknown,
}

/// One incoming FCM message reduced to safe, immutable fields.
@immutable
class PushMessage {
  /// Creates a push message.
  const new({required this.data, this.title, this.body, this.messageId});

  /// String-keyed data payload (`type`, `group_id`, optional target ids).
  final Map<String, String> data;

  /// Visible notification title supplied by the server, when present.
  final String? title;

  /// Visible notification body supplied by the server, when present.
  final String? body;

  /// Optional FCM message id.
  final String? messageId;

  /// Notification type key from the data payload, when present.
  String? get type => data['type'];

  @override
  String toString() => 'PushMessage(<redacted>)';
}

/// Converts a platform [RemoteMessage] into a safe [PushMessage].
PushMessage pushMessageFromRemote(RemoteMessage message) {
  final data = <String, String>{};
  message.data.forEach((key, value) {
    if (value == null) {
      return;
    }
    data[key] = value is String ? value : value.toString();
  });
  return PushMessage(
    data: Map<String, String>.unmodifiable(data),
    title: message.notification?.title,
    body: message.notification?.body,
    messageId: message.messageId,
  );
}

/// Guards `Firebase.initializeApp()` behind a bounded timeout.
///
/// A self-hosted build without Firebase configuration stays disabled and the
/// app continues to sync through other triggers.
Future<bool> _initializeFirebaseWithGuard() async {
  if (Firebase.apps.isEmpty) {
    await Firebase.initializeApp().timeout(
      OperationalTimings.pushInitializationTimeout,
    );
  }
  return true;
}

/// Platform seam wrapping Firebase Messaging and background handler setup.
abstract interface class PushPlatform {
  /// Initializes the native Firebase app; throws when config is unavailable.
  Future<bool> initialize();

  /// Reads the current OS notification permission state.
  Future<PushPermissionStatus> permissionStatus();

  /// Requests OS notification permission interactively.
  Future<PushPermissionStatus> requestPermission();

  /// Returns the current FCM registration token, when available.
  Future<String?> getToken();

  /// Emits refreshed FCM registration tokens.
  Stream<String> onTokenRefresh();

  /// Emits messages received while the app is in the foreground.
  Stream<PushMessage> onForegroundMessage();

  /// Emits notification taps that opened the app from background state.
  Stream<PushMessage> onMessageOpenedApp();

  /// Returns the notification tap that launched a terminated app, if any.
  Future<PushMessage?> getInitialMessage();

  /// Applies platform foreground presentation options.
  Future<void> configureForegroundPresentation();
}

/// Production [PushPlatform] backed by `firebase_core` and
/// `firebase_messaging`.
///
/// Initialization is guarded by [FcmPushService]; all platform failures are
/// caught there so a self-hosted build without Firebase configuration can run.
class FirebasePushPlatform implements PushPlatform {
  /// Creates a Firebase-backed push platform.
  new();

  FirebaseMessaging get _messaging => FirebaseMessaging.instance;

  @override
  Future<bool> initialize() => _initializeFirebaseWithGuard();

  @override
  Future<void> configureForegroundPresentation() async {
    // iOS foreground presentation options are explicitly none; the in-app
    // banner is shown instead of a system notification. Android receives
    // foreground messages through the onMessage stream and displays no system
    // notification in the foreground.
    if (defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS) {
      await _messaging.setForegroundNotificationPresentationOptions();
    }
  }

  @override
  Future<PushPermissionStatus> permissionStatus() async {
    return _mapAuthorization(
      (await _messaging.getNotificationSettings()).authorizationStatus,
    );
  }

  @override
  Future<PushPermissionStatus> requestPermission() async {
    final settings = await _messaging.requestPermission();
    await configureForegroundPresentation();
    return _mapAuthorization(settings.authorizationStatus);
  }

  @override
  Future<String?> getToken() {
    // Token-based registration is required for the server device contract.
    // ignore: deprecated_member_use
    return _messaging.getToken();
  }

  @override
  Stream<String> onTokenRefresh() {
    // Token refresh events keep the registered push token current.
    // ignore: deprecated_member_use
    return _messaging.onTokenRefresh;
  }

  @override
  Stream<PushMessage> onForegroundMessage() {
    return FirebaseMessaging.onMessage.map(pushMessageFromRemote);
  }

  @override
  Stream<PushMessage> onMessageOpenedApp() {
    return FirebaseMessaging.onMessageOpenedApp.map(pushMessageFromRemote);
  }

  @override
  Future<PushMessage?> getInitialMessage() async {
    final message = await _messaging.getInitialMessage();
    return message == null ? null : pushMessageFromRemote(message);
  }
}

PushPermissionStatus _mapAuthorization(AuthorizationStatus status) {
  return switch (status) {
    AuthorizationStatus.authorized ||
    AuthorizationStatus.provisional => PushPermissionStatus.granted,
    AuthorizationStatus.denied ||
    AuthorizationStatus.deniedPermanently => PushPermissionStatus.denied,
    AuthorizationStatus.notDetermined => PushPermissionStatus.notDetermined,
  };
}

/// Push notification service consumed by permission, registration and routing
/// code. Inject a fake implementation in tests.
abstract interface class PushService {
  /// Initializes push support; returns `false` when unavailable or disabled.
  Future<bool> initialize();

  /// Reads the OS notification permission state.
  Future<PushPermissionStatus> permissionStatus();

  /// Requests OS notification permission; called only at a deliberate moment.
  Future<PushPermissionStatus> requestPermission();

  /// Returns the current FCM token, or `null` when push is disabled.
  Future<String?> getToken();

  /// Emits refreshed FCM tokens.
  Stream<String> onTokenRefresh();

  /// Emits foreground push messages.
  Stream<PushMessage> foregroundMessages();

  /// Emits background/terminated notification taps, including the initial tap.
  Stream<PushMessage> tappedMessages();
}

/// Guarded Firebase Cloud Messaging implementation of [PushService].
class FcmPushService implements PushService {
  /// Creates an FCM push service over [platform].
  new({PushPlatform? platform, this._logSink})
    : _platform = platform ?? FirebasePushPlatform();

  final PushPlatform _platform;
  final void Function(String message)? _logSink;

  bool _initialized = false;
  bool _enabled = false;
  Future<bool>? _initializationInFlight;

  @override
  Future<bool> initialize() {
    if (_initialized) {
      return Future<bool>.syncValue(_enabled);
    }
    final existing = _initializationInFlight;
    if (existing != null) {
      return existing;
    }
    late final Future<bool> future;
    future = _performInitialize().whenComplete(() {
      if (identical(_initializationInFlight, future)) {
        _initializationInFlight = null;
      }
    });
    _initializationInFlight = future;
    return future;
  }

  Future<bool> _performInitialize() async {
    var enabled = false;
    try {
      enabled = await _platform.initialize();
    } on Object catch (error) {
      _debugLog('unavailable (${error.runtimeType})');
      enabled = false;
    }
    if (enabled) {
      try {
        await _platform.configureForegroundPresentation();
      } on Object catch (error) {
        _debugLog('foreground options failed (${error.runtimeType})');
      }
    }
    _initialized = true;
    _enabled = enabled;
    return enabled;
  }

  @override
  Future<PushPermissionStatus> permissionStatus() async {
    if (!await initialize()) {
      return PushPermissionStatus.unknown;
    }
    try {
      return await _platform.permissionStatus();
    } on Object catch (error) {
      _debugLog('permission status failed (${error.runtimeType})');
      return PushPermissionStatus.unknown;
    }
  }

  @override
  Future<PushPermissionStatus> requestPermission() async {
    if (!await initialize()) {
      return PushPermissionStatus.unknown;
    }
    try {
      return await _platform.requestPermission();
    } on Object catch (error) {
      _debugLog('permission request failed (${error.runtimeType})');
      return PushPermissionStatus.unknown;
    }
  }

  @override
  Future<String?> getToken() async {
    if (!await initialize()) {
      return null;
    }
    try {
      return await _platform.getToken().timeout(
        OperationalTimings.pushTokenTimeout,
      );
    } on Object catch (error) {
      _debugLog('token unavailable (${error.runtimeType})');
      return null;
    }
  }

  @override
  Stream<String> onTokenRefresh() async* {
    if (!await initialize()) {
      return;
    }
    yield* _platform.onTokenRefresh().transform(
      StreamTransformer<String, String>.fromHandlers(
        handleData: (token, sink) => sink.add(token),
        handleError: (error, stackTrace, sink) {
          _debugLog('token refresh failed (${error.runtimeType})');
        },
      ),
    );
  }

  @override
  Stream<PushMessage> foregroundMessages() async* {
    if (!await initialize()) {
      return;
    }
    yield* _platform.onForegroundMessage().transform(
      StreamTransformer<PushMessage, PushMessage>.fromHandlers(
        handleData: (message, sink) => sink.add(message),
        handleError: (error, stackTrace, sink) {
          _debugLog('foreground stream failed (${error.runtimeType})');
        },
      ),
    );
  }

  @override
  Stream<PushMessage> tappedMessages() {
    late StreamController<PushMessage> controller;
    // Cancelled in onCancel after the live stream is subscribed.
    // ignore: cancel_subscriptions
    StreamSubscription<PushMessage>? liveSubscription;
    var cancelled = false;
    controller = StreamController<PushMessage>(
      onListen: () async {
        final enabled = await initialize();
        if (cancelled) {
          return;
        }
        if (!enabled) {
          if (!controller.isClosed) {
            unawaited(controller.close());
          }
          return;
        }
        final live = _platform.onMessageOpenedApp().transform(
          StreamTransformer<PushMessage, PushMessage>.fromHandlers(
            handleData: (message, sink) => sink.add(message),
            handleError: (error, stackTrace, sink) {
              _debugLog('tap stream failed (${error.runtimeType})');
            },
          ),
        );
        liveSubscription = live.listen(
          (message) {
            if (!controller.isClosed) {
              controller.add(message);
            }
          },
          onDone: () {
            if (!controller.isClosed) {
              unawaited(controller.close());
            }
          },
        );
        try {
          final initial = await _platform.getInitialMessage().timeout(
            OperationalTimings.pushTokenTimeout,
          );
          if (initial != null && !cancelled && !controller.isClosed) {
            controller.add(initial);
          }
        } on Object catch (error) {
          _debugLog('initial message failed (${error.runtimeType})');
        }
      },
      onCancel: () async {
        cancelled = true;
        final subscription = liveSubscription;
        liveSubscription = null;
        if (subscription != null) {
          await subscription.cancel();
        }
      },
    );
    return controller.stream;
  }

  void _debugLog(String message) {
    if (!kDebugMode) {
      return;
    }
    final sink = _logSink ?? debugPrint;
    sink('push: $message');
  }
}

/// Registers the top-level FCM background message handler when available.
///
/// Safe to call in tests and self-hosted builds without Firebase config.
void registerPushBackgroundHandler() {
  try {
    FirebaseMessaging.onBackgroundMessage(
      teiloFirebaseBackgroundMessageHandler,
    );
  } on Object {
    // Background push is optional when Firebase is unavailable.
  }
}

/// Top-level FCM background handler. It never logs payload contents.
@pragma('vm:entry-point')
Future<void> teiloFirebaseBackgroundMessageHandler(
  RemoteMessage message,
) async {
  try {
    await _initializeFirebaseWithGuard();
  } on Object {
    // The OS still displays the notification from the FCM notification payload.
  }
}

/// Provides the production push service.
final Provider<PushService> pushServiceProvider = Provider<PushService>((ref) {
  return FcmPushService();
});
