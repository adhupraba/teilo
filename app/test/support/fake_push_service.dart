import 'dart:async';

import 'package:teilo/core/push/push_service.dart';

/// Scriptable [PushService] test double with no platform channels.
class FakePushService implements PushService {
  /// Creates a fake push service.
  new({
    this.initializeResult = true,
    this.enabled = true,
    this.permissionStatusResult = PushPermissionStatus.notDetermined,
    this.requestPermissionResult = PushPermissionStatus.granted,
    this.token,
    this.initialMessage,
    this.initializeError,
    this.logSink,
  });

  /// Result returned by [initialize].
  bool initializeResult;

  /// Whether token and stream APIs are enabled after initialization.
  bool enabled;

  /// Result returned by [permissionStatus].
  PushPermissionStatus permissionStatusResult;

  /// Result returned by [requestPermission].
  PushPermissionStatus requestPermissionResult;

  /// Current push token, or `null` when unavailable.
  String? token;

  /// Message returned once by [tappedMessages] as the initial notification tap.
  PushMessage? initialMessage;

  /// Optional error thrown by [initialize].
  Object? initializeError;

  /// Optional debug log sink used by tests asserting safe logging.
  void Function(String message)? logSink;

  /// Number of [initialize] calls.
  int initializeCalls = 0;

  /// Number of [permissionStatus] calls.
  int permissionStatusCalls = 0;

  /// Number of [requestPermission] calls.
  int requestPermissionCalls = 0;

  /// Number of [getToken] calls.
  int getTokenCalls = 0;

  /// Whether [initialize] succeeded at least once.
  bool initialized = false;

  final StreamController<PushMessage> _foreground =
      StreamController<PushMessage>.broadcast();
  final StreamController<PushMessage> _tapped =
      StreamController<PushMessage>.broadcast();
  final StreamController<String> _tokenRefresh =
      StreamController<String>.broadcast();

  /// Whether [dispose] has been called.
  bool disposed = false;

  /// Whether a foreground stream listener is currently attached.
  bool get hasForegroundListener => _foreground.hasListener;

  /// Whether a tap stream listener is currently attached.
  bool get hasTappedListener => _tapped.hasListener;

  /// Whether a token-refresh stream listener is currently attached.
  bool get hasTokenRefreshListener => _tokenRefresh.hasListener;

  @override
  Future<bool> initialize() async {
    initializeCalls++;
    final error = initializeError;
    if (error != null) {
      initialized = false;
      return false;
    }
    initialized = initializeResult;
    return initializeResult;
  }

  @override
  Future<PushPermissionStatus> permissionStatus() async {
    permissionStatusCalls++;
    return permissionStatusResult;
  }

  @override
  Future<PushPermissionStatus> requestPermission() async {
    requestPermissionCalls++;
    return requestPermissionResult;
  }

  @override
  Future<String?> getToken() async {
    getTokenCalls++;
    return token;
  }

  @override
  Stream<String> onTokenRefresh() => _tokenRefresh.stream;

  @override
  Stream<PushMessage> foregroundMessages() => _foreground.stream;

  @override
  Stream<PushMessage> tappedMessages() {
    final initial = initialMessage;
    initialMessage = null;
    late StreamController<PushMessage> controller;
    // Cancelled in onCancel after the live stream is subscribed.
    // ignore: cancel_subscriptions
    StreamSubscription<PushMessage>? live;
    controller = StreamController<PushMessage>(
      onListen: () {
        live = _tapped.stream.listen(
          controller.add,
          onError: controller.addError,
          onDone: () {
            if (!controller.isClosed) {
              unawaited(controller.close());
            }
          },
        );
        if (initial != null) {
          controller.add(initial);
        }
      },
      onCancel: () async {
        final subscription = live;
        live = null;
        if (subscription != null) {
          await subscription.cancel();
        }
      },
    );
    return controller.stream;
  }

  /// Emits a foreground message to subscribers.
  void emitForeground(PushMessage message) {
    if (!_foreground.isClosed) {
      _foreground.add(message);
    }
  }

  /// Emits a notification tap to subscribers.
  void emitTap(PushMessage message) {
    if (!_tapped.isClosed) {
      _tapped.add(message);
    }
  }

  /// Emits a refreshed push token to subscribers.
  void emitTokenRefresh(String nextToken) {
    token = nextToken;
    if (!_tokenRefresh.isClosed) {
      _tokenRefresh.add(nextToken);
    }
  }

  /// Closes all streams.
  Future<void> dispose() async {
    if (disposed) {
      return;
    }
    disposed = true;
    await _foreground.close();
    await _tapped.close();
    await _tokenRefresh.close();
  }
}
