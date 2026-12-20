import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:teilo/core/api/api.dart';

/// A single HTTP request observed by [TestApiAdapter].
class RecordedRequest {
  /// Creates a recorded request.
  new({
    required this.options,
    required this.bodyText,
    required this.decodedBody,
  });

  /// Raw Dio request options (path, method, query and headers).
  final RequestOptions options;

  /// UTF-8 request body text, or an empty string when there was no body.
  final String bodyText;

  /// JSON-decoded body when the body was valid JSON, otherwise the body text.
  final Object? decodedBody;

  /// Request method, e.g. `GET`, `PATCH`.
  String get method => options.method;

  /// Unresolved request path passed to Dio.
  String get path => options.path;

  /// Query parameters as sent by the caller.
  Map<String, dynamic> get queryParameters => options.queryParameters;

  /// Case-insensitive header lookup.
  String? header(String name) {
    final lower = name.toLowerCase();
    for (final entry in options.headers.entries) {
      if (entry.key.toLowerCase() == lower) {
        return entry.value?.toString();
      }
    }
    return null;
  }

  /// Full resolved URI.
  String get uri => options.uri.toString();
}

/// Queue-in/record-out [HttpClientAdapter] for deterministic client tests.
class TestApiAdapter implements HttpClientAdapter {
  final List<RecordedRequest> requests = <RecordedRequest>[];
  final List<
    Future<ResponseBody> Function(RequestOptions options, RecordedRequest req)
  >
  _handlers = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    var bodyText = '';
    if (requestStream != null) {
      final bytes = BytesBuilder(copy: false);
      await requestStream.forEach(bytes.add);
      bodyText = utf8.decode(bytes.takeBytes());
    }
    Object? decodedBody;
    if (bodyText.isNotEmpty) {
      try {
        decodedBody = jsonDecode(bodyText);
      } on FormatException {
        decodedBody = bodyText;
      }
    }
    final recorded = RecordedRequest(
      options: options,
      bodyText: bodyText,
      decodedBody: decodedBody,
    );
    requests.add(recorded);

    if (_handlers.isEmpty) {
      throw StateError(
        'No scripted response for ${options.method} ${options.path}',
      );
    }
    final handler = _handlers.removeAt(0);
    return await handler(options, recorded);
  }

  /// Queues a JSON response with an optional status and extra headers.
  void enqueueJson(
    Object? body, {
    int statusCode = 200,
    Map<String, String>? headers,
  }) {
    _handlers.add((options, _) async {
      final responseHeaders = <String, List<String>>{
        Headers.contentTypeHeader: ['application/json'],
      };
      headers?.forEach((key, value) {
        responseHeaders[key] = [value];
      });
      return ResponseBody.fromString(
        body == null ? '' : jsonEncode(body),
        statusCode,
        headers: responseHeaders,
      );
    });
  }

  /// Queues an RFC 9457 problem response.
  void enqueueProblem(
    Map<String, dynamic> problem, {
    int? statusCode,
    Map<String, String>? headers,
  }) {
    _handlers.add((options, _) async {
      final responseHeaders = <String, List<String>>{
        Headers.contentTypeHeader: ['application/problem+json'],
      };
      headers?.forEach((key, value) {
        responseHeaders[key] = [value];
      });
      return ResponseBody.fromString(
        jsonEncode(problem),
        statusCode ?? problem['status'] as int,
        headers: responseHeaders,
      );
    });
  }

  /// Queues an empty response such as `204 No Content`.
  void enqueueEmpty({int statusCode = 204, Map<String, String>? headers}) {
    _handlers.add((options, _) async {
      final responseHeaders = <String, List<String>>{};
      headers?.forEach((key, value) {
        responseHeaders[key] = [value];
      });
      return ResponseBody.fromString('', statusCode, headers: responseHeaders);
    });
  }

  /// Queues a raw string response (for non-JSON paths such as `/join/{token}`).
  void enqueueText(
    String text, {
    int statusCode = 200,
    String contentType = 'text/html',
  }) {
    _handlers.add((options, _) async {
      return ResponseBody.fromString(
        text,
        statusCode,
        headers: <String, List<String>>{
          Headers.contentTypeHeader: [contentType],
        },
      );
    });
  }

  /// Queues an SSE stream response backed by [chunks].
  void enqueueStream(
    Stream<List<int>> chunks, {
    int statusCode = 200,
    Map<String, String>? headers,
  }) {
    _handlers.add((options, _) async {
      final responseHeaders = <String, List<String>>{
        Headers.contentTypeHeader: ['text/event-stream'],
      };
      headers?.forEach((key, value) {
        responseHeaders[key] = [value];
      });
      return ResponseBody(
        chunks.map(
          (chunk) => chunk is Uint8List ? chunk : Uint8List.fromList(chunk),
        ),
        statusCode,
        headers: responseHeaders,
      );
    });
  }

  /// Queues a request that fails at the transport layer.
  void enqueueThrow(
    DioExceptionType type, {
    Object? error,
    int? statusCode,
    Map<String, dynamic>? problem,
  }) {
    _handlers.add((options, _) async {
      Response<dynamic>? response;
      if (statusCode != null) {
        response = Response<dynamic>(
          requestOptions: options,
          statusCode: statusCode,
          data: problem,
        );
      }
      throw DioException(
        requestOptions: options,
        type: type,
        error: error,
        response: response,
      );
    });
  }

  @override
  void close({bool force = false}) {}
}

/// Deterministic [TokenProvider] for client tests.
class ScriptedTokenProvider implements TokenProvider {
  /// Creates a token provider with an optional initial [token].
  new({
    this.token,
    this.refreshResult = true,
    this.refreshedToken = 'refreshed-token',
  });

  /// Token returned by [accessToken].
  String? token;

  /// Result returned by [refreshSession].
  bool refreshResult;

  /// Token installed when [refreshSession] succeeds.
  String refreshedToken;

  /// Number of refresh attempts.
  int refreshCalls = 0;

  /// Number of access token reads.
  int accessTokenCalls = 0;

  @override
  Future<String?> accessToken() async {
    accessTokenCalls++;
    return token;
  }

  @override
  Future<bool> refreshSession() async {
    refreshCalls++;
    if (refreshResult) {
      token = refreshedToken;
    }
    return refreshResult;
  }
}
