import 'package:dio/dio.dart';
import 'package:teilo/core/api/idempotency_key.dart';

/// Ensures every mutating request carries an `Idempotency-Key` header.
class IdempotencyInterceptor extends Interceptor {
  /// Creates an idempotency interceptor.
  const new();

  static const Set<String> _mutatingMethods = <String>{
    'POST',
    'PUT',
    'PATCH',
    'DELETE',
  };

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (_mutatingMethods.contains(options.method.toUpperCase()) &&
        !_hasIdempotencyKey(options.headers)) {
      options.headers['Idempotency-Key'] = generateIdempotencyKey();
    }
    handler.next(options);
  }

  bool _hasIdempotencyKey(Map<String, dynamic> headers) {
    for (final key in headers.keys) {
      if (key.toLowerCase() == 'idempotency-key') {
        return true;
      }
    }
    return false;
  }
}
