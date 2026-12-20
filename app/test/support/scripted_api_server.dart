import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../core/config/test_config_fixtures.dart';

/// A recorded HTTP request observed by [ScriptedApiServer].
///
/// Header names are stored lower-case and looked up case-insensitively via
/// [header]. Request bodies are captured as UTF-8 text and JSON-decoded when
/// valid.
class ScriptedRequest {
  /// Creates a recorded request.
  const new({
    required this.method,
    required this.path,
    required this.query,
    required this.headers,
    required this.bodyText,
    required this.decodedBody,
  });

  /// Upper-case HTTP method, e.g. `GET`, `PATCH`.
  final String method;

  /// Decoded request path, e.g. `/v1/groups`.
  final String path;

  /// Query string parameters with their string values.
  final Map<String, String> query;

  /// Request headers keyed by lower-case name.
  final Map<String, String> headers;

  /// Raw UTF-8 request body, or an empty string when there was no body.
  final String bodyText;

  /// JSON-decoded body when valid, otherwise the raw [bodyText], or `null`.
  final Object? decodedBody;

  /// Returns the header named [name] case-insensitively, or `null`.
  String? header(String name) => headers[name.toLowerCase()];

  /// Value of the `Idempotency-Key` header, when present.
  String? get idempotencyKey => header('idempotency-key');

  /// Value of the `Authorization` header, when present.
  String? get authorization => header('authorization');

  /// Value of the `Content-Type` header, when present.
  String? get contentType => header('content-type');
}

/// A scripted HTTP response returned by a handler or queued response.
class ScriptedHttpResponse {
  /// Creates a response with an optional JSON [body] or raw [rawBody].
  const new({
    this.statusCode = 200,
    this.body,
    this.rawBody,
    this.headers = const <String, String>{},
    this.contentType = 'application/json',
  });

  /// Creates a JSON response with [statusCode] and optional [headers].
  factory json(
    Object? body, {
    int statusCode = 200,
    Map<String, String>? headers,
  }) {
    return ScriptedHttpResponse(
      statusCode: statusCode,
      body: body,
      headers: headers ?? const <String, String>{},
    );
  }

  /// Creates an RFC 9457 `application/problem+json` response.
  factory problem(
    Map<String, dynamic> problem, {
    int? statusCode,
    Map<String, String>? headers,
  }) {
    final rawStatus = problem['status'];
    final resolvedStatus = statusCode ?? (rawStatus is int ? rawStatus : 500);
    return ScriptedHttpResponse(
      statusCode: resolvedStatus,
      body: problem,
      headers: headers ?? const <String, String>{},
      contentType: 'application/problem+json',
    );
  }

  /// Creates an empty response, `204 No Content` by default.
  factory empty({int statusCode = 204, Map<String, String>? headers}) {
    return ScriptedHttpResponse(
      statusCode: statusCode,
      headers: headers ?? const <String, String>{},
      contentType: null,
    );
  }

  /// Creates a plain text response.
  factory text(
    String text, {
    int statusCode = 200,
    String contentType = 'text/plain; charset=utf-8',
    Map<String, String>? headers,
  }) {
    return ScriptedHttpResponse(
      statusCode: statusCode,
      rawBody: text,
      headers: headers ?? const <String, String>{},
      contentType: contentType,
    );
  }

  /// HTTP status code to send.
  final int statusCode;

  /// JSON-encodable body, used when [rawBody] is `null`.
  final Object? body;

  /// Raw response body text, taking precedence over [body] when set.
  final String? rawBody;

  /// Extra response headers.
  final Map<String, String> headers;

  /// Response `Content-Type`, or `null` to omit the header.
  final String? contentType;
}

/// Handler invoked for a matching request recorded by [ScriptedApiServer].
typedef ScriptedHandler = FutureOr<ScriptedHttpResponse> Function(
  ScriptedRequest request,
);

/// Real loopback HTTP server for integration and contract tests.
///
/// Binds to `127.0.0.1:0` so each test gets an isolated ephemeral port and
/// exposes [baseUrl] for real Dio clients. It records every request (method,
/// path, query, headers including `Idempotency-Key`, and body), serves default
/// `/healthz`, `/readyz` and `/v1/config` responses, supports queued responses
/// and route handlers for scripted REST endpoints, and streams controllable
/// SSE frames on `GET /v1/sync/watch`.
class ScriptedApiServer {
  new _(this._configJson);

  /// Starts a new server bound to an ephemeral loopback port.
  ///
  /// [configJson] overrides the default synthetic `/v1/config` payload.
  static Future<ScriptedApiServer> start({
    Map<String, dynamic>? configJson,
  }) async {
    final server = ScriptedApiServer._(
      Map<String, dynamic>.unmodifiable(configJson ?? validConfigJson()),
    );
    await server._bind();
    return server;
  }

  final Map<String, dynamic> _configJson;
  final Map<String, ScriptedHandler> _routes = <String, ScriptedHandler>{};
  final Map<String, List<ScriptedHttpResponse>> _queuedResponses =
      <String, List<ScriptedHttpResponse>>{};
  final List<_SseClient> _sseClients = <_SseClient>[];
  final StreamController<void> _sseClientChanges =
      StreamController<void>.broadcast();
  HttpServer? _server;
  // Cancelled in close() after the server socket closes.
  // ignore: cancel_subscriptions
  StreamSubscription<HttpRequest>? _subscription;
  late final String _baseUrl;
  late final int _port;
  var _sseUnavailable = false;
  var _sseUnavailableStatusCode = 503;
  var _closed = false;

  /// Recorded requests in arrival order, including SSE watch requests.
  final List<ScriptedRequest> recordedRequests = <ScriptedRequest>[];

  /// Unexpected handler failures converted into generic 500 responses.
  final List<Object> handlerErrors = <Object>[];

  /// Loopback base URL including the ephemeral port, e.g.
  /// `http://127.0.0.1:43210`.
  String get baseUrl => _baseUrl;

  /// Ephemeral port the server is bound to.
  int get port => _port;

  /// Whether [close] has been called.
  bool get isClosed => _closed;

  /// Number of active SSE connections on `/v1/sync/watch`.
  int get activeSseClientCount => _sseClients.length;

  /// Whether at least one SSE client is currently connected.
  bool get hasActiveSseClient => _sseClients.isNotEmpty;

  /// Registers a handler for exact [method] and [path].
  ///
  /// Explicit route handlers take precedence over queued responses and default
  /// routes. Registering the same method and path replaces the handler.
  void onRequest(String method, String path, ScriptedHandler handler) {
    _ensureOpen();
    _routes[_key(method, path)] = handler;
  }

  /// Queues one [response] for the next [method] and [path] match.
  void enqueueResponse(
    String method,
    String path,
    ScriptedHttpResponse response,
  ) {
    _ensureOpen();
    _queuedResponses
        .putIfAbsent(_key(method, path), () => <ScriptedHttpResponse>[])
        .add(response);
  }

  /// Queues a JSON response for [method] and [path].
  void enqueueJson(
    String method,
    String path,
    Object? body, {
    int statusCode = 200,
    Map<String, String>? headers,
  }) {
    enqueueResponse(
      method,
      path,
      ScriptedHttpResponse.json(body, statusCode: statusCode, headers: headers),
    );
  }

  /// Queues an RFC 9457 problem response for [method] and [path].
  void enqueueProblem(
    String method,
    String path,
    Map<String, dynamic> problem, {
    int? statusCode,
    Map<String, String>? headers,
  }) {
    enqueueResponse(
      method,
      path,
      ScriptedHttpResponse.problem(
        problem,
        statusCode: statusCode,
        headers: headers,
      ),
    );
  }

  /// Controls whether `/v1/sync/watch` accepts SSE connections.
  ///
  /// When [unavailable] is `true`, watch requests receive a problem response
  /// with [statusCode] so tests can exercise disconnect and fallback paths.
  void setSseUnavailable(bool unavailable, {int statusCode = 503}) {
    _sseUnavailable = unavailable;
    _sseUnavailableStatusCode = statusCode;
  }

  /// Waits until at least [count] SSE clients are connected.
  ///
  /// Throws [TimeoutException] when [timeout] elapses first.
  Future<void> waitForSseClients({
    int count = 1,
    Duration timeout = const Duration(seconds: 5),
  }) async {
    if (count < 1) {
      throw ArgumentError.value(count, 'count', 'must be positive');
    }
    if (_sseClients.length >= count) {
      return;
    }
    final completer = Completer<void>();
    final subscription = _sseClientChanges.stream.listen((_) {
      if (_sseClients.length >= count && !completer.isCompleted) {
        completer.complete();
      }
    });
    try {
      await completer.future.timeout(timeout);
    } finally {
      await subscription.cancel();
    }
  }

  /// Emits a scripted `connected` SSE frame to every active client.
  Future<void> emitSseConnected() {
    return _broadcastSse('event: connected\ndata: {"connected":true}\n\n');
  }

  /// Emits a scripted heartbeat comment frame to every active client.
  Future<void> emitSseHeartbeat() {
    return _broadcastSse(': heartbeat\n\n');
  }

  /// Emits a scripted cursor wake-up frame for [seq] to every active client.
  Future<void> emitSseCursor(int seq) {
    final data = jsonEncode(<String, dynamic>{'seq': seq});
    return _broadcastSse('event: cursor\ndata: $data\n\n');
  }

  /// Emits a raw SSE [frame] string to every active client.
  Future<void> emitSseRaw(String frame) => _broadcastSse(frame);

  /// Ends every active SSE response so clients observe a disconnect.
  Future<void> disconnectSseClients() async {
    final clients = List<_SseClient>.of(_sseClients);
    _sseClients.clear();
    _notifySseClientsChanged();
    for (final client in clients) {
      await client.close();
    }
  }

  /// Stops accepting connections, closes SSE clients and releases the port.
  ///
  /// Idempotent; force-closes lingering sockets so no resources leak.
  Future<void> close() async {
    if (_closed) {
      return;
    }
    _closed = true;
    final clients = List<_SseClient>.of(_sseClients);
    _sseClients.clear();
    for (final client in clients) {
      await client.close();
    }
    if (!_sseClientChanges.isClosed) {
      await _sseClientChanges.close();
    }
    final server = _server;
    _server = null;
    if (server != null) {
      try {
        await server.close(force: true);
      } on Object {
        // Force close may report already-closed sockets.
      }
    }
    final subscription = _subscription;
    _subscription = null;
    if (subscription != null) {
      await subscription.cancel();
    }
  }

  Future<void> _bind() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.autoCompress = false;
    _server = server;
    _port = server.port;
    _baseUrl = 'http://${server.address.address}:${server.port}';
    _subscription = server.listen(
      (request) {
        unawaited(_handleRequest(request));
      },
      onError: (Object error, StackTrace stackTrace) {
        handlerErrors.add(error);
      },
    );
  }

  String _key(String method, String path) {
    return '${method.toUpperCase()} $path';
  }

  void _ensureOpen() {
    if (_closed) {
      throw StateError('ScriptedApiServer is closed.');
    }
  }

  Future<void> _handleRequest(HttpRequest request) async {
    final method = request.method.toUpperCase();
    final path = request.uri.path;
    final headers = <String, String>{};
    request.headers.forEach((name, values) {
      headers[name.toLowerCase()] = values.join(',');
    });
    final query = <String, String>{};
    request.uri.queryParameters.forEach((key, value) {
      query[key] = value;
    });
    var bodyText = '';
    Object? decodedBody;
    try {
      final builder = BytesBuilder(copy: false);
      await request.forEach(builder.add);
      final bodyBytes = builder.takeBytes();
      bodyText = bodyBytes.isEmpty
          ? ''
          : utf8.decode(bodyBytes, allowMalformed: true);
      if (bodyText.isNotEmpty) {
        try {
          decodedBody = jsonDecode(bodyText);
        } on FormatException {
          decodedBody = bodyText;
        }
      }
    } on Object {
      try {
        await request.response.close();
      } on Object {
        // The client disconnected before sending its body.
      }
      return;
    }
    final recorded = ScriptedRequest(
      method: method,
      path: path,
      query: query,
      headers: headers,
      bodyText: bodyText,
      decodedBody: decodedBody,
    );
    recordedRequests.add(recorded);

    try {
      final handler = _routes[_key(method, path)];
      if (handler != null) {
        final response = await handler(recorded);
        await _writeResponse(request.response, response);
        return;
      }
      final queued = _queuedResponses[_key(method, path)];
      if (queued != null && queued.isNotEmpty) {
        await _writeResponse(request.response, queued.removeAt(0));
        return;
      }
      if (method == 'GET' && path == '/v1/sync/watch') {
        await _handleSse(request);
        return;
      }
      if (method == 'GET' && path == '/healthz') {
        await _writeResponse(
          request.response,
          ScriptedHttpResponse.json(<String, dynamic>{'status': 'ok'}),
        );
        return;
      }
      if (method == 'GET' && path == '/readyz') {
        await _writeResponse(
          request.response,
          ScriptedHttpResponse.json(<String, dynamic>{'status': 'ready'}),
        );
        return;
      }
      if (method == 'GET' && path == '/v1/config') {
        await _writeResponse(
          request.response,
          ScriptedHttpResponse.json(_configJson),
        );
        return;
      }
      await _writeResponse(
        request.response,
        ScriptedHttpResponse.problem(<String, dynamic>{
          'type': 'about:blank',
          'title': 'Not found',
          'status': 404,
          'code': 'not_found',
        }),
      );
    } on Object catch (error) {
      handlerErrors.add(error);
      if (!_closed) {
        try {
          await _writeResponse(
            request.response,
            ScriptedHttpResponse.problem(<String, dynamic>{
              'type': 'about:blank',
              'title': 'Internal error',
              'status': 500,
              'code': 'handler_error',
            }, statusCode: 500),
          );
        } on Object {
          // The client may have disconnected before the error response.
        }
      }
    }
  }

  Future<void> _handleSse(HttpRequest request) async {
    final response = request.response;
    if (_sseUnavailable) {
      await _writeResponse(
        response,
        ScriptedHttpResponse.problem(<String, dynamic>{
          'type': 'about:blank',
          'title': 'Sync stream unavailable',
          'status': _sseUnavailableStatusCode,
          'code': 'unavailable',
        }, statusCode: _sseUnavailableStatusCode),
      );
      return;
    }
    response
      ..statusCode = 200
      ..headers.set(HttpHeaders.contentTypeHeader, 'text/event-stream')
      ..headers.set(HttpHeaders.cacheControlHeader, 'no-cache')
      ..headers.set('X-Accel-Buffering', 'no')
      ..bufferOutput = false
      // Flush headers with an SSE comment; event frames follow from test calls.
      ..write(': open\n\n');
    await response.flush().timeout(const Duration(seconds: 2));
    final client = _SseClient(response);
    _sseClients.add(client);
    _notifySseClientsChanged();
    try {
      await client.done;
    } finally {
      _removeSseClient(client);
    }
  }

  Future<void> _writeResponse(
    HttpResponse response,
    ScriptedHttpResponse spec,
  ) async {
    response.statusCode = spec.statusCode;
    for (final entry in spec.headers.entries) {
      response.headers.set(entry.key, entry.value);
    }
    final contentType = spec.contentType;
    final hasContentType = spec.headers.keys.any(
      (key) => key.toLowerCase() == 'content-type',
    );
    if (contentType != null && !hasContentType) {
      response.headers.set(HttpHeaders.contentTypeHeader, contentType);
    }
    final raw =
        spec.rawBody ?? (spec.body == null ? null : jsonEncode(spec.body));
    if (raw != null && spec.statusCode != 204 && spec.statusCode != 304) {
      final bytes = utf8.encode(raw);
      response.contentLength = bytes.length;
      if (bytes.isNotEmpty) {
        response.add(bytes);
      }
    }
    await response.close();
  }

  Future<void> _broadcastSse(String frame) async {
    final clients = List<_SseClient>.of(_sseClients);
    for (final client in clients) {
      final sent = await client.trySend(frame);
      if (!sent) {
        _removeSseClient(client);
      }
    }
  }

  void _removeSseClient(_SseClient client) {
    if (_sseClients.remove(client)) {
      _notifySseClientsChanged();
    }
  }

  void _notifySseClientsChanged() {
    if (!_sseClientChanges.isClosed) {
      _sseClientChanges.add(null);
    }
  }
}

class _SseClient {
  new(this._response);

  final HttpResponse _response;
  final Completer<void> _done = Completer<void>();
  var _closed = false;

  Future<void> get done => _done.future;

  Future<bool> trySend(String frame) async {
    if (_closed) {
      return false;
    }
    try {
      _response.write(frame);
      await _response.flush().timeout(const Duration(seconds: 1));
      return true;
    } on Object {
      await close();
      return false;
    }
  }

  Future<void> close() async {
    if (_closed) {
      return;
    }
    _closed = true;
    try {
      await _response.close().timeout(const Duration(seconds: 1));
    } on Object {
      // The client may already have disconnected.
    }
    if (!_done.isCompleted) {
      _done.complete();
    }
  }
}
