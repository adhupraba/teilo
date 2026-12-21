import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:teilo/core/sync/triggers.dart';

/// Platform source of incoming application links.
///
/// The production implementation wraps `app_links`; tests inject a fake to
/// avoid platform channels.
abstract interface class AppLinksPlatform {
  /// Returns the link that launched the app, if any.
  Future<Uri?> getInitialLink();

  /// Stream of incoming links while the app is running.
  Stream<Uri> get uriLinkStream;
}

/// Production [AppLinksPlatform] backed by the `app_links` singleton.
class PlatformAppLinks implements AppLinksPlatform {
  /// Creates a platform app-links source.
  new({AppLinks? appLinks}) : _appLinks = appLinks ?? AppLinks();

  final AppLinks _appLinks;

  @override
  Future<Uri?> getInitialLink() => _appLinks.getInitialLink();

  @override
  Stream<Uri> get uriLinkStream => _appLinks.uriLinkStream;
}

/// Application link listener implementing Phase 3's [AppLinkListener].
///
/// Owns the platform `app_links` stream subscription and initial-link read,
/// forwards links to the router (which parses auth callback, password reset,
/// invite and join targets) and releases resources exactly once. Invite/join
/// authentication redirects, token retention and generic error routing are
/// owned by the router and invite flow screens; FCM data taps are routed by
/// Task 14's `NotificationRouter`.
///
/// Link URIs are never logged because invite tokens and auth query parameters
/// are sensitive. Only error runtime types are logged in debug builds.
class AppLinksService implements AppLinkListener {
  /// Creates an app-links service, optionally with an injected [platform] and
  /// debug log sink.
  new({AppLinksPlatform? platform, this._logSink})
    : _platform = platform ?? PlatformAppLinks();

  final AppLinksPlatform _platform;
  final void Function(String message)? _logSink;
  final StreamController<Uri> _links = StreamController<Uri>.broadcast();

  // The subscription is cancelled in _performDispose.
  // ignore: cancel_subscriptions
  StreamSubscription<Uri>? _subscription;
  Future<Uri?>? _initialLink;
  Future<void>? _disposeInFlight;
  bool _started = false;
  bool _disposed = false;

  /// Incoming links after startup; starts the platform subscription lazily.
  @override
  Stream<Uri> get links {
    _ensureStarted();
    return _links.stream;
  }

  /// The link that launched the app, if any; never throws.
  @override
  Future<Uri?> initialLink() {
    _ensureStarted();
    return _initialLink ?? Future<Uri?>.value();
  }

  /// Starts listening and resolves the initial link once.
  ///
  /// Safe to call multiple times; errors are swallowed so missing platform
  /// plugins or malformed links never crash the app.
  Future<void> start() async {
    _ensureStarted();
    await initialLink();
  }

  void _ensureStarted() {
    if (_started || _disposed) {
      return;
    }
    _started = true;
    _initialLink = _readInitialLink();
    try {
      _subscription = _platform.uriLinkStream.listen(
        _links.add,
        onError: (Object error, StackTrace stackTrace) {
          _debugLog('link stream error (${error.runtimeType})');
        },
      );
    } on Object catch (error) {
      _debugLog('link stream unavailable (${error.runtimeType})');
    }
  }

  Future<Uri?> _readInitialLink() async {
    try {
      return await _platform.getInitialLink();
    } on Object catch (error) {
      _debugLog('initial link unavailable (${error.runtimeType})');
      return null;
    }
  }

  /// Cancels the subscription and closes the link stream once.
  @override
  Future<void> dispose() {
    final existing = _disposeInFlight;
    if (existing != null) {
      return existing;
    }
    _disposed = true;
    late final Future<void> future;
    future = _performDispose().whenComplete(() {
      if (identical(_disposeInFlight, future)) {
        _disposeInFlight = null;
      }
    });
    _disposeInFlight = future;
    return future;
  }

  Future<void> _performDispose() async {
    final subscription = _subscription;
    _subscription = null;
    if (subscription != null) {
      try {
        await subscription.cancel();
      } on Object catch (error) {
        _debugLog('link subscription cancel failed (${error.runtimeType})');
      }
    }
    if (!_links.isClosed) {
      await _links.close();
    }
  }

  void _debugLog(String message) {
    if (!kDebugMode) {
      return;
    }
    final sink = _logSink ?? debugPrint;
    sink('app-links: $message');
  }
}
