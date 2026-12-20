import 'package:dio/dio.dart';
import 'package:teilo/core/api/interceptors/route_templates.dart';

/// Debug-only logger that records only method, route template and status.
///
/// Headers, bodies, query strings, tokens, emails and raw paths are never
/// logged. `DioClient` attaches this interceptor only when debug logging is
/// enabled (`kDebugMode` by default).
class RedactingLogInterceptor extends Interceptor {
  /// Creates a redacting log interceptor writing single-line entries.
  const new({required this._log});

  final void Function(String message) _log;

  @override
  void onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) {
    _emit(response.requestOptions, response.statusCode);
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    _emit(err.requestOptions, err.response?.statusCode);
    handler.next(err);
  }

  void _emit(RequestOptions options, int? statusCode) {
    final path = options.path.startsWith('http')
        ? Uri.parse(options.path).path
        : options.path;
    final template = routeTemplateForPath(path);
    _log('HTTP ${options.method.toUpperCase()} $template ${statusCode ?? 0}');
  }
}
