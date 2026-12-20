import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:teilo/core/time/time.dart';

/// A cursor wake-up event from `GET /v1/sync/watch`.
class CursorEvent {
  /// Creates a cursor event.
  const new({required this.seq});

  /// Highest server change-log sequence the client should pull through.
  final int seq;

  @override
  String toString() => 'CursorEvent(seq: $seq)';
}

/// Reconnecting SSE cursor stream interface consumed by sync.
abstract interface class SseConnection {
  /// Cursor wake-up events parsed from `event: cursor` frames.
  Stream<CursorEvent> get cursorEvents;

  /// Whether the stream is currently connected.
  Stream<bool> get connected;

  /// Starts connecting and reconnect scheduling; safe to call more than once.
  Future<void> start();

  /// Stops connecting, cancels timers and closes streams.
  Future<void> dispose();
}

/// Dio-backed SSE connection with operational reconnect backoff.
///
/// Reconnect delays escalate 1s → 2s → 5s → 15s → 30s and cap at 30s. Heartbeat
/// comment lines are ignored. Reconnect scheduling uses [ClockTimers] so tests
/// can drive it deterministically with fake timers.
class DioSseConnection implements SseConnection {
  /// Creates an SSE connection over an authenticated [_dio] client.
  new({required this._dio, required this.clock, required this._timers});

  /// Clock shared with the connection.
  final TeiloClock clock;

  final Dio _dio;
  final ClockTimers _timers;
  final StreamController<CursorEvent> _cursorController =
      StreamController<CursorEvent>.broadcast();
  final StreamController<bool> _connectedController =
      StreamController<bool>.broadcast();

  bool _started = false;
  bool _disposed = false;
  bool _connected = false;
  int _backoffIndex = 0;
  int _generation = 0;
  ClockTimer? _reconnectTimer;
  // Cancelled in dispose() before the controllers close.
  // ignore: cancel_subscriptions
  StreamSubscription<String>? _lineSubscription;
  CancelToken? _cancelToken;

  @override
  Stream<CursorEvent> get cursorEvents => _cursorController.stream;

  @override
  Stream<bool> get connected => _connectedController.stream;

  @override
  Future<void> start() async {
    if (_started || _disposed) {
      return;
    }
    _started = true;
    await _connect();
  }

  @override
  Future<void> dispose() async {
    if (_disposed) {
      return;
    }
    _disposed = true;
    _generation++;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    final subscription = _lineSubscription;
    _lineSubscription = null;
    if (subscription != null) {
      await subscription.cancel();
    }
    final token = _cancelToken;
    _cancelToken = null;
    if (token != null && !token.isCancelled) {
      token.cancel('disposed');
    }
    if (_connected) {
      _connected = false;
      if (!_connectedController.isClosed) {
        _connectedController.add(false);
      }
    }
    await _cursorController.close();
    await _connectedController.close();
  }

  Future<void> _connect() async {
    if (_disposed) {
      return;
    }
    final generation = ++_generation;
    final cancelToken = CancelToken();
    _cancelToken = cancelToken;
    try {
      final response = await _dio.get<ResponseBody>(
        '/v1/sync/watch',
        options: Options(
          responseType: ResponseType.stream,
          headers: <String, dynamic>{'Accept': 'text/event-stream'},
          receiveTimeout: OperationalTimings.receiveTimeout,
        ),
        cancelToken: cancelToken,
      );
      if (_disposed || generation != _generation) {
        return;
      }
      final body = response.data;
      if (body == null) {
        _handleDisconnected(generation);
        return;
      }
      _backoffIndex = 0;
      _connected = true;
      _connectedController.add(true);
      var eventName = '';
      final dataLines = <String>[];
      void dispatch() {
        if (eventName == 'cursor' && dataLines.isNotEmpty) {
          try {
            final decoded = jsonDecode(dataLines.join('\n'));
            if (decoded is Map && decoded['seq'] is num) {
              final seq = (decoded['seq'] as num).toInt();
              if (!_disposed &&
                  generation == _generation &&
                  !_cursorController.isClosed) {
                _cursorController.add(CursorEvent(seq: seq));
              }
            }
          } on Object {
            // Ignore malformed cursor payloads without exposing their content.
          }
        }
        eventName = '';
        dataLines.clear();
      }

      void onLine(String line) {
        if (line.isEmpty) {
          dispatch();
          return;
        }
        if (line.startsWith(':')) {
          return;
        }
        if (line.startsWith('event:')) {
          eventName = _fieldValue(line, 6).trim();
          return;
        }
        if (line.startsWith('data:')) {
          dataLines.add(_fieldValue(line, 5));
        }
      }

      final lines = body.stream
          .cast<List<int>>()
          .transform<String>(utf8.decoder)
          .transform(const LineSplitter());
      _lineSubscription = lines.listen(
        onLine,
        onError: (Object _) => _handleDisconnected(generation),
        onDone: () => _handleDisconnected(generation),
        cancelOnError: true,
      );
    } on Object {
      if (_disposed || generation != _generation) {
        return;
      }
      _handleDisconnected(generation);
    }
  }

  String _fieldValue(String line, int prefixLength) {
    var value = line.substring(prefixLength);
    if (value.startsWith(' ')) {
      value = value.substring(1);
    }
    return value;
  }

  void _handleDisconnected(int generation) {
    if (_disposed || generation != _generation) {
      return;
    }
    _generation++;
    _lineSubscription = null;
    _cancelToken = null;
    _connected = false;
    if (!_connectedController.isClosed) {
      _connectedController.add(false);
    }
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (_disposed) {
      return;
    }
    _reconnectTimer?.cancel();
    const backoff = OperationalTimings.sseReconnectBackoff;
    final index = _backoffIndex < backoff.length
        ? _backoffIndex
        : backoff.length - 1;
    final delay = backoff[index];
    if (_backoffIndex < backoff.length - 1) {
      _backoffIndex++;
    }
    _reconnectTimer = _timers.schedule(delay, () {
      _reconnectTimer = null;
      if (!_disposed) {
        unawaited(_connect());
      }
    });
  }
}
