/// A handle to a timer scheduled through [FakeClockTimers].
abstract interface class ClockTimer {
  /// Whether this timer is still scheduled to fire.
  bool get isActive;

  /// Cancels this timer; safe to call more than once.
  void cancel();
}

/// Deterministic scheduler for one-shot and periodic test timers.
///
/// Timers are driven explicitly by the owning fake clock's `advance` method
/// (which calls [advanceTo]) instead of real time. Callbacks run in
/// chronological order;
/// timers due at the same instant run in registration order. A callback may
/// schedule new timers, which are picked up by the same advance when due, and
/// may cancel timers that have not fired yet.
class FakeClockTimers {
  /// Creates a timer scheduler bound to a clock's time source.
  ///
  /// Prefer using `FakeClock.timers` so scheduled timers share the clock's
  /// current time.
  new(this._readNow, this._writeNow);

  final DateTime Function() _readNow;
  final void Function(DateTime) _writeNow;
  final List<_ScheduledTimer> _timers = <_ScheduledTimer>[];
  int _nextSequence = 0;

  /// Number of timers currently scheduled to fire.
  int get activeTimerCount => _timers.length;

  /// Schedules [callback] to run once after [delay].
  ///
  /// Negative delays throw [ArgumentError]. A zero delay fires on the next
  /// advancement, including `advance(Duration.zero)`.
  ClockTimer schedule(Duration delay, void Function() callback) {
    if (delay.isNegative) {
      throw ArgumentError.value(delay, 'delay', 'must not be negative');
    }
    return _addTimer(delay: delay, interval: null, callback: callback);
  }

  /// Schedules [callback] to run every [interval] until cancelled.
  ///
  /// [interval] must be positive. Each firing is scheduled relative to the
  /// previous due time so advancing over several intervals fires each tick.
  ClockTimer periodic(Duration interval, void Function() callback) {
    if (interval <= Duration.zero) {
      throw ArgumentError.value(interval, 'interval', 'must be positive');
    }
    return _addTimer(delay: interval, interval: interval, callback: callback);
  }

  /// Cancels every scheduled timer.
  void cancelAll() {
    for (final timer in List<_ScheduledTimer>.of(_timers)) {
      timer.cancel();
    }
  }

  /// Advances timer processing up to [target], invoking due callbacks.
  ///
  /// This is called by the owning fake clock's `advance` method; callbacks
  /// observe the clock time matching their due instant.
  void advanceTo(DateTime target) {
    while (true) {
      final next = _nextDueTimer(target);
      if (next == null) {
        return;
      }
      _writeNow(next.dueAt);
      final interval = next.interval;
      if (interval == null) {
        next.markFired();
        _timers.remove(next);
      } else {
        next.dueAt = next.dueAt.add(interval);
      }
      next.callback();
    }
  }

  ClockTimer _addTimer({
    required Duration delay,
    required Duration? interval,
    required void Function() callback,
  }) {
    final timer = _ScheduledTimer(
      callback: callback,
      dueAt: _readNow().add(delay),
      interval: interval,
      sequence: _nextSequence++,
      onCancelled: _timers.remove,
    );
    _timers.add(timer);
    return timer;
  }

  _ScheduledTimer? _nextDueTimer(DateTime target) {
    _ScheduledTimer? next;
    for (final timer in _timers) {
      if (timer.dueAt.isAfter(target)) {
        continue;
      }
      if (next == null || _precedes(timer, next)) {
        next = timer;
      }
    }
    return next;
  }

  bool _precedes(_ScheduledTimer candidate, _ScheduledTimer current) {
    if (candidate.dueAt.isBefore(current.dueAt)) {
      return true;
    }
    if (candidate.dueAt.isAfter(current.dueAt)) {
      return false;
    }
    return candidate.sequence < current.sequence;
  }
}

class _ScheduledTimer implements ClockTimer {
  new({
    required this.callback,
    required this.dueAt,
    required this.interval,
    required this.sequence,
    required this.onCancelled,
  });

  final void Function() callback;
  final Duration? interval;
  final int sequence;
  final void Function(_ScheduledTimer) onCancelled;
  DateTime dueAt;
  bool _active = true;

  @override
  bool get isActive => _active;

  @override
  void cancel() {
    if (!_active) {
      return;
    }
    _active = false;
    onCancelled(this);
  }

  void markFired() {
    _active = false;
  }
}
