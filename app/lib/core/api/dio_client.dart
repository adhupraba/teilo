import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:teilo/core/api/interceptors/interceptors.dart';
import 'package:teilo/core/api/token_provider.dart';
import 'package:teilo/core/time/time.dart';

/// Configures the shared Dio client for the Teilo API.
///
/// The client uses the configured server `baseUrl`, operational timeouts,
/// token attachment and single refresh-on-401 handling, idempotency headers on
/// mutations, and an opt-in debug-only redacting logger. It never retries
/// failed mutations; outbox retries happen outside Dio.
class DioClient {
  /// Creates a configured Dio client.
  new({
    required String baseUrl,
    required TokenProvider tokenProvider,
    Future<void> Function()? onSignOut,
    HttpClientAdapter? adapter,
    bool debugLogging = kDebugMode,
    void Function(String message)? logSink,
    TeiloClock? clock,
    ClockTimers? timers,
  }) : clock = clock ?? const SystemClock(),
       timers = timers ?? const SystemClockTimers() {
    final dio = Dio(
      BaseOptions(
        baseUrl: _normalizeBaseUrl(baseUrl),
        connectTimeout: OperationalTimings.connectTimeout,
        sendTimeout: OperationalTimings.sendTimeout,
        receiveTimeout: OperationalTimings.receiveTimeout,
        contentType: Headers.jsonContentType,
      ),
    );
    if (adapter != null) {
      dio.httpClientAdapter = adapter;
    }
    dio.interceptors.addAll(<Interceptor>[
      AuthInterceptor(
        tokenProvider: tokenProvider,
        dio: dio,
        onSignOut: onSignOut,
      ),
      const IdempotencyInterceptor(),
      if (debugLogging) RedactingLogInterceptor(log: logSink ?? debugPrint),
    ]);
    this.dio = dio;
  }

  /// Underlying configured Dio instance used by the typed API client.
  late final Dio dio;

  /// Clock shared with SSE and sync code.
  final TeiloClock clock;

  /// Timer scheduler used by SSE reconnect backoff.
  final ClockTimers timers;

  static String _normalizeBaseUrl(String baseUrl) {
    final trimmed = baseUrl.trim();
    if (trimmed.endsWith('/')) {
      return trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }
}
