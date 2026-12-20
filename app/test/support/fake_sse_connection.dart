import 'dart:async';

import 'package:teilo/core/api/sse_connection.dart';

/// Controllable [SseConnection] test double for sync tests.
class FakeSseConnection implements SseConnection {
  /// Creates a fake connection, optionally connecting when [start] is called.
  new({this.connectOnStart = false});

  /// Whether [start] emits a connected event immediately.
  final bool connectOnStart;

  final StreamController<CursorEvent> _cursorController =
      StreamController<CursorEvent>.broadcast();
  final StreamController<bool> _connectedController =
      StreamController<bool>.broadcast();

  bool _disposed = false;
  bool _connected = false;

  /// Whether [start] has been called.
  bool started = false;

  /// Whether [dispose] has been called.
  bool disposed = false;

  /// Number of [start] calls.
  int startCalls = 0;

  /// Number of [dispose] calls.
  int disposeCalls = 0;

  /// Current faked connection state.
  bool get isConnected => _connected;

  @override
  Stream<CursorEvent> get cursorEvents => _cursorController.stream;

  @override
  Stream<bool> get connected => _connectedController.stream;

  @override
  Future<void> start() async {
    if (_disposed) {
      return;
    }
    started = true;
    startCalls++;
    if (connectOnStart) {
      emitConnected(true);
    }
  }

  @override
  Future<void> dispose() async {
    if (_disposed) {
      return;
    }
    _disposed = true;
    disposed = true;
    disposeCalls++;
    _connected = false;
    await _cursorController.close();
    await _connectedController.close();
  }

  /// Emits a cursor event with sequence [seq].
  void emitCursor(int seq) {
    emitCursorEvent(CursorEvent(seq: seq));
  }

  /// Emits a [CursorEvent].
  void emitCursorEvent(CursorEvent event) {
    if (_disposed || _cursorController.isClosed) {
      return;
    }
    _cursorController.add(event);
  }

  /// Emits a connected state change.
  void emitConnected(bool value) {
    _connected = value;
    if (_disposed || _connectedController.isClosed) {
      return;
    }
    _connectedController.add(value);
  }

  /// Marks the connection as disconnected.
  void emitDisconnected() => emitConnected(false);
}
