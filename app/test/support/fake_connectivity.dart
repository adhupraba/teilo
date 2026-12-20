import 'dart:async';

import 'package:teilo/core/sync/connectivity_gateway.dart';

/// Controllable [ConnectivityGateway] test double for sync tests.
class FakeConnectivity implements ConnectivityGateway {
  /// Creates a fake connectivity source starting in [initialOnline] state.
  new({bool initialOnline = true}) : _online = initialOnline;

  final StreamController<bool> _controller = StreamController<bool>.broadcast();
  bool _online;
  bool _disposed = false;

  /// Whether [dispose] has been called.
  bool get disposed => _disposed;

  /// Whether the connectivity stream currently has a listener.
  bool get hasListener => _controller.hasListener;

  /// Records the connectivity state emitted most recently.
  bool get currentOnline => _online;

  @override
  Stream<bool> get online => _controller.stream;

  @override
  Future<bool> isOnline() async => _online;

  /// Emits [value] to [online] listeners and updates [isOnline].
  void emit(bool value) {
    _online = value;
    if (_disposed || _controller.isClosed) {
      return;
    }
    _controller.add(value);
  }

  /// Marks connectivity regained.
  void emitOnline() => emit(true);

  /// Marks connectivity lost.
  void emitOffline() => emit(false);

  /// Sets the state returned by [isOnline] without emitting an event.
  // ignore: use_setters_to_change_properties
  void setOnline(bool value) {
    _online = value;
  }

  /// Closes the broadcast stream.
  Future<void> dispose() async {
    if (_disposed) {
      return;
    }
    _disposed = true;
    await _controller.close();
  }
}
