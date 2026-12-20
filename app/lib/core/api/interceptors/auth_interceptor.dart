import 'dart:async';

import 'package:dio/dio.dart';
import 'package:teilo/core/api/failures.dart';
import 'package:teilo/core/api/token_provider.dart';

/// Attaches the bearer token and retries once after a single 401 refresh.
///
/// A second 401, or a failed refresh, invokes the sign-out callback once and
/// surfaces [AuthFailure]. No other status is retried automatically.
class AuthInterceptor extends Interceptor {
  /// Creates an auth interceptor around a token provider and Dio client.
  new({required this._tokenProvider, required this._dio, this._onSignOut});

  final TokenProvider _tokenProvider;
  final Dio _dio;
  final Future<void> Function()? _onSignOut;

  static const String _retriedKey = 'teilo.auth.retried';

  Future<bool>? _refreshInFlight;
  Future<void>? _signOutInFlight;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    unawaited(_attachToken(options, handler));
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    unawaited(_handleError(err, handler));
  }

  Future<void> _attachToken(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    try {
      final token = await _tokenProvider.accessToken();
      if (token != null && token.isNotEmpty) {
        options.headers['Authorization'] = 'Bearer $token';
      }
    } on Object {
      // Proceed without a token; the request will fail with a mapped failure.
    }
    handler.next(options);
  }

  Future<void> _handleError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    try {
      final response = err.response;
      if (response?.statusCode != 401) {
        handler.next(err);
        return;
      }
      final options = err.requestOptions;
      if (options.extra[_retriedKey] == true) {
        await _notifySignOut();
        handler.reject(_authError(options, response));
        return;
      }

      final refreshed = await _refreshOnce();
      if (!refreshed) {
        await _notifySignOut();
        handler.reject(_authError(options, response));
        return;
      }

      final token = await _tokenProvider.accessToken();
      final headers = Map<String, dynamic>.from(options.headers);
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }
      final retryOptions = options.copyWith(
        headers: headers,
        extra: <String, dynamic>{...options.extra, _retriedKey: true},
      );

      try {
        final retryResponse = await _dio.fetch<dynamic>(retryOptions);
        handler.resolve(retryResponse);
      } on DioException catch (retryError) {
        if (retryError.error is ApiFailure) {
          handler.reject(retryError);
          return;
        }
        if (retryError.response?.statusCode == 401) {
          await _notifySignOut();
          handler.reject(_authError(retryOptions, retryError.response));
          return;
        }
        handler.next(retryError);
      } on Object {
        handler.reject(DioException(requestOptions: retryOptions));
      }
    } on Object {
      handler.next(err);
    }
  }

  Future<bool> _refreshOnce() {
    final existing = _refreshInFlight;
    if (existing != null) {
      return existing;
    }
    final future = _performRefresh();
    _refreshInFlight = future;
    return future;
  }

  Future<bool> _performRefresh() async {
    try {
      return await _tokenProvider.refreshSession();
    } on Object {
      return false;
    } finally {
      _refreshInFlight = null;
    }
  }

  Future<void> _notifySignOut() {
    final callback = _onSignOut;
    if (callback == null) {
      return Future<void>.value();
    }
    final existing = _signOutInFlight;
    if (existing != null) {
      return existing;
    }
    late final Future<void> future;
    future = _performSignOut(callback).whenComplete(() {
      if (identical(_signOutInFlight, future)) {
        _signOutInFlight = null;
      }
    });
    _signOutInFlight = future;
    return future;
  }

  Future<void> _performSignOut(Future<void> Function() callback) async {
    try {
      await callback();
    } on Object {
      // Sign-out notification must not mask the auth failure.
    }
  }

  DioException _authError(RequestOptions options, Response<dynamic>? response) {
    return DioException(
      requestOptions: options,
      response: response,
      type: DioExceptionType.badResponse,
      error: const AuthFailure(),
    );
  }
}
