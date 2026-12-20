import 'dart:async';

import 'package:teilo/core/time/clock.dart';
import 'package:teilo/core/time/clock_timer.dart';

/// Production [TeiloClock] backed by the system UTC clock.
class SystemClock implements TeiloClock {
  /// Creates a system clock.
  const new();

  @override
  DateTime now() => DateTime.now().toUtc();
}

/// Production [ClockTimers] backed by `dart:async` timers.
class SystemClockTimers implements ClockTimers {
  /// Creates a timer scheduler using real timers.
  const new();

  @override
  ClockTimer schedule(Duration delay, void Function() callback) {
    return _SystemClockTimer(Timer(delay, callback));
  }

  @override
  ClockTimer periodic(Duration interval, void Function() callback) {
    return _SystemClockTimer(Timer.periodic(interval, (_) => callback()));
  }
}

class _SystemClockTimer implements ClockTimer {
  new(this._timer);

  final Timer _timer;

  @override
  bool get isActive => _timer.isActive;

  @override
  void cancel() => _timer.cancel();
}
